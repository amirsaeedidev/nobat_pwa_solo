import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function isUuid(value: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.toLowerCase().startsWith("bearer ")) {
    return json({ error: "auth_required" }, 401);
  }

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !anonKey || !serviceKey) return json({ error: "server_configuration_error" }, 500);

  const token = authHeader.slice(7).trim();
  const authClient = createClient(url, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !userData.user) return json({ error: "auth_required" }, 401);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const businessId = String(body.business_id ?? "").trim();
  const action = String(body.action ?? "get");
  if (!isUuid(businessId)) return json({ error: "invalid_business" }, 400);

  // The creator is not a permanent authorization source. Access follows the
  // active membership and settings.manage permission checked by the database.
  const permission = await authClient.rpc("can_manage_sms_settings", {
    p_business_id: businessId,
  });
  if (permission.error || permission.data !== true) return json({ error: "forbidden" }, 403);

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const currentResult = await admin.from("sms_provider_secrets")
    .select("provider_name,api_key,username,password,sender_number,is_enabled,pattern_mode,status,credit,last_checked_at")
    .eq("business_id", businessId)
    .maybeSingle();
  if (currentResult.error) return json({ error: "secrets_read_failed" }, 500);
  const current = currentResult.data;

  if (action === "get") {
    return json({
      provider: {
        provider_name: current?.provider_name ?? "ملی‌پیامک",
        // Secrets never leave the Edge Function. The UI only needs to know
        // whether a key exists so blank input can mean "keep existing key".
        has_api_key: Boolean(String(current?.api_key ?? "").trim()),
        username: current?.username ?? "",
        sender_number: current?.sender_number ?? "",
        is_enabled: current?.is_enabled === true,
        pattern_mode: current?.pattern_mode !== false,
        status: current?.status ?? "notConfigured",
        credit: Number(current?.credit ?? 0),
        last_checked_at: current?.last_checked_at ?? null,
      },
    });
  }

  if (action === "save") {
    const providerName = String(body.provider_name ?? "").trim();
    const normalized = providerName.toLowerCase();
    const isKavenegar = normalized.includes("کاوه") || normalized.includes("kavenegar");
    const isMelipayamak = normalized.includes("ملی") || normalized.includes("melipayamak");
    if (!isKavenegar && !isMelipayamak) return json({ error: "provider_not_supported" }, 400);

    const username = String(body.username ?? "").trim();
    const submittedKey = String(body.api_key ?? "").trim();
    const apiKey = submittedKey || String(current?.api_key ?? "").trim();
    const senderNumber = String(body.sender_number ?? "").trim();
    const password = String(body.password ?? "").trim() || String(current?.password ?? "");
    if (apiKey.length === 0 || apiKey.length > 512) {
      return json({ error: "credentials_required" }, 400);
    }
    if (isMelipayamak && (username.length === 0 || username.length > 128)) {
      return json({ error: "credentials_required" }, 400);
    }
    if (senderNumber.length > 64 || password.length > 512) {
      return json({ error: "invalid_request" }, 400);
    }

    const row = {
      business_id: businessId,
      provider_name: isKavenegar ? "کاوه‌نگار" : "ملی‌پیامک",
      api_key: apiKey,
      username,
      // MeliPayamak REST uses the API Key in the password field; do not keep
      // or expose a second independently editable password for this provider.
      password: isMelipayamak ? "" : password,
      sender_number: senderNumber,
      is_enabled: body.is_enabled === true,
      pattern_mode: isMelipayamak ? true : body.pattern_mode !== false,
      status: current?.status ?? "notConfigured",
      credit: Number(current?.credit ?? 0),
      last_checked_at: current?.last_checked_at ?? null,
      updated_at: new Date().toISOString(),
    };
    const saved = await admin.from("sms_provider_secrets")
      .upsert(row, { onConflict: "business_id" });
    if (saved.error) return json({ error: "secrets_save_failed" }, 500);
    return json({ saved: true, has_api_key: true });
  }

  return json({ error: "invalid_action" }, 400);
});

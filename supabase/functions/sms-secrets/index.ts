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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.toLowerCase().startsWith("bearer ")) return json({ error: "auth_required" }, 401);

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const token = authHeader.slice(7).trim();
  const authClient = createClient(url, anonKey, { auth: { persistSession: false } });
  const { data: userData, error: authError } = await authClient.auth.getUser(token);
  const user = userData.user;
  if (authError || !user) return json({ error: "auth_required" }, 401);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const businessId = String(body.business_id ?? "").trim();
  const action = String(body.action ?? "get");
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(businessId)) {
    return json({ error: "invalid_business" }, 400);
  }

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const membership = await admin.from("business_memberships")
    .select("is_active,permissions")
    .eq("business_id", businessId)
    .eq("user_id", user.id)
    .maybeSingle();
  const permissions = membership.data?.permissions as Record<string, unknown> | null;
  const active = membership.data?.is_active === true;
  const canManageSettings = active && permissions?.["settings.manage"] === true;
  const canManageAppointments = active && permissions?.["appointments.manage"] === true;
  if (membership.error || (!canManageSettings && !(action === "get" && canManageAppointments))) {
    return json({ error: "forbidden" }, 403);
  }

  if (action === "get") {
    const result = await admin.from("sms_provider_secrets").select(
      "provider_name,api_key,username,password,sender_number,is_enabled,pattern_mode,status,credit,last_checked_at",
    ).eq("business_id", businessId).maybeSingle();
    if (result.error) return json({ error: "secrets_read_failed" }, 500);
    const provider = result.data ?? {
      provider_name: "", api_key: "", username: "", password: "",
      sender_number: "", is_enabled: false, pattern_mode: true,
      status: "notConfigured", credit: 0, last_checked_at: null,
    };
    // Appointment managers need only the non-secret provider mode to trigger
    // notifications; credentials remain visible only to settings managers.
    return json({ provider: canManageSettings ? provider : {
      provider_name: provider.provider_name,
      is_enabled: provider.is_enabled,
      pattern_mode: provider.pattern_mode,
      status: provider.status,
      credit: provider.credit,
      last_checked_at: provider.last_checked_at,
      api_key: "",
      username: "",
      password: "",
      sender_number: "",
    }});
  }

  if (action === "save") {
    if (!canManageSettings) return json({ error: "forbidden" }, 403);
    const providerName = String(body.provider_name ?? "").trim();
    const normalized = providerName.toLowerCase();
    const isKavenegar = normalized.includes("کاوه") || normalized.includes("kavenegar");
    const isMelipayamak = normalized.includes("ملی") || normalized.includes("melipayamak");
    if (!isKavenegar && !isMelipayamak) return json({ error: "provider_not_supported" }, 400);

    const row = {
      business_id: businessId,
      provider_name: isKavenegar ? "کاوه‌نگار" : "ملی‌پیامک",
      api_key: String(body.api_key ?? "").trim(),
      username: String(body.username ?? "").trim(),
      password: String(body.password ?? "").trim(),
      sender_number: String(body.sender_number ?? "").trim(),
      is_enabled: body.is_enabled === true,
      pattern_mode: body.pattern_mode !== false,
      status: String(body.status ?? "notConfigured"),
      credit: Number.isFinite(Number(body.credit)) ? Math.max(0, Math.trunc(Number(body.credit))) : 0,
      last_checked_at: body.last_checked_at ? String(body.last_checked_at) : null,
      updated_at: new Date().toISOString(),
    };
    if (row.api_key.length === 0 || (isMelipayamak && row.username.length === 0)) {
      return json({ error: "credentials_required" }, 400);
    }
    const saved = await admin.from("sms_provider_secrets").upsert(row, { onConflict: "business_id" });
    if (saved.error) return json({ error: "secrets_save_failed" }, 500);
    return json({ saved: true });
  }

  return json({ error: "invalid_action" }, 400);
});
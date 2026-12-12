// DateTime — SMS gateway edge function.
//
// Sends a real SMS through the provider configured in the salon settings and
// stores the delivery attempt in `sms_messages`. No fake success is reported:
// when the provider is disabled or the gateway rejects the request, the stored
// message is marked as failed with the real reason.
//
// Deploy: supabase functions deploy send-sms
//
// Request (POST JSON):
//   { "business_id": "...", "phone": "0912...", "content": "...",
//     "recipient_name": "...", "template_key": "confirmation",
//     "template_label": "تأیید نوبت", "appointment_id": null,
//     "idempotency_key": "..." }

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

interface ProviderSettings {
  provider_name: string;
  api_key: string;
  username: string;
  password: string;
  sender_number: string;
  endpoint: string;
  is_enabled: boolean;
  pattern_mode: boolean;
}

function trustedProviderEndpoint(providerName: string): string | null {
  const name = providerName.toLowerCase();
  if (name.includes("ملی") || name.includes("melipayamak")) {
    return "https://rest.payamak-panel.com";
  }
  if (name.includes("کاوه") || name.includes("kavenegar")) {
    return "https://api.kavenegar.com/v1";
  }
  return null;
}

function providerFetch(url: string, init: RequestInit = {}): Promise<Response> {
  return fetch(url, {
    ...init,
    redirect: "error",
    signal: AbortSignal.timeout(10_000),
  });
}

/** Melipayamak BaseServiceNumber recId/error codes → Persian messages. */
function melipayamakMessage(code: string): string {
  switch (code.trim()) {
    case "0":
      return "نام کاربری یا API Key صحیح نیست.";
    case "2":
      return "اعتبار پنل پیامک کافی نیست.";
    case "-1":
      return "دسترسی وب‌سرویس غیرفعال است؛ با پشتیبانی ملی‌پیامک تماس بگیرید.";
    case "-2":
      return "برای هر ارسال فقط یک شماره گیرنده مجاز است.";
    case "-3":
      return "خط ارسالی در سیستم تعریف نشده است.";
    case "-4":
      return "کد الگو (BodyID) صحیح نیست یا تأیید نشده است.";
    case "-5":
      return "متغیرهای ارسالی با متن الگو هم‌خوانی ندارند.";
    case "-6":
      return "خطای داخلی سامانه ملی‌پیامک.";
    case "-7":
      return "خطایی در شماره فرستنده رخ داده است.";
    case "-10":
      return "لینک در متغیرهای الگو مجاز نیست.";
    case "6":
      return "سامانه در حال بروزرسانی است.";
    case "7":
      return "متن حاوی کلمه فیلترشده است.";
    case "10":
      return "کاربر فعال نیست.";
    case "11":
      return "پیامک ارسال نشد.";
    case "12":
      return "مدارک کاربر کامل نیست.";
    case "16":
      return "شماره گیرنده یافت نشد.";
    case "17":
      return "متن پیامک خالی است.";
    case "18":
      return "شماره گیرنده نامعتبر است.";
    case "19":
      return "از محدودیت ساعتی فراتر رفته‌اید.";
    case "35":
      return "شماره گیرنده در لیست سیاه مخابرات است.";
    default:
      return `ارسال پترن ناموفق بود (کد ${code}).`;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.toLowerCase().startsWith("bearer ")) {
    return json({ error: "auth_required" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const client = createClient(
    supabaseUrl,
    Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    { global: { headers: { Authorization: authHeader } }, auth: { persistSession: false } },
  );
  const secretsClient = createClient(
    supabaseUrl,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch (_) {
    return json({ error: "invalid_json" }, 400);
  }

  const businessId = String(body.business_id ?? "").trim();
  if (!businessId) return json({ error: "invalid_request" }, 400);
  const permission = await client.rpc("can_manage_sms_settings", { p_business_id: businessId });
  if (permission.error || permission.data !== true) return json({ error: "forbidden" }, 403);
  const isTestConnection = body.test_connection === true;
  const phone = String(body.phone ?? "").trim();
  let content = String(body.content ?? "").trim();
  const recipientName = String(body.recipient_name ?? "").trim();
  const templateKey = String(body.template_key ?? "custom");
  const templateLabel = String(body.template_label ?? "پیام دلخواه");
  const appointmentId = body.appointment_id ? String(body.appointment_id) : null;
  const idempotencyKey = body.idempotency_key ? String(body.idempotency_key) : null;
  let patternCode = "";
  const variables = Array.isArray(body.variables) ? body.variables.map((value) => String(value)) : [];

  if (!businessId) return json({ error: "invalid_request" }, 400);
  if (!isTestConnection && phone.length < 5) {
    return json({ error: "invalid_request" }, 400);
  }

  if (isTestConnection) {
    const secretRow = await secretsClient.from("sms_provider_secrets")
      .select("provider_name,api_key,username,password,sender_number,is_enabled")
      .eq("business_id", businessId).maybeSingle();
    if (secretRow.error || !secretRow.data) {
      return json({ connected: false, error: "sms_provider_not_configured" }, 200);
    }
    const provider = secretRow.data;
    const apiKey = String(provider.api_key ?? "");
    const providerName = String(provider.provider_name ?? "");
    const endpoint = trustedProviderEndpoint(providerName);
    if (!endpoint || apiKey.length === 0) {
      return json({ connected: false, error: "sms_provider_not_configured_or_unsupported" }, 200);
    }
    const isKavenegar = providerName.toLowerCase().includes("کاوه") || providerName.toLowerCase().includes("kavenegar");
    try {
      const url = isKavenegar ? `${endpoint}/${apiKey}/account/info.json` : endpoint;
      const response = await providerFetch(url, { method: "GET" });
      return json({ connected: response.status < 300, status: response.status }, 200);
    } catch (error) {
      return json({ connected: false, error: String(error) }, 200);
    }
  }

  // Authorization is checked before idempotency lookup to avoid exposing
  // another member's SMS history through a guessed key.
  if (idempotencyKey) {
    const existing = await client
      .from("sms_messages")
      .select("*")
      .eq("business_id", businessId)
      .eq("idempotency_key", idempotencyKey)
      .maybeSingle();
    if (existing.data) return json({ message: existing.data, duplicate: true });
  }
  const secretRow = await secretsClient.from("sms_provider_secrets")
    .select("provider_name,api_key,username,password,sender_number,is_enabled,pattern_mode")
    .eq("business_id", businessId).maybeSingle();
  if (secretRow.error || !secretRow.data) return json({ error: "sms_provider_not_configured" }, 409);
  const rawProvider = secretRow.data as Record<string, unknown>;
  const provider: ProviderSettings = {
    provider_name: String(rawProvider.provider_name ?? ""),
    api_key: String(rawProvider.api_key ?? ""),
    username: String(rawProvider.username ?? ""),
    password: String(rawProvider.password ?? ""),
    sender_number: String(rawProvider.sender_number ?? ""),
    endpoint: trustedProviderEndpoint(String(rawProvider.provider_name ?? "")) ?? "",
    is_enabled: rawProvider.is_enabled === true,
    pattern_mode: rawProvider.pattern_mode !== false,
  };

  async function store(status: string, extra: Record<string, unknown> = {}) {
    const insert = await client
      .from("sms_messages")
      .insert({
        business_id: businessId,
        appointment_id: appointmentId,
        recipient_name: recipientName,
        phone,
        template_key: templateKey,
        template_label: templateLabel,
        content,
        status,
        idempotency_key: idempotencyKey,
        ...extra,
      })
      .select("*")
      .single();
    return insert.data;
  }

  if (!provider.is_enabled || provider.api_key.trim().length === 0 || provider.endpoint.trim().length === 0) {
    const message = await store("failed", {
      error: "پنل پیامک فعال یا پیکربندی نشده است؛ کلید و نشانی سرویس‌دهنده را در تنظیمات وارد کنید.",
    });
    return json({ error: "sms_provider_not_configured", message }, 409);
  }

  const providerName = provider.provider_name.toLowerCase();
  if (!provider.endpoint) {
    return json({ error: "sms_provider_not_supported" }, 400);
  }
  const isMelipayamak = providerName.includes("ملی") || providerName.includes("melipayamak") || provider.endpoint.includes("payamak-panel");
  const isKavenegar = providerName.includes("کاوه") || providerName.includes("kavenegar") || provider.endpoint.includes("kavenegar");
  let httpStatus = 0;
  let providerResponse = "";
  let providerMessageId: string | null = null;
  let providerError: string | null = null;

  try {
    if (isMelipayamak) {
      // The client chooses only the template key. BodyID and variable order
      // are resolved from this salon's own configured template.
      if (!provider.pattern_mode) {
        providerError = "حالت پترن برای ملی‌پیامک غیرفعال است؛ ارسال متن آزاد برای این ارائه‌دهنده مجاز نیست.";
      } else {
        const templateResult = await client
          .from("sms_templates")
          .select("template_key,label,body,is_enabled,pattern_code,pattern_variables")
          .eq("business_id", businessId)
          .eq("template_key", templateKey)
          .maybeSingle();
        if (templateResult.error || !templateResult.data || templateResult.data.is_enabled !== true) {
          providerError = "قالب انتخاب‌شده وجود ندارد یا غیرفعال است.";
        } else {
          const template = templateResult.data as Record<string, unknown>;
          patternCode = String(template.pattern_code ?? "").trim();
          const expectedKeys = Array.isArray(template.pattern_variables)
            ? template.pattern_variables.map((value) => String(value))
            : [];
          const patternBody = String(template.body ?? "");
          const indexes = [...patternBody.matchAll(/\{(\d+)\}/g)]
            .map((match) => Number(match[1]));
          const indexSet = [...new Set(indexes)].sort((a, b) => a - b);
          const expectedIndexes = expectedKeys.map((_key, index) => index);
          if (!/^[0-9]{3,12}$/.test(patternCode)) {
            providerError = "برای این قالب، BodyID معتبر ثبت نشده است.";
          } else if (expectedKeys.length === 0 || expectedKeys.length > 20 ||
              variables.length !== expectedKeys.length ||
              JSON.stringify(indexSet) !== JSON.stringify(expectedIndexes)) {
            providerError = "تعداد یا ترتیب متغیرهای پترن با قالب ثبت‌شده مطابقت ندارد.";
          } else if (variables.some((value) =>
            value.length > 120 || value.includes(";") || /^https?:\/\//i.test(value)
          )) {
            providerError = "یکی از متغیرها طول نامعتبر دارد یا شامل لینک/نقطه‌ویرگول است.";
          } else {
            // Confirm the BodyID is currently approved in the MeliPayamak panel.
            const bodiesResponse = await providerFetch(`${provider.endpoint}/api/ShareService/GetBodies`, {
              method: "POST",
              headers: { "Content-Type": "application/json; charset=utf-8", Accept: "application/json" },
              body: JSON.stringify({
                username: provider.username,
                password: provider.api_key,
                keyword: "",
                status: -1,
              }),
            });
            const bodiesText = await bodiesResponse.text();
            let bodiesPayload: Record<string, unknown> | null = null;
            try {
              bodiesPayload = JSON.parse(bodiesText) as Record<string, unknown>;
            } catch (_) {
              bodiesPayload = null;
            }
            const base = (bodiesPayload?.MyBase ?? bodiesPayload) as Record<string, unknown> | null;
            const bodyRows = Array.isArray(bodiesPayload?.Data) ? bodiesPayload!.Data as Record<string, unknown>[] : [];
            const isApproved = bodiesResponse.ok &&
              Number(base?.RetStatus ?? 0) === 1 &&
              bodyRows.some((row) =>
                String(row.BodyID ?? "") === patternCode && Number(row.BodyStatus ?? 0) === 1
              );
            if (!isApproved) {
              providerError = "این پترن در پنل ملی‌پیامک تأیید نشده یا در دسترس نیست.";
            } else {
              content = patternBody.replace(/\{(\d+)\}/g, (_match, index) => variables[Number(index)] ?? "");
              const form = new URLSearchParams({
                username: provider.username,
                password: provider.api_key,
                text: variables.join(";"),
                to: phone,
                bodyId: patternCode,
              });
              const response = await providerFetch(`${provider.endpoint}/api/SendSMS/BaseServiceNumber`, {
                method: "POST",
                headers: { "Content-Type": "application/x-www-form-urlencoded" },
                body: form.toString(),
              });
              httpStatus = response.status;
              const raw = (await response.text()).trim();
              providerResponse = raw;
              let parsed: Record<string, unknown> | null = null;
              try {
                parsed = JSON.parse(raw) as Record<string, unknown>;
              } catch {
                // Keep compatibility with gateways that return only a numeric recId.
              }
              const retStatus = Number(parsed?.RetStatus ?? (httpStatus < 300 ? 1 : 0));
              const returnedId = String(parsed?.Value ?? raw.replace(/^"|"$/g, "")).trim();
              const numeric = /^[0-9]{16,}$/.test(returnedId);
              if (httpStatus < 300 && retStatus === 1 && numeric) {
                providerMessageId = returnedId;
              } else {
                const code = String(parsed?.RetStatus ?? returnedId ?? httpStatus);
                const providerText = String(parsed?.StrRetStatus ?? "");
                providerError = providerText || melipayamakMessage(code);
              }
            }
          }
        }
      }
    } else if (isKavenegar) {
      if (!content) providerError = "متن پیامک خالی است.";
      if (providerError) throw new Error(providerError);
      const url = new URL(`${provider.endpoint.replace(/\/$/, "")}/${provider.api_key}/sms/send.json`);
      url.searchParams.set("receptor", phone);
      url.searchParams.set("message", content);
      if (provider.sender_number) url.searchParams.set("sender", provider.sender_number);
      const response = await providerFetch(url.toString(), { method: "GET" });
      httpStatus = response.status;
      providerResponse = await response.text();
      try {
        const parsed = JSON.parse(providerResponse);
        const entry = parsed?.return ?? parsed?.entries?.[0] ?? parsed;
        if (entry?.status === 200 || entry?.status === 1 || httpStatus < 300) {
          providerMessageId = entry?.messageid ? String(entry.messageid) : null;
        } else {
          providerError = String(entry?.message ?? "پاسخ نامعتبر از پنل پیامک");
        }
      } catch (_) {
        if (httpStatus >= 300) providerError = "پاسخ نامعتبر از پنل پیامک";
      }
    } else {
      providerError = "سرویس‌دهنده پیامک پشتیبانی نمی‌شود.";
    }
  } catch (error) {
    providerError = `اتصال به سرویس‌دهنده پیامک برقرار نشد: ${String(error)}`;
  }

  if (providerError != null || (httpStatus >= 300 && httpStatus !== 0)) {
    const message = await store("failed", {
      error: providerError ?? "ارسال پیامک ناموفق بود.",
    });
    return json({ error: "sms_send_failed", message, provider_status: httpStatus }, 502);
  }

  const message = await store("sent", {
    provider_message_id: providerMessageId,
    sent_at: new Date().toISOString(),
  });
  return json({ message });
});

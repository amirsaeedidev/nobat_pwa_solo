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
  const token = authHeader.slice(7).trim();
  const { data: authData, error: authError } = await client.auth.getUser(token);
  const authenticatedUser = authData.user;
  if (authError || !authenticatedUser) return json({ error: "auth_required" }, 401);
  const authenticatedUserId = authenticatedUser.id;
  const isTestConnection = body.test_connection === true;
  const phone = String(body.phone ?? "").trim();
  let content = String(body.content ?? "").trim();
  const recipientName = String(body.recipient_name ?? "").trim();
  const templateKey = String(body.template_key ?? "custom");
  const templateLabel = String(body.template_label ?? "پیام دلخواه");
  const appointmentId = body.appointment_id ? String(body.appointment_id) : null;
  let patternCode = body.pattern_code ? String(body.pattern_code).trim() : "";
  let variables = Array.isArray(body.variables) ? body.variables.map((value) => String(value)) : [];
  const idempotencyKey = appointmentId
    ? `appointment:${appointmentId}:${templateKey}:${variables.join("|")}`
    : (body.idempotency_key ? String(body.idempotency_key) : null);

  if (!businessId) return json({ error: "invalid_request" }, 400);
  if (!isTestConnection && (!/^09[0-9]{9}$/.test(phone) || content.length > 2000)) {
    return json({ error: "invalid_request" }, 400);
  }

  const membership = await secretsClient.from("business_memberships")
    .select("is_active,permissions")
    .eq("business_id", businessId)
    .eq("user_id", authenticatedUserId)
    .maybeSingle();
  const permissions = membership.data?.permissions as Record<string, unknown> | null;
  const canManageSettings = membership.data?.is_active === true && permissions?.["settings.manage"] === true;
  const canManageAppointments = membership.data?.is_active === true && permissions?.["appointments.manage"] === true;
  if (membership.error || (isTestConnection ? !canManageSettings : (!canManageSettings && !(appointmentId && canManageAppointments)))) {
    return json({ error: "forbidden" }, 403);
  }

  if (appointmentId) {
    const settingsResult = await secretsClient.from("business_settings")
      .select("settings")
      .eq("business_id", businessId)
      .maybeSingle();
    const rootSettings = settingsResult.data?.settings as Record<string, unknown> | null;
    const notificationSettings = (rootSettings?.notifications ?? {}) as Record<string, unknown>;
    let notificationEnabled = true;
    switch (templateKey) {
      case "booking_received":
      case "confirmation":
      case "rejection":
        notificationEnabled = notificationSettings.confirmation_enabled !== false;
        break;
      case "cancellation":
        notificationEnabled = notificationSettings.cancellation_enabled !== false;
        break;
      case "reschedule":
        notificationEnabled = notificationSettings.reschedule_enabled !== false;
        break;
      case "reminder":
      case "reminder-12h":
      case "reminder-2h":
        notificationEnabled = notificationSettings.reminder_enabled !== false;
        break;
    }
    if (settingsResult.error) return json({ error: "notification_settings_unavailable" }, 500);
    if (!notificationEnabled) return json({ error: "notification_disabled" }, 409);

    const appointment = await secretsClient.from("appointments")
      .select("id,customer_id")
      .eq("business_id", businessId)
      .eq("id", appointmentId)
      .maybeSingle();
    if (appointment.error || !appointment.data) return json({ error: "appointment_not_found" }, 404);
    const customer = await secretsClient.from("customers")
      .select("phone")
      .eq("business_id", businessId)
      .eq("id", appointment.data.customer_id)
      .maybeSingle();
    const normalize = (value: string) => value.replace(/\\D/g, "");
    if (customer.error || !customer.data || normalize(String(customer.data.phone ?? "")) !== normalize(phone)) {
      return json({ error: "recipient_mismatch" }, 403);
    }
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

  // Idempotency: return the existing message instead of sending twice.
  if (idempotencyKey) {
    const existing = await secretsClient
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

  const providerNameForTemplate = provider.provider_name.toLowerCase();
  const isMelipayamakProvider = providerNameForTemplate.includes("ملی") ||
    providerNameForTemplate.includes("melipayamak");
  if (isMelipayamakProvider) {
    if (!provider.pattern_mode) {
      return json({ error: "pattern_mode_required" }, 409);
    }
    const templateResult = await secretsClient.from("sms_templates")
      .select("label,body,is_enabled,pattern_code,pattern_variables")
      .eq("business_id", businessId)
      .eq("template_key", templateKey)
      .maybeSingle();
    if (templateResult.error || !templateResult.data || templateResult.data.is_enabled !== true) {
      return json({ error: "sms_template_unavailable" }, 409);
    }
    const configuredBodyId = String(templateResult.data.pattern_code ?? "").trim();
    const configuredVariables = Array.isArray(templateResult.data.pattern_variables)
      ? templateResult.data.pattern_variables.map((value: unknown) => String(value))
      : [];
    if (!/^[0-9]{1,12}$/.test(configuredBodyId)) {
      return json({ error: "sms_pattern_not_configured" }, 409);
    }
    if (variables.length !== configuredVariables.length || variables.length === 0) {
      return json({ error: "sms_pattern_variables_mismatch" }, 400);
    }
    variables = variables.map((value) => value.replace(/[;\r\n]/g, " ").trim());
    patternCode = configuredBodyId;

    // Verify the BodyID is currently approved in the provider panel.
    const bodiesForm = new URLSearchParams({
      username: provider.username,
      password: provider.api_key,
      keyword: "",
      status: "-1",
    });
    const approvedBodiesResponse = await providerFetch(`${provider.endpoint}/api/ShareService/GetBodies`, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded", Accept: "application/json" },
      body: bodiesForm.toString(),
    });
    const approvedBodiesText = await approvedBodiesResponse.text();
    let approvedBodiesPayload: Record<string, unknown> = {};
    try {
      approvedBodiesPayload = JSON.parse(approvedBodiesText) as Record<string, unknown>;
    } catch (_) {
      return json({ error: "pattern_status_unavailable" }, 502);
    }
    const approvedBase = (approvedBodiesPayload.MyBase ?? approvedBodiesPayload) as Record<string, unknown>;
    if (Number(approvedBase.RetStatus ?? 0) !== 1) {
      return json({ error: "pattern_status_unavailable" }, 502);
    }
    const approvedRows = Array.isArray(approvedBodiesPayload.Data) ? approvedBodiesPayload.Data : [];
    const approvedBody = approvedRows.find((row) => {
      const item = row as Record<string, unknown>;
      return String(item.BodyID ?? "") === configuredBodyId && Number(item.BodyStatus ?? 0) === 1;
    }) as Record<string, unknown> | undefined;
    if (!approvedBodiesResponse.ok || !approvedBody) {
      return json({ error: "sms_pattern_not_approved" }, 409);
    }
    const indexes = [...String(approvedBody.Body ?? "").matchAll(/\{(\d+)\}/g)]
      .map((match) => Number(match[1]));
    const expectedCount = indexes.length === 0 ? 0 : Math.max(...indexes) + 1;
    const uniqueIndexes = new Set(indexes);
    if (expectedCount !== configuredVariables.length ||
        uniqueIndexes.size !== expectedCount ||
        Array.from({ length: expectedCount }, (_, index) => uniqueIndexes.has(index)).some((present) => !present)) {
      return json({ error: "sms_pattern_variables_mismatch" }, 400);
    }
    content = String(templateResult.data.body ?? "");
    configuredVariables.forEach((placeholder, index) => {
      content = content.replaceAll(placeholder, variables[index]);
    });
  }

  async function store(status: string, extra: Record<string, unknown> = {}) {
    const insert = await secretsClient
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
        created_by: authenticatedUserId,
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
      if (!provider.pattern_mode) {
        providerError = "حالت پترن برای ملی‌پیامک غیرفعال است؛ برای ارسال خدماتی، حالت پترن را فعال کنید.";
      } else if (patternCode.length === 0) {
        providerError = "کد الگو (BodyID) تنظیم نشده است؛ در قالب‌های پیامک، الگوی ملی‌پیامک را انتخاب کنید.";
      } else {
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
        const raw = (await response.text()).trim().replace(/^"|"$/g, "");
        providerResponse = raw;
        const numeric = /^[0-9]+$/.test(raw);
        if (httpStatus < 300 && numeric && raw.length > 15) {
          providerMessageId = raw;
        } else {
          providerError = melipayamakMessage(raw.length > 0 ? raw : String(httpStatus));
        }
      }
    } else if (isKavenegar) {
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

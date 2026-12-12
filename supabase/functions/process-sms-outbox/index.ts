// Transactional SMS outbox worker.
// Invoked by Supabase Cron with the project's service_role JWT from Vault.
// All provider credentials remain in sms_provider_secrets and never reach clients.

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.45.4";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type Row = Record<string, unknown>;
type OutboxJob = {
  id: string;
  business_id: string;
  appointment_id: string;
  event_type: string;
  event_key: string;
  payload: Row;
  attempts: number;
};

function json(body: Row, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function asString(value: unknown): string {
  return String(value ?? "").trim();
}

function formatJalaliDate(value: string, timeZone: string): string {
  const date = new Date(value);
  return new Intl.DateTimeFormat("fa-IR-u-ca-persian", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(date);
}

function formatLocalTime(value: string, timeZone: string): string {
  return new Intl.DateTimeFormat("fa-IR", {
    timeZone,
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).format(new Date(value));
}

function reminderLabel(hours: number): string {
  if (hours === 24) return "یک روز";
  if (hours === 48) return "دو روز";
  if (hours === 12) return "۱۲ ساعت";
  if (hours === 2) return "۲ ساعت";
  return `${hours} ساعت`;
}

function renderPattern(body: string, values: string[]): string {
  return body.replace(/\{(\d+)\}/g, (_match, rawIndex) => {
    const index = Number(rawIndex);
    return index >= 0 && index < values.length ? values[index] : "";
  });
}

async function parseResponse(response: Response): Promise<Row | null> {
  const raw = await response.text();
  try {
    const parsed = JSON.parse(raw);
    return parsed && typeof parsed === "object" ? parsed as Row : null;
  } catch {
    return null;
  }
}

async function fetchApprovedBodyIds(
  username: string,
  apiKey: string,
): Promise<Set<string>> {
  const response = await fetch("https://rest.payamak-panel.com/api/ShareService/GetBodies", {
    method: "POST",
    headers: { "Content-Type": "application/json; charset=utf-8", Accept: "application/json" },
    body: JSON.stringify({ username, password: apiKey, keyword: "", status: -1 }),
  });
  const result = await parseResponse(response);
  if (!response.ok || !result) throw new Error("melipayamak_patterns_unavailable");
  const base = (result.MyBase ?? result) as Row;
  if (Number(base.RetStatus ?? 0) !== 1) {
    throw new Error(`melipayamak_patterns_error_${String(base.RetStatus ?? "unknown")}`);
  }
  const rows = Array.isArray(result.Data) ? result.Data as Row[] : [];
  return new Set(rows
    .filter((row) => Number(row.BodyStatus ?? 0) === 1)
    .map((row) => asString(row.BodyID))
    .filter(Boolean));
}

async function addDueReminders(admin: SupabaseClient<any, "public", any>): Promise<number> {
  const settingsResult = await admin.from("business_settings")
    .select("business_id,settings")
    .limit(1000);
  if (settingsResult.error) throw settingsResult.error;

  const now = new Date();
  let queued = 0;
  for (const raw of settingsResult.data ?? []) {
    const setting = raw as Row;
    const businessId = asString(setting.business_id);
    const allSettings = (setting.settings && typeof setting.settings === "object")
      ? setting.settings as Row : {};
    const notifications = (allSettings.notifications && typeof allSettings.notifications === "object")
      ? allSettings.notifications as Row : {};
    if (notifications.reminder_enabled === false) continue;
    const hoursRaw = Array.isArray(notifications.reminder_hours)
      ? notifications.reminder_hours : [24, 2];
    const hours = [...new Set(hoursRaw.map((value) => Number(value))
      .filter((value) => Number.isInteger(value) && value >= 1 && value <= 72))];
    if (!businessId || hours.length === 0) continue;

    for (const hour of hours) {
      // A ten-minute overlapping window is resilient to a missed cron tick.
      // The event_key unique constraint prevents duplicate reminders.
      const target = new Date(now.getTime() + hour * 60_000 * 60);
      const from = new Date(target.getTime() - 5 * 60_000).toISOString();
      const to = new Date(target.getTime() + 5 * 60_000).toISOString();
      const appointments = await admin.from("appointments")
        .select("id,starts_at")
        .eq("business_id", businessId)
        .eq("status", "confirmed")
        .is("deleted_at", null)
        .gte("starts_at", from)
        .lte("starts_at", to)
        .limit(100);
      if (appointments.error) throw appointments.error;

      for (const appointment of appointments.data ?? []) {
        const startsAt = asString(appointment.starts_at);
        const insert = await admin.from("sms_outbox").upsert({
          business_id: businessId,
          appointment_id: String(appointment.id),
          event_type: "reminder",
          event_key: `reminder:${appointment.id}:${hour}:${startsAt}`,
          payload: { reminder_hours: hour, reminder_starts_at: startsAt },
        }, { onConflict: "business_id,event_key", ignoreDuplicates: true });
        if (insert.error) throw insert.error;
        queued++;
      }
    }
  }
  return queued;
}

async function loadAppointmentContext(admin: SupabaseClient<any, "public", any>, job: OutboxJob) {
  const appointmentResult = await admin.from("appointments")
    .select("id,business_id,reference,customer_id,starts_at,status,cancel_reason,price_toman,created_by")
    .eq("business_id", job.business_id)
    .eq("id", job.appointment_id)
    .maybeSingle();
  if (appointmentResult.error) throw appointmentResult.error;
  if (!appointmentResult.data) throw new Error("appointment_not_found");
  const appointment = appointmentResult.data as Row;

  const [customerResult, servicesResult, businessResult, settingsResult, providerResult, templateResult] = await Promise.all([
    admin.from("customers").select("full_name,phone")
      .eq("business_id", job.business_id).eq("id", String(appointment.customer_id)).maybeSingle(),
    admin.from("appointment_services").select("title_snapshot")
      .eq("business_id", job.business_id).eq("appointment_id", job.appointment_id)
      .order("sort_order", { ascending: true }),
    admin.from("businesses").select("name,timezone,created_by")
      .eq("id", job.business_id).maybeSingle(),
    admin.from("business_settings").select("settings")
      .eq("business_id", job.business_id).maybeSingle(),
    admin.from("sms_provider_secrets")
      .select("provider_name,api_key,username,is_enabled,pattern_mode")
      .eq("business_id", job.business_id).maybeSingle(),
    admin.from("sms_templates")
      .select("template_key,label,body,is_enabled,pattern_code,pattern_variables")
      .eq("business_id", job.business_id).eq("template_key", job.event_type)
      .maybeSingle(),
  ]);
  for (const result of [customerResult, servicesResult, businessResult, settingsResult, providerResult, templateResult]) {
    if (result.error) throw result.error;
  }
  if (!customerResult.data || !businessResult.data || !providerResult.data || !templateResult.data) {
    throw new Error("sms_configuration_or_recipient_missing");
  }
  return {
    appointment,
    customer: customerResult.data as Row,
    serviceNames: (servicesResult.data ?? []).map((row) => asString(row.title_snapshot)).filter(Boolean),
    business: businessResult.data as Row,
    settings: ((settingsResult.data?.settings ?? {}) as Row),
    provider: providerResult.data as Row,
    template: templateResult.data as Row,
  };
}

function buildVariableMap(
  job: OutboxJob,
  context: Awaited<ReturnType<typeof loadAppointmentContext>>,
): Record<string, string> {
  const { appointment, customer, serviceNames, business } = context;
  const timeZone = asString(business.timezone) || "Asia/Tehran";
  const currentStart = asString(appointment.starts_at);
  const oldStart = asString(job.payload?.old_starts_at);
  const newStart = asString(job.payload?.new_starts_at) || currentStart;
  const reminderHours = Number(job.payload?.reminder_hours ?? 0);

  return {
    customer_name: asString(customer.full_name) || "مشتری",
    service_name: serviceNames.join("، ") || "خدمت",
    appointment_date: formatJalaliDate(currentStart, timeZone),
    appointment_time: formatLocalTime(currentStart, timeZone),
    tracking_code: asString(appointment.reference),
    business_name: asString(business.name),
    business_phone: asString((context.settings.profile as Row | undefined)?.mobile) ||
      asString((context.settings.profile as Row | undefined)?.phone),
    reminder_period: reminderLabel(reminderHours),
    old_date: oldStart ? formatJalaliDate(oldStart, timeZone) : "",
    old_time: oldStart ? formatLocalTime(oldStart, timeZone) : "",
    new_date: formatJalaliDate(newStart, timeZone),
    new_time: formatLocalTime(newStart, timeZone),
    reason: asString(job.payload?.reason) || asString(appointment.cancel_reason) || "توضیحی ثبت نشده است",
    custom_text: "",
  };
}

async function processJob(
  admin: SupabaseClient<any, "public", any>,
  job: OutboxJob,
  approvedBodyCache: Map<string, Set<string>>,
): Promise<"sent" | "failed" | "skipped"> {
  try {
    const context = await loadAppointmentContext(admin, job);
    const status = asString(context.appointment.status);
    if (job.event_type === "reminder" &&
        asString(job.payload?.reminder_starts_at) !== asString(context.appointment.starts_at)) {
      await admin.from("sms_outbox").update({
        status: "failed", last_error: "reminder_start_changed", processed_at: new Date().toISOString(),
      }).eq("id", job.id);
      return "skipped";
    }
    if ((job.event_type === "confirmation" || job.event_type === "reminder") && status !== "confirmed") {
      await admin.from("sms_outbox").update({
        status: "failed", last_error: "appointment_no_longer_confirmed", processed_at: new Date().toISOString(),
      }).eq("id", job.id);
      return "skipped";
    }
    if (job.event_type === "pending_review" && status !== "pending") {
      await admin.from("sms_outbox").update({
        status: "failed", last_error: "appointment_no_longer_pending", processed_at: new Date().toISOString(),
      }).eq("id", job.id);
      return "skipped";
    }

    const provider = context.provider;
    const providerName = asString(provider.provider_name).toLowerCase();
    const isMeli = providerName.includes("ملی") || providerName.includes("melipayamak");
    const username = asString(provider.username);
    const apiKey = asString(provider.api_key);
    if (!isMeli || provider.is_enabled !== true || provider.pattern_mode === false || !username || !apiKey) {
      throw new Error("melipayamak_not_enabled_or_configured");
    }

    const template = context.template;
    const bodyId = asString(template.pattern_code);
    const templateVariables = Array.isArray(template.pattern_variables)
      ? template.pattern_variables.map((value) => String(value)) : [];
    if (template.is_enabled !== true || !/^[0-9]{3,12}$/.test(bodyId) ||
        templateVariables.length === 0 || templateVariables.length > 20) {
      throw new Error("pattern_template_not_configured");
    }

    let approvedIds = approvedBodyCache.get(job.business_id);
    if (!approvedIds) {
      approvedIds = await fetchApprovedBodyIds(username, apiKey);
      approvedBodyCache.set(job.business_id, approvedIds);
    }
    if (!approvedIds.has(bodyId)) throw new Error("pattern_not_approved_or_missing");

    const variableMap = buildVariableMap(job, context);
    const unknownKey = templateVariables.find((key) => !(key in variableMap));
    if (unknownKey) throw new Error(`unknown_pattern_variable_${unknownKey}`);
    const variables = templateVariables.map((key) => variableMap[key]);
    const patternIndexes = [...new Set([...asString(template.body).matchAll(/\{(\d+)\}/g)].map((match) => Number(match[1])))].sort((a, b) => a - b);
    const expectedIndexes = templateVariables.map((_key, index) => index);
    if (JSON.stringify(patternIndexes) !== JSON.stringify(expectedIndexes)) {
      throw new Error("pattern_placeholders_must_be_contiguous_and_match_variable_order");
    }
    if (variables.some((value) => value.length > 120 || value.includes(";") || /^https?:\/\//i.test(value))) {
      throw new Error("pattern_variable_invalid");
    }
    const bodyText = asString(template.body);
    const content = renderPattern(bodyText, variables);
    const phone = asString(context.customer.phone).replace(/[۰-۹]/g, (digit) => String("۰۱۲۳۴۵۶۷۸۹".indexOf(digit)))
      .replace(/[٠-٩]/g, (digit) => String("٠١٢٣٤٥٦٧٨٩".indexOf(digit)))
      .replace(/[^0-9+]/g, "");
    if (!/^(?:09\d{9}|\+989\d{9}|989\d{9})$/.test(phone)) throw new Error("recipient_phone_invalid");

    const idempotencyKey = `sms-outbox-${job.id}`;
    const existing = await admin.from("sms_messages")
      .select("id,status")
      .eq("business_id", job.business_id)
      .eq("idempotency_key", idempotencyKey)
      .maybeSingle();
    if (existing.error) throw existing.error;
    if (existing.data?.status === "sent" || existing.data?.status === "delivered") {
      await admin.from("sms_outbox").update({
        status: "sent", processed_at: new Date().toISOString(), last_error: null,
      }).eq("id", job.id);
      return "sent";
    }

    const form = new URLSearchParams({
      username,
      password: apiKey,
      text: variables.join(";"),
      to: phone,
      bodyId,
    });
    const response = await fetch("https://rest.payamak-panel.com/api/SendSMS/BaseServiceNumber", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form.toString(),
    });
    const raw = (await response.text()).trim();
    let parsed: Row | null = null;
    try {
      parsed = JSON.parse(raw) as Row;
    } catch {
      // Keep compatibility with gateway variants returning a plain recId.
    }
    const retStatus = Number(parsed?.RetStatus ?? (response.ok ? 1 : 0));
    const recId = asString(parsed?.Value ?? raw.replace(/^"|"$/g, ""));
    const successful = response.ok && retStatus === 1 && /^[0-9]{16,}$/.test(recId);
    if (!successful) {
      const providerMessage = asString(parsed?.StrRetStatus);
      throw new Error(`melipayamak_send_failed_${providerMessage || parsed?.RetStatus || raw || response.status}`);
    }

    const logRow = {
      business_id: job.business_id,
      appointment_id: job.appointment_id,
      recipient_name: asString(context.customer.full_name),
      phone,
      template_key: job.event_type,
      template_label: asString(template.label) || job.event_type,
      content,
      status: "sent",
      provider_message_id: recId,
      error: null,
      cost: 0,
      idempotency_key: idempotencyKey,
      sent_at: new Date().toISOString(),
      created_by: asString(context.business.created_by) || null,
    };
    if (existing.data?.id) {
      const updatedLog = await admin.from("sms_messages").update(logRow)
        .eq("business_id", job.business_id).eq("id", existing.data.id);
      if (updatedLog.error) throw updatedLog.error;
    } else {
      const insertedLog = await admin.from("sms_messages").insert(logRow);
      if (insertedLog.error) throw insertedLog.error;
    }

    const completed = await admin.from("sms_outbox").update({
      status: "sent", processed_at: new Date().toISOString(), last_error: null,
    }).eq("id", job.id);
    if (completed.error) throw completed.error;
    return "sent";
  } catch (error) {
    const message = String(error instanceof Error ? error.message : error).slice(0, 1000);
    await admin.from("sms_outbox").update({
      status: "failed", last_error: message, processed_at: new Date().toISOString(),
    }).eq("id", job.id);
    return "failed";
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const authorization = req.headers.get("Authorization") ?? "";
  const apiKey = req.headers.get("apikey") ?? "";
  if (!supabaseUrl || !serviceRoleKey) return json({ error: "server_configuration_error" }, 500);
  if (authorization !== `Bearer ${serviceRoleKey}` || apiKey !== serviceRoleKey) {
    return json({ error: "service_role_required" }, 401);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
  });

  try {
    const remindersQueued = await addDueReminders(admin);
    const claimed = await admin.rpc("claim_sms_outbox", { p_limit: 30 });
    if (claimed.error) throw claimed.error;
    const jobs = (claimed.data ?? []) as OutboxJob[];
    const approvedBodyCache = new Map<string, Set<string>>();
    const results = { reminders_queued: remindersQueued, claimed: jobs.length, sent: 0, failed: 0, skipped: 0 };

    for (const job of jobs) {
      const result = await processJob(admin, job, approvedBodyCache);
      results[result]++;
    }
    return json(results);
  } catch (error) {
    console.error("SMS outbox worker failed", error);
    return json({ error: "sms_worker_failed" }, 500);
  }
});

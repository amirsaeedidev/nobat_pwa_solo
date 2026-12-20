// Scheduled dispatcher and immediate admin notifications for online bookings.
// Invoked every minute by the existing Supabase Cron job. The public-booking
// Edge Function can also invoke this function with action=booking-created.
//
// This function intentionally supports only the configured Melipayamak
// pattern mode, matching the existing customer reminder integration.

import { createClient } from "npm:@supabase/supabase-js@2.45.4";

type Json = Record<string, unknown>;
type SendResult = "sent" | "skipped" | "failed";

interface ProviderSecret {
  provider_name?: string | null;
  username?: string | null;
  api_key?: string | null;
  is_enabled?: boolean | null;
  pattern_mode?: boolean | null;
}

interface SmsTemplateRow {
  label?: string | null;
  body?: string | null;
  is_enabled?: boolean | null;
  pattern_code?: string | null;
  pattern_variables?: unknown;
}

interface AppointmentContext {
  appointment: {
    id: string;
    business_id: string;
    reference: string;
    customer_id: string;
    starts_at: string;
    status?: string;
  };
  customer: { full_name?: string | null; phone?: string | null };
  business: { name?: string | null; timezone?: string | null; created_by?: string | null };
  settings: Json;
  secret: ProviderSecret;
  serviceName: string;
}

const headers = { "Content-Type": "application/json" };
const approvedBodyCache = new Map<string, { expiresAt: number; value: Promise<Map<string, number>> }>();

function json(body: Json, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers });
}

function asMap(value: unknown): Json {
  return value && typeof value === "object" && !Array.isArray(value)
    ? value as Json
    : {};
}

function text(value: unknown): string {
  return String(value ?? "").trim();
}

function formatDate(value: Date, timeZone: string): string {
  return new Intl.DateTimeFormat("fa-IR-u-ca-persian", {
    year: "numeric", month: "2-digit", day: "2-digit", timeZone,
  }).format(value);
}

function formatTime(value: Date, timeZone: string): string {
  return new Intl.DateTimeFormat("fa-IR", {
    hour: "2-digit", minute: "2-digit", hourCycle: "h23", timeZone,
  }).format(value);
}

function faNumber(value: number): string {
  return new Intl.NumberFormat("fa-IR").format(value);
}

function normalizeIranMobile(value: unknown): string {
  let phone = String(value ?? "")
    .replace(/[۰-۹]/g, (digit) => String(digit.charCodeAt(0) - 0x06f0))
    .replace(/[٠-٩]/g, (digit) => String(digit.charCodeAt(0) - 0x0660))
    .replace(/\D/g, "");
  if (phone.startsWith("0098")) phone = `0${phone.slice(4)}`;
  else if (phone.startsWith("98")) phone = `0${phone.slice(2)}`;
  return /^09\d{9}$/.test(phone) ? phone : "";
}

function isMelipayamakEnabled(secret: ProviderSecret | null | undefined): boolean {
  const providerName = String(secret?.provider_name ?? "").toLowerCase();
  return Boolean(
    secret &&
    secret.is_enabled === true &&
    secret.pattern_mode !== false &&
    (providerName.includes("ملی") || providerName.includes("melipayamak")) &&
    text(secret.username) &&
    text(secret.api_key),
  );
}

async function approvedBodyCounts(secret: ProviderSecret): Promise<Map<string, number>> {
  const cacheKey = `${text(secret.username)}:${text(secret.api_key)}`;
  const cached = approvedBodyCache.get(cacheKey);
  if (cached && cached.expiresAt > Date.now()) return cached.value;
  if (cached) approvedBodyCache.delete(cacheKey);

  const pending = (async () => {
    const form = new URLSearchParams({
      username: text(secret.username),
      password: text(secret.api_key),
      keyword: "",
      status: "-1",
    });
    const response = await fetch("https://rest.payamak-panel.com/api/ShareService/GetBodies", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded", Accept: "application/json" },
      body: form.toString(),
      redirect: "error",
      signal: AbortSignal.timeout(10_000),
    });
    const payload = await response.json().catch(() => ({})) as Json;
    const base = asMap(payload.MyBase ?? payload);
    if (!response.ok || Number(base.RetStatus ?? 0) !== 1) {
      throw new Error("ملی‌پیامک فهرست الگوهای تأییدشده را برنگرداند.");
    }
    const rows = Array.isArray(payload.Data) ? payload.Data : [];
    const result = new Map<string, number>();
    for (const raw of rows) {
      const row = asMap(raw);
      if (Number(row.BodyStatus ?? 0) !== 1) continue;
      const bodyId = text(row.BodyID);
      const indexes = [...text(row.Body).matchAll(/\{(\d+)\}/g)].map((match) => Number(match[1]));
      const count = indexes.length === 0 ? 0 : Math.max(...indexes) + 1;
      const contiguous = new Set(indexes).size === count &&
        Array.from({ length: count }, (_, index) => indexes.includes(index)).every(Boolean);
      if (/^\d{1,12}$/.test(bodyId) && contiguous) result.set(bodyId, count);
    }
    return result;
  })();

  // Refresh panel approval data periodically so BodyIDs added/approved after
  // deployment become usable without waiting for the Edge Function isolate to
  // restart. Failed lookups are never cached.
  approvedBodyCache.set(cacheKey, {
    expiresAt: Date.now() + 60_000,
    value: pending,
  });
  try {
    return await pending;
  } catch (error) {
    approvedBodyCache.delete(cacheKey);
    throw error;
  }
}

async function loadAppointmentContext(
  admin: ReturnType<typeof createClient>,
  appointment: AppointmentContext["appointment"],
): Promise<AppointmentContext | null> {
  const [customerResult, servicesResult, businessResult, settingsResult, secretResult] = await Promise.all([
    admin.from("customers").select("full_name,phone")
      .eq("business_id", appointment.business_id).eq("id", appointment.customer_id).maybeSingle(),
    admin.from("appointment_services").select("title_snapshot")
      .eq("business_id", appointment.business_id).eq("appointment_id", appointment.id),
    admin.from("businesses").select("name,timezone,created_by")
      .eq("id", appointment.business_id).maybeSingle(),
    admin.from("business_settings").select("settings")
      .eq("business_id", appointment.business_id).maybeSingle(),
    admin.from("sms_provider_secrets").select("provider_name,username,api_key,is_enabled,pattern_mode")
      .eq("business_id", appointment.business_id).maybeSingle(),
  ]);

  if (customerResult.error || servicesResult.error || businessResult.error ||
      settingsResult.error || secretResult.error) {
    console.error("sms-reminders context lookup failed", appointment.id);
    return null;
  }
  if (!customerResult.data || !businessResult.data || !settingsResult.data || !secretResult.data) {
    return null;
  }

  return {
    appointment,
    customer: customerResult.data,
    business: businessResult.data,
    settings: asMap(settingsResult.data.settings),
    secret: secretResult.data,
    serviceName: (servicesResult.data ?? [])
      .map((row: Json) => text(row.title_snapshot))
      .filter(Boolean)
      .join("، "),
  };
}

function appointmentValues(context: AppointmentContext): Record<string, string> {
  const startsAt = new Date(context.appointment.starts_at);
  const timeZone = text(context.business.timezone) || "Asia/Tehran";
  return {
    "{نام مشتری}": text(context.customer.full_name),
    "{نام خدمت}": context.serviceName,
    "{تاریخ نوبت}": formatDate(startsAt, timeZone),
    "{ساعت نوبت}": formatTime(startsAt, timeZone),
    "{کد پیگیری}": text(context.appointment.reference),
    // Compatibility for older customer templates. This token is not offered
    // in the editor; new templates should type the business name literally.
    "{نام مجموعه}": text(context.business.name),
  };
}

async function sendTemplate(
  admin: ReturnType<typeof createClient>,
  context: AppointmentContext,
  args: {
    templateKey: string;
    defaultLabel: string;
    phone: string;
    recipientName: string;
    variables: Record<string, string>;
    idempotencyKey: string;
  },
): Promise<SendResult> {
  if (!isMelipayamakEnabled(context.secret)) return "skipped";
  const phone = normalizeIranMobile(args.phone);
  if (!phone || !context.business.created_by) return "skipped";

  const templateResult = await admin.from("sms_templates")
    .select("label,body,is_enabled,pattern_code,pattern_variables")
    .eq("business_id", context.appointment.business_id)
    .eq("template_key", args.templateKey)
    .maybeSingle();
  if (templateResult.error || !templateResult.data) return "skipped";

  const template = templateResult.data as SmsTemplateRow;
  if (template.is_enabled !== true) return "skipped";
  const bodyId = text(template.pattern_code);
  const variableKeys = Array.isArray(template.pattern_variables)
    ? template.pattern_variables.map((value) => String(value))
    : [];
  if (!/^\d{1,12}$/.test(bodyId) || variableKeys.length === 0) return "skipped";

  const variableValues = variableKeys.map((key) =>
    text(args.variables[key]).replace(/[;\r\n]/g, " ").trim()
  );
  if (variableValues.some((value) => value.length === 0)) return "skipped";

  let approvedCounts: Map<string, number>;
  try {
    approvedCounts = await approvedBodyCounts(context.secret);
  } catch (error) {
    console.error("sms-reminders could not verify approved patterns", error);
    return "skipped";
  }
  if (approvedCounts.get(bodyId) !== variableValues.length) return "skipped";

  const renderedContent = variableKeys.reduce(
    (body, key, index) => body.replaceAll(key, variableValues[index]),
    text(template.body),
  );
  if (!renderedContent) return "skipped";

  const logResult = await admin.from("sms_messages").insert({
    business_id: context.appointment.business_id,
    appointment_id: context.appointment.id,
    recipient_name: args.recipientName,
    phone,
    template_key: args.templateKey,
    template_label: text(template.label) || args.defaultLabel,
    content: renderedContent,
    status: "pending",
    idempotency_key: args.idempotencyKey,
    created_by: context.business.created_by,
  }).select("id").single();

  if (logResult.error || !logResult.data?.id) {
    // A unique idempotency conflict means this event was already attempted.
    if (String(logResult.error?.code ?? "") !== "23505") {
      console.error("sms-reminders log insert failed", logResult.error);
      return "failed";
    }
    return "skipped";
  }

  const form = new URLSearchParams({
    username: text(context.secret.username),
    password: text(context.secret.api_key),
    text: variableValues.join(";"),
    to: phone,
    bodyId,
  });

  try {
    const response = await fetch("https://rest.payamak-panel.com/api/SendSMS/BaseServiceNumber", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form.toString(),
      redirect: "error",
      signal: AbortSignal.timeout(10_000),
    });
    const raw = (await response.text()).trim().replace(/^"|"$/g, "");
    if (response.ok && /^[0-9]{16,}$/.test(raw)) {
      await admin.from("sms_messages").update({
        status: "sent",
        provider_message_id: raw,
        sent_at: new Date().toISOString(),
      }).eq("id", logResult.data.id);
      return "sent";
    }

    await admin.from("sms_messages").update({
      status: "failed",
      error: `ارسال پیامک ناموفق بود (کد ${raw || response.status}).`,
    }).eq("id", logResult.data.id);
    return "failed";
  } catch (error) {
    await admin.from("sms_messages").update({
      status: "failed",
      error: "ارتباط با درگاه ملی‌پیامک برقرار نشد.",
    }).eq("id", logResult.data.id);
    console.error("sms-reminders provider request failed", error);
    return "failed";
  }
}

async function sendAdminBookingCreated(
  admin: ReturnType<typeof createClient>,
  businessId: string,
  appointmentId: string,
): Promise<Json> {
  const result = await admin.from("appointments")
    .select("id,business_id,reference,customer_id,starts_at,status")
    .eq("business_id", businessId)
    .eq("id", appointmentId)
    .is("deleted_at", null)
    .maybeSingle();
  if (result.error || !result.data) return { status: "skipped", reason: "appointment_not_found" };

  const context = await loadAppointmentContext(admin, result.data);
  if (!context) return { status: "skipped", reason: "appointment_context_unavailable" };

  const profile = asMap(context.settings.profile);
  const phone = text(profile.mobile);
  const values = appointmentValues(context);
  const outcome = await sendTemplate(admin, context, {
    templateKey: "admin_booking_created",
    defaultLabel: "ثبت نوبت جدید برای ادمین",
    phone,
    recipientName: "مدیر مجموعه",
    variables: values,
    idempotencyKey: `admin-booking-created:${appointmentId}`,
  });
  return { status: outcome, appointment_id: appointmentId };
}

async function runScheduledReminders(
  admin: ReturnType<typeof createClient>,
): Promise<Json> {
  const now = new Date();
  const windowEnd = new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000);
  const query = await admin.from("appointments")
    .select("id,business_id,reference,customer_id,starts_at,status")
    .in("status", ["pending", "confirmed"])
    .is("deleted_at", null)
    .gte("starts_at", now.toISOString())
    .lte("starts_at", windowEnd.toISOString())
    .order("starts_at", { ascending: true })
    .limit(1000);

  if (query.error) {
    console.error("sms-reminders appointments query failed", query.error);
    return { error: "appointments_query_failed" };
  }

  let scanned = 0;
  let sent = 0;
  let skipped = 0;
  let failed = 0;

  for (const appointment of query.data ?? []) {
    scanned++;
    try {
      const context = await loadAppointmentContext(admin, appointment);
      if (!context || !isMelipayamakEnabled(context.secret)) {
        skipped++;
        continue;
      }

      const startsAt = new Date(context.appointment.starts_at);
      const values = appointmentValues(context);
      const notifications = asMap(context.settings.notifications);
      const profile = asMap(context.settings.profile);
      const adminPhone = text(profile.mobile);

      // Admin reminder offsets are fully custom (1–720 hours), unlike the
      // customer's separate preset reminder schedule.
      const rawAdminHours = Array.isArray(notifications.admin_reminder_hours)
        ? notifications.admin_reminder_hours
        : [];
      const adminHours = [...new Set(rawAdminHours
        .map((value) => Number(value))
        .filter((value) => Number.isInteger(value) && value >= 1 && value <= 720))]
        .sort((a, b) => a - b);
      const dueAdminHours = adminHours.filter((hours) => {
        const dueAt = startsAt.getTime() - hours * 60 * 60 * 1000;
        return now.getTime() >= dueAt && now.getTime() < dueAt + 3 * 60 * 1000;
      });

      for (const hours of dueAdminHours) {
        const adminValues = {
          ...values,
          "{مدت باقی‌مانده}": `${faNumber(hours)} ساعت`,
        };
        const outcome = await sendTemplate(admin, context, {
          templateKey: "admin_reminder",
          defaultLabel: "یادآوری نوبت برای ادمین",
          phone: adminPhone,
          recipientName: "مدیر مجموعه",
          variables: adminValues,
          idempotencyKey: `admin-reminder:${context.appointment.id}:${hours}:${context.appointment.starts_at}`,
        });
        if (outcome === "sent") sent++;
        else if (outcome === "failed") failed++;
        else skipped++;
      }

      // Existing customer reminders remain separate and keep their own switch,
      // schedule, destination, templates, and idempotency keys.
      if (notifications.reminder_enabled !== false) {
        const rawHours = Array.isArray(notifications.reminder_hours)
          ? notifications.reminder_hours
          : [24, 2];
        const customerHours = [...new Set(rawHours
          .map((value) => Number(value))
          .filter((value) => Number.isInteger(value) && value > 0 && value <= 720))];
        const dueCustomerHours = customerHours.filter((hours) => {
          const dueAt = startsAt.getTime() - hours * 60 * 60 * 1000;
          return now.getTime() >= dueAt && now.getTime() < dueAt + 60 * 60 * 1000;
        });

        for (const hours of dueCustomerHours) {
          const templateKey = hours === 24 ? "reminder" : `reminder-${hours}h`;
          const outcome = await sendTemplate(admin, context, {
            templateKey,
            defaultLabel: "یادآوری نوبت",
            phone: text(context.customer.phone),
            recipientName: text(context.customer.full_name),
            variables: values,
            idempotencyKey: `reminder:${context.appointment.id}:${templateKey}:${context.appointment.starts_at}`,
          });
          if (outcome === "sent") sent++;
          else if (outcome === "failed") failed++;
          else skipped++;
        }
      }
    } catch (error) {
      console.error("sms-reminders appointment failed", appointment.id, error);
      failed++;
    }
  }

  return { scanned, sent, skipped, failed, processed_at: now.toISOString() };
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const authorization = req.headers.get("Authorization") ?? "";
  if (!serviceKey) return json({ error: "dispatcher_unavailable" }, 503);

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Online booking invokes this function with the project's service-role key.
  // The one-minute Cron uses a separate random token stored in Vault; validate
  // it through an RPC executable only by service_role.
  if (authorization !== `Bearer ${serviceKey}`) {
    const bearerToken = authorization.startsWith("Bearer ")
      ? authorization.slice("Bearer ".length).trim()
      : "";
    const validation = bearerToken
      ? await admin.rpc("is_sms_cron_token_valid", { p_token: bearerToken })
      : { data: false, error: null };
    if (validation.error || validation.data !== true) {
      return json({ error: "forbidden" }, 403);
    }
  }

  try {
    const body = await req.json().catch(() => ({})) as Json;
    if (body.action === "booking-created") {
      const businessId = text(body.business_id);
      const appointmentId = text(body.appointment_id);
      if (!businessId || !appointmentId) {
        return json({ error: "business_id_and_appointment_id_required" }, 400);
      }
      const result = await sendAdminBookingCreated(admin, businessId, appointmentId);
      return json({ event: "booking-created", ...result });
    }

    const result = await runScheduledReminders(admin);
    return json(result, result.error ? 500 : 200);
  } catch (error) {
    console.error("sms-reminders dispatcher failed", error);
    return json({ error: "dispatcher_failed" }, 500);
  }
});

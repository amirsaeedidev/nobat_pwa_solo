// Scheduled dispatcher for automatic Melipayamak appointment reminders.
// Invoke once per minute from Supabase Cron using the project's service-role key.

import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const corsHeaders = { "Content-Type": "application/json" };

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: corsHeaders });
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

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const authorization = req.headers.get("Authorization") ?? "";
  if (!serviceKey || authorization !== `Bearer ${serviceKey}`) {
    return json({ error: "forbidden" }, 403);
  }

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const now = new Date();
  const windowEnd = new Date(now.getTime() + 24 * 60 * 60 * 1000);
  const appointments = await admin.from("appointments")
    .select("id,business_id,reference,customer_id,starts_at,status")
    .in("status", ["pending", "confirmed"])
    .is("deleted_at", null)
    .gte("starts_at", now.toISOString())
    .lte("starts_at", windowEnd.toISOString())
    .limit(500);
  if (appointments.error) {
    console.error("sms-reminders appointments query failed", appointments.error);
    return json({ error: "appointments_query_failed" }, 500);
  }

  let scanned = 0;
  let sent = 0;
  let skipped = 0;
  let failed = 0;

  for (const appointment of appointments.data ?? []) {
    scanned++;
    try {
      const startsAt = new Date(String(appointment.starts_at));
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
      const customer = customerResult.data;
      const business = businessResult.data;
      const settings = settingsResult.data?.settings as Record<string, unknown> | null;
      const notifications = (settings?.notifications ?? {}) as Record<string, unknown>;
      const secret = secretResult.data;
      const providerName = String(secret?.provider_name ?? "").toLowerCase();
      if (!customer || !business || !secret || secret.is_enabled !== true ||
          secret.pattern_mode === false ||
          !(providerName.includes("ملی") || providerName.includes("melipayamak")) ||
          notifications.reminder_enabled === false) {
        skipped++;
        continue;
      }

      const rawHours = Array.isArray(notifications.reminder_hours)
        ? notifications.reminder_hours
        : [24, 2];
      const reminderHours = rawHours.map((value) => Number(value))
        .filter((value) => Number.isInteger(value) && value > 0 && value <= 720);
      const dueHours = reminderHours.filter((hours) => {
        const dueAt = startsAt.getTime() - hours * 60 * 60 * 1000;
        return now.getTime() >= dueAt && now.getTime() < dueAt + 60 * 60 * 1000;
      });
      if (dueHours.length === 0) {
        skipped++;
        continue;
      }

      const serviceName = (servicesResult.data ?? [])
        .map((row) => String(row.title_snapshot ?? ""))
        .filter(Boolean).join("، ");
      const timeZone = String(business.timezone ?? "Asia/Tehran");
      const values: Record<string, string> = {
        "{نام مشتری}": String(customer.full_name ?? ""),
        "{نام خدمت}": serviceName,
        "{تاریخ نوبت}": formatDate(startsAt, timeZone),
        "{ساعت نوبت}": formatTime(startsAt, timeZone),
        "{کد پیگیری}": String(appointment.reference ?? ""),
        "{نام مجموعه}": String(business.name ?? ""),
      };

      for (const hours of dueHours) {
        const templateKey = hours === 24 ? "reminder" : `reminder-${hours}h`;
        const templateResult = await admin.from("sms_templates")
          .select("label,body,is_enabled,pattern_code,pattern_variables")
          .eq("business_id", appointment.business_id)
          .eq("template_key", templateKey)
          .maybeSingle();
        const template = templateResult.data;
        if (templateResult.error || !template || template.is_enabled !== true) {
          skipped++;
          continue;
        }
        const bodyId = String(template.pattern_code ?? "").trim();
        const variableKeys = Array.isArray(template.pattern_variables)
          ? template.pattern_variables.map((value: unknown) => String(value))
          : [];
        if (!/^[0-9]{1,12}$/.test(bodyId) || variableKeys.length === 0) {
          skipped++;
          continue;
        }
        const variableValues = variableKeys.map((key: string) => String(values[key] ?? "").replace(/[;\r\n]/g, " ").trim());
        if (variableValues.some((value: string) => value.length === 0)) {
          skipped++;
          continue;
        }

        const phone = String(customer.phone ?? "").trim();
        if (!/^09[0-9]{9}$/.test(phone)) {
          skipped++;
          continue;
        }

        const bodiesForm = new URLSearchParams({
          username: String(secret.username ?? ""),
          password: String(secret.api_key ?? ""),
          keyword: "",
          status: "-1",
        });
        const bodiesResponse = await fetch("https://rest.payamak-panel.com/api/ShareService/GetBodies", {
          method: "POST",
          headers: { "Content-Type": "application/x-www-form-urlencoded", Accept: "application/json" },
          body: bodiesForm.toString(),
          redirect: "error",
          signal: AbortSignal.timeout(10_000),
        });
        const bodiesPayload = await bodiesResponse.json().catch(() => ({})) as Record<string, unknown>;
        const bodiesBase = (bodiesPayload.MyBase ?? bodiesPayload) as Record<string, unknown>;
        const approvedRows = Array.isArray(bodiesPayload.Data) ? bodiesPayload.Data : [];
        const approvedBody = approvedRows.find((row) => {
          const item = row as Record<string, unknown>;
          return String(item.BodyID ?? "") === bodyId && Number(item.BodyStatus ?? 0) === 1;
        }) as Record<string, unknown> | undefined;
        const indexes = approvedBody
          ? [...String(approvedBody.Body ?? "").matchAll(/\{(\d+)\}/g)].map((match) => Number(match[1]))
          : [];
        const expectedCount = indexes.length === 0 ? 0 : Math.max(...indexes) + 1;
        const indexesAreContiguous = new Set(indexes).size === expectedCount &&
          Array.from({ length: expectedCount }, (_, index) => indexes.includes(index)).every(Boolean);
        if (!bodiesResponse.ok || Number(bodiesBase.RetStatus ?? 0) !== 1 ||
            !approvedBody || expectedCount !== variableKeys.length || !indexesAreContiguous) {
          skipped++;
          continue;
        }

        // Log only after the provider confirms this BodyID is approved.
        // This lets the next cron tick retry temporary panel failures instead
        // of permanently consuming the idempotency key with a pending row.
        const idempotencyKey = `reminder:${appointment.id}:${templateKey}:${appointment.starts_at}`;
        const renderedContent = variableKeys.reduce(
          (text: string, key: string, index: number) => text.replaceAll(key, variableValues[index]),
          String(template.body ?? ""),
        );
        const logResult = await admin.from("sms_messages").insert({
          business_id: appointment.business_id,
          appointment_id: appointment.id,
          recipient_name: String(customer.full_name ?? ""),
          phone,
          template_key: templateKey,
          template_label: String(template.label ?? "یادآوری نوبت"),
          content: renderedContent,
          status: "pending",
          idempotency_key: idempotencyKey,
          created_by: business.created_by,
        }).select("id").single();
        if (logResult.error) {
          // A unique idempotency conflict means this reminder was already attempted.
          skipped++;
          continue;
        }

        const form = new URLSearchParams({
          username: String(secret.username ?? ""),
          password: String(secret.api_key ?? ""),
          text: variableValues.join(";"),
          to: String(customer.phone ?? ""),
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
            sent++;
          } else {
            await admin.from("sms_messages").update({
              status: "failed",
              error: `ارسال یادآوری ناموفق بود (کد ${raw || response.status}).`,
            }).eq("id", logResult.data.id);
            failed++;
          }
        } catch (sendError) {
          await admin.from("sms_messages").update({
            status: "failed",
            error: "ارتباط با درگاه ملی‌پیامک برقرار نشد.",
          }).eq("id", logResult.data.id);
          console.error("sms-reminders provider request failed", sendError);
          failed++;
        }
      }
    } catch (error) {
      console.error("sms-reminders appointment failed", appointment.id, error);
      failed++;
    }
  }

  return json({ scanned, sent, skipped, failed, processed_at: now.toISOString() });
});

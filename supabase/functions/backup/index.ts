// DateTime — business backup edge function.
//
// Creates JSON snapshots of the salon data (services, customers, appointments,
// payments, expenses, SMS, activity and settings) and stores them in
// `business_backups`. The app triggers a daily automatic backup after login
// and the owner can create/download snapshots from settings.
//
// Deploy: supabase functions deploy backup
//
// Request (POST JSON): { "business_id": "...", "action": "create" | "list"
//   | "download", "kind"?: "auto" | "manual", "backup_id"?: "..." }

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

  const client = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    { global: { headers: { Authorization: authHeader } }, auth: { persistSession: false } },
  );

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch (_) {
    return json({ error: "invalid_json" }, 400);
  }

  const businessId = String(body.business_id ?? "").trim();
  if (!businessId) return json({ error: "invalid_request" }, 400);

  // Full database snapshots are intentionally disabled. Reversible changes
  // are restored through the audited activity log and its atomic undo RPC.
  return json({ error: "full_backup_disabled", recovery: "activity_undo" }, 410);

  try {
    if (action === "list") {
      const rows = await client
        .from("business_backups")
        .select("id, kind, size_bytes, created_at")
        .eq("business_id", businessId)
        .order("created_at", { ascending: false })
        .limit(30);
      if (rows.error) throw rows.error;
      return json({ backups: rows.data ?? [] });
    }

    if (action === "download") {
      const backupId = String(body.backup_id ?? "").trim();
      if (!backupId) return json({ error: "invalid_request" }, 400);
      const row = await client
        .from("business_backups")
        .select("id, payload, created_at")
        .eq("business_id", businessId)
        .eq("id", backupId)
        .maybeSingle();
      if (row.error) throw row.error;
      if (!row.data) return json({ error: "not_found" }, 404);
      return json({ backup: row.data });
    }

    if (action === "create") {
      const kind = body.kind === "manual" ? "manual" : "auto";
      const [
        services,
        customers,
        appointments,
        appointmentServices,
        payments,
        expenses,
        sms,
        activity,
        settings,
        employees,
        workingHours,
        holidays,
      ] = await Promise.all([
        client.from("services").select("*").eq("business_id", businessId),
        client.from("customers").select("*").eq("business_id", businessId),
        client.from("appointments").select("*").eq("business_id", businessId).order("starts_at", { ascending: false }).limit(2000),
        client.from("appointment_services").select("*").eq("business_id", businessId).limit(4000),
        client.from("appointment_payments").select("*").eq("business_id", businessId).limit(2000),
        client.from("business_expenses").select("*").eq("business_id", businessId).limit(2000),
        client.from("sms_messages").select("id, recipient_name, phone, template_key, template_label, content, status, error, cost, created_at, sent_at, delivered_at").eq("business_id", businessId).order("created_at", { ascending: false }).limit(1000),
        client.from("business_activity_events").select("id, type, title, description, actor_name, entity_type, entity_id, operation_type, created_at").eq("business_id", businessId).order("created_at", { ascending: false }).limit(1000),
        client.from("business_settings").select("settings").eq("business_id", businessId).maybeSingle(),
        client.from("employees").select("id, full_name, phone, email, is_active, hired_on").eq("business_id", businessId),
        client.from("employee_working_hours").select("*").eq("business_id", businessId),
        client.from("business_holidays").select("*").eq("business_id", businessId),
      ]);

      const payload = {
        version: 1,
        business_id: businessId,
        created_at: new Date().toISOString(),
        services: services.data ?? [],
        customers: customers.data ?? [],
        appointments: appointments.data ?? [],
        appointment_services: appointmentServices.data ?? [],
        payments: payments.data ?? [],
        expenses: expenses.data ?? [],
        sms: sms.data ?? [],
        activity: activity.data ?? [],
        settings: settings.data?.settings ?? {},
        employees: employees.data ?? [],
        working_hours: workingHours.data ?? [],
        holidays: holidays.data ?? [],
      };
      const serialized = JSON.stringify(payload);
      const insert = await client
        .from("business_backups")
        .insert({
          business_id: businessId,
          kind,
          payload,
          size_bytes: serialized.length,
        })
        .select("id, kind, size_bytes, created_at")
        .single();
      if (insert.error) throw insert.error;
      return json({ backup: insert.data });
    }

    return json({ error: "invalid_action" }, 400);
  } catch (error) {
    const message = String((error as { message?: string })?.message ?? error);
    if (message.includes("permission") || message.includes("42501")) {
      return json({ error: "forbidden" }, 403);
    }
    return json({ error: "backup_failed", detail: message }, 500);
  }
});

// DateTime — public booking edge function (solo salon edition).
//
// Serves the customer-facing booking page (`/book`) without exposing tenant
// tables to the browser. Every query runs with the server-side service role;
// the browser only ever sends a public slug and public booking fields.
//
// Deploy:
//   supabase functions deploy public-booking
//
// Environment (provided automatically by Supabase):
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY
//
// Actions (GET unless noted):
//   ?action=catalog&slug=...
//   ?action=slots&slug=...&service_id=...&date=YYYY-MM-DD
//   ?action=lookup&slug=...&phone=...            (or reference=...)
//   POST ?action=book        body: { service_id, starts_at, name, phone, note, receipt_image_base64?, receipt_mime_type? }
//   POST ?action=cancel      body: { reference, phone, reason }
//   POST ?action=reschedule  body: { reference, phone, starts_at }

import { createClient } from "npm:@supabase/supabase-js@2.45.4";
import { createTrackingCode } from "./tracking-code.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

type Json = Record<string, unknown>;

const DEFAULT_RULES = {
  allow_online_booking: true,
  allow_customer_cancel: false,
  allow_reschedule: false,
  max_reschedules: 1,
  min_hours_before_change: 2,
  max_advance_days: 30,
  require_confirmation: false,
  prevent_overlap: true,
  slot_interval_minutes: 15,
};

// deno-lint-ignore no-explicit-any
async function rateLimited(client: any, ip: string): Promise<boolean> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(ip));
  const keyHash = Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
  const result = await client.rpc("consume_public_booking_rate_limit", {
    p_key_hash: keyHash,
    p_limit: 60,
    p_window_seconds: 60,
  });
  // Fail closed: if the durable limiter is unavailable, do not allow unthrottled public traffic.
  if (result.error) {
    console.error("public-booking rate limiter unavailable");
    return true;
  }
  return result.data !== true;
}

function json(body: Json, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function error(code: string, status = 400): Response {
  return json({ error: code }, status);
}

function asInt(value: unknown, fallback: number): number {
  const parsed = typeof value === "number" ? value : Number.parseInt(String(value ?? ""), 10);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function asBool(value: unknown, fallback: boolean): boolean {
  if (typeof value === "boolean") return value;
  if (value === "true") return true;
  if (value === "false") return false;
  return fallback;
}

/** App weekday convention: Saturday = 0 … Friday = 6 (independent of host TZ). */
function appWeekday(dateIso: string): number {
  const [y, m, d] = dateIso.split("-").map((part) => Number.parseInt(part, 10));
  const utc = new Date(Date.UTC(y, (m ?? 1) - 1, d ?? 1));
  return (utc.getUTCDay() + 1) % 7;
}

/** PostgreSQL weekday convention used by employee_working_hours: Sunday = 0. */
function pgWeekday(dateIso: string): number {
  const [y, m, d] = dateIso.split("-").map((part) => Number.parseInt(part, 10));
  return new Date(Date.UTC(y, (m ?? 1) - 1, d ?? 1)).getUTCDay();
}

function toMinutes(value: unknown): number {
  const [h, m] = String(value ?? "00:00").split(":");
  return (Number.parseInt(h, 10) || 0) * 60 + (Number.parseInt(m, 10) || 0);
}

function minutesToTime(value: number): string {
  const h = Math.floor(value / 60).toString().padStart(2, "0");
  const m = (value % 60).toString().padStart(2, "0");
  return `${h}:${m}`;
}

function normalizePhone(value: unknown): string {
  return String(value ?? "").replace(/[^0-9+]/g, "");
}

interface BusinessContext {
  businessId: string;
  businessName: string;
  ownerId: string;
  ownerName: string;
  ownerUserId: string | null;
  timezone: string;
  rules: typeof DEFAULT_RULES;
  settings: Json;
  bookingForm: Json;
}

// deno-lint-ignore no-explicit-any
async function resolveBusiness(client: any, slug: string): Promise<BusinessContext | null> {
  const settingsResult = await client
    .from("business_settings")
    .select("business_id, settings, booking_form")
    .eq("settings->profile->>public_slug", slug)
    .limit(1)
    .maybeSingle();
  if (settingsResult.error || !settingsResult.data?.business_id) return null;
  const settingsRow = settingsResult.data;

  const businessId = String(settingsRow.business_id);
  const settings = (settingsRow.settings ?? {}) as Json;
  const businessResult = await client
    .from("businesses")
    .select("id, name, timezone, created_by")
    .eq("id", businessId)
    .maybeSingle();
  if (businessResult.error || !businessResult.data) return null;
  const businessRow = businessResult.data;

  const ownerResult = await client
    .from("employees")
    .select("id, full_name")
    .eq("business_id", businessId)
    .eq("is_active", true)
    .order("created_at", { ascending: true })
    .limit(1)
    .maybeSingle();
  if (ownerResult.error || !ownerResult.data) return null;
  const ownerRow = ownerResult.data;

  const rawRules = (settings.booking_rules ?? {}) as Json;
  const rules = {
    allow_online_booking: asBool(rawRules.allow_online_booking, DEFAULT_RULES.allow_online_booking),
    allow_customer_cancel: asBool(rawRules.allow_customer_cancel, DEFAULT_RULES.allow_customer_cancel),
    allow_reschedule: asBool(rawRules.allow_reschedule, DEFAULT_RULES.allow_reschedule),
    max_reschedules: asInt(rawRules.max_reschedules, DEFAULT_RULES.max_reschedules),
    min_hours_before_change: asInt(rawRules.min_hours_before_change, DEFAULT_RULES.min_hours_before_change),
    max_advance_days: asInt(rawRules.max_advance_days, DEFAULT_RULES.max_advance_days),
    require_confirmation: asBool(rawRules.require_confirmation, DEFAULT_RULES.require_confirmation),
    prevent_overlap: asBool(rawRules.prevent_overlap, DEFAULT_RULES.prevent_overlap),
    slot_interval_minutes: asInt(rawRules.slot_interval_minutes, DEFAULT_RULES.slot_interval_minutes),
  };

  return {
    businessId,
    businessName: String(businessRow.name ?? ""),
    ownerId: String(ownerRow.id),
    ownerName: String(ownerRow.full_name ?? ""),
    ownerUserId: businessRow.created_by ? String(businessRow.created_by) : null,
    timezone: String(businessRow.timezone ?? "Asia/Tehran"),
    rules,
    settings,
    bookingForm: (settingsRow.booking_form ?? { theme_id: "pastel_pink" }) as Json,
  };
}

/** Converts a business-local date+time into a UTC ISO timestamp. */
function localToUtcIso(dateIso: string, minutes: number, timezone: string): string {
  const base = new Date(`${dateIso}T${minutesToTime(minutes)}:00Z`);
  // The offset of the target timezone at that instant.
  const dtf = new Intl.DateTimeFormat("en-US", {
    timeZone: timezone,
    hour12: false,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
  });
  const parts = Object.fromEntries(dtf.formatToParts(base).map((p) => [p.type, p.value]));
  const asUtc = Date.UTC(
    Number(parts.year),
    Number(parts.month) - 1,
    Number(parts.day),
    Number(parts.hour) % 24,
    Number(parts.minute),
    Number(parts.second),
  );
  const offset = asUtc - base.getTime();
  return new Date(base.getTime() - offset).toISOString();
}

function dateOnlyInTimezone(date: Date, timezone: string): string {
  const dtf = new Intl.DateTimeFormat("en-CA", {
    timeZone: timezone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  });
  return dtf.format(date);
}

// deno-lint-ignore no-explicit-any
async function holidayInfo(client: any, business: BusinessContext, dateIso: string): Promise<{ closed: boolean; title: string | null }> {
  const specific = await client
    .from("business_holidays")
    .select("title")
    .eq("business_id", business.businessId)
    .eq("holiday_date", dateIso)
    .maybeSingle();
  if (specific.data) {
    return { closed: true, title: specific.data.title ? String(specific.data.title) : null };
  }
  const weekly = Array.isArray(business.settings.holidays) ? business.settings.holidays : [];
  const weekday = appWeekday(dateIso);
  if (weekly.map((value: unknown) => String(value)).includes(String(weekday))) {
    return { closed: true, title: "تعطیلات هفتگی" };
  }
  return { closed: false, title: null };
}

// deno-lint-ignore no-explicit-any
async function serviceRow(client: any, business: BusinessContext, serviceId: string) {
  const result = await client
    .from("services")
    .select(
      "id, title, description, category, duration_minutes, price_toman, prep_minutes, buffer_minutes, image_url, advance_days, requires_confirmation, max_per_day, direct_cost_toman, online_payment_enabled, card_transfer_enabled, receipt_upload_enabled, receipt_required, deposit_toman",
    )
    .eq("business_id", business.businessId)
    .eq("id", serviceId)
    .eq("is_active", true)
    .maybeSingle();
  if (result.error) return null;
  return result.data;
}

interface Slot {
  starts_at: string;
  is_available: boolean;
  reason: string | null;
}

// deno-lint-ignore no-explicit-any
async function buildSlots(client: any, business: BusinessContext, serviceId: string, dateIso: string) {
  const service = await serviceRow(client, business, serviceId);
  if (!service) return { error: "service_not_found" as const };

  const todayIso = dateOnlyInTimezone(new Date(), business.timezone);
  if (dateIso < todayIso) return { error: "date_out_of_booking_range" as const };
  // The salon-wide booking window is the hard upper bound; an individual
  // service may narrow it further but can never expose extra dates.
  const maxAdvance = Math.max(
    Math.min(
      asInt(service.advance_days, business.rules.max_advance_days),
      business.rules.max_advance_days,
    ),
    0,
  );
  const limit = new Date(`${todayIso}T00:00:00Z`);
  limit.setUTCDate(limit.getUTCDate() + maxAdvance);
  if (dateIso > limit.toISOString().slice(0, 10)) {
    return { error: "date_out_of_booking_range" as const };
  }

  const holiday = await holidayInfo(client, business, dateIso);
  if (holiday.closed) {
    return {
      duration_minutes: Number(service.duration_minutes ?? 30),
      price_toman: Number(service.price_toman ?? 0),
      slot_interval_minutes: business.rules.slot_interval_minutes,
      slots: [] as Slot[],
      holiday_title: holiday.title,
    };
  }

  const hoursResult = await client
    .from("employee_working_hours")
    .select("starts_at, ends_at, break_starts_at, break_ends_at, valid_from, valid_until")
    .eq("business_id", business.businessId)
    .eq("employee_id", business.ownerId)
    .eq("weekday", pgWeekday(dateIso))
    .eq("is_active", true);
  const workingHours = ((hoursResult.data ?? []) as Json[]);
  if (workingHours.length === 0) {
    return {
      duration_minutes: Number(service.duration_minutes ?? 30),
      price_toman: Number(service.price_toman ?? 0),
      slot_interval_minutes: business.rules.slot_interval_minutes,
      slots: [] as Slot[],
      holiday_title: "خارج از ساعات کاری",
    };
  }

  const dayStart = new Date(`${dateIso}T00:00:00Z`);
  dayStart.setUTCDate(dayStart.getUTCDate() - 1);
  const dayEnd = new Date(`${dateIso}T00:00:00Z`);
  dayEnd.setUTCDate(dayEnd.getUTCDate() + 2);
  const appointmentsResult = await client
    .from("appointments")
    .select("starts_at, ends_at, status")
    .eq("business_id", business.businessId)
    .in("status", ["pending", "confirmed"])
    .gte("starts_at", dayStart.toISOString())
    .lt("starts_at", dayEnd.toISOString());
  const busy = ((appointmentsResult.data ?? []) as Json[]).map((row) => ({
    start: new Date(String(row.starts_at)).getTime(),
    end: new Date(String(row.ends_at)).getTime(),
  }));

  const duration = asInt(service.duration_minutes, 30) + asInt(service.buffer_minutes, 0) + asInt(service.prep_minutes, 0);
  const interval = business.rules.slot_interval_minutes;
  const now = Date.now();
  const slots: Slot[] = [];
  for (const shift of workingHours) {
    const validFrom = shift.valid_from ? String(shift.valid_from) : null;
    const validUntil = shift.valid_until ? String(shift.valid_until) : null;
    if (validFrom && validFrom > dateIso) continue;
    if (validUntil && validUntil < dateIso) continue;
    const shiftStart = toMinutes(shift.starts_at);
    const shiftEnd = toMinutes(shift.ends_at);
    const breakStart = shift.break_starts_at ? toMinutes(shift.break_starts_at) : null;
    const breakEnd = shift.break_ends_at ? toMinutes(shift.break_ends_at) : null;
    for (let minute = shiftStart; minute + duration <= shiftEnd; minute += interval) {
      const slotEnd = minute + duration;
      const startsAt = localToUtcIso(dateIso, minute, business.timezone);
      const endsAt = new Date(new Date(startsAt).getTime() + duration * 60_000).toISOString();
      const startMs = new Date(startsAt).getTime();
      const endMs = new Date(endsAt).getTime();
      let available = startMs > now;
      let reason: string | null = null;
      if (!available) {
        reason = "گذشته";
      } else if (breakStart !== null && breakEnd !== null && breakStart < slotEnd && breakEnd > minute) {
        available = false;
        reason = "زمان استراحت";
      } else if (busy.some((item) => item.start < endMs && startMs < item.end)) {
        available = false;
        reason = "رزرو شده";
      }
      slots.push({ starts_at: startsAt, is_available: available, reason });
    }
  }
  slots.sort((a, b) => a.starts_at.localeCompare(b.starts_at));

  return {
    duration_minutes: duration,
    price_toman: Number(service.price_toman ?? 0),
    slot_interval_minutes: interval,
    slots,
    holiday_title: null,
  };
}

// deno-lint-ignore no-explicit-any
async function upsertCustomer(client: any, business: BusinessContext, name: string, phone: string) {
  const normalized = normalizePhone(phone);
  const existingResult = await client
    .from("customers")
    .select("id, full_name, phone")
    .eq("business_id", business.businessId)
    .eq("normalized_phone", normalized)
    .limit(1)
    .maybeSingle();
  if (existingResult.data) return existingResult.data;

  const createdResult = await client
    .from("customers")
    .insert({
      business_id: business.businessId,
      full_name: name,
      phone,
      tags: ["رزرو آنلاین"],
      created_by: business.ownerUserId,
    })
    .select("id, full_name, phone")
    .single();
  return createdResult.data;
}

interface AppointmentPayload {
  id: string;
  reference: string;
  customer_id: string;
  customer_name: string;
  customer_phone: string;
  service_id: string;
  service_title: string;
  starts_at: string;
  duration_minutes: number;
  status: string;
  note: string;
  price_toman: number;
  reschedule_count: number;
  cancel_reason: string | null;
  created_at: string;
  booking_source: string;
}

// deno-lint-ignore no-explicit-any
async function loadAppointmentPayload(client: any, appointmentId: string): Promise<AppointmentPayload | null> {
  const result = await client
    .from("appointments")
    .select(
      "id, reference, customer_id, employee_id, starts_at, ends_at, status, note, price_toman, reschedule_count, cancel_reason, created_at, booking_source, customers(full_name, phone), appointment_services(service_id, title_snapshot, duration_minutes)",
    )
    .eq("id", appointmentId)
    .maybeSingle();
  if (result.error || !result.data) return null;
  const row = result.data;
  const services = (row.appointment_services ?? []) as Json[];
  const customer = (row.customers ?? {}) as Json;
  const spanMinutes = Math.max(
    0,
    Math.round((new Date(String(row.ends_at)).getTime() - new Date(String(row.starts_at)).getTime()) / 60_000),
  );
  const duration = services.length > 0
    ? services.reduce((sum, item) => sum + asInt(item.duration_minutes, 0), 0)
    : spanMinutes;
  return {
    id: String(row.id),
    reference: String(row.reference ?? ""),
    customer_id: String(row.customer_id ?? ""),
    customer_name: String(customer.full_name ?? ""),
    customer_phone: String(customer.phone ?? ""),
    service_id: String(services[0]?.service_id ?? ""),
    service_title: services.map((item) => String(item.title_snapshot ?? "")).filter(Boolean).join("، "),
    starts_at: String(row.starts_at),
    duration_minutes: duration,
    status: String(row.status ?? "pending"),
    note: String(row.note ?? ""),
    price_toman: Number(row.price_toman ?? 0),
    reschedule_count: asInt(row.reschedule_count, 0),
    cancel_reason: row.cancel_reason ? String(row.cancel_reason) : null,
    created_at: String(row.created_at ?? ""),
    booking_source: String(row.booking_source ?? "public_form"),
  };
}

interface ReceiptImage {
  bytes: Uint8Array;
  mimeType: "image/jpeg" | "image/png" | "image/webp";
  extension: "jpg" | "png" | "webp";
}

/** Accepts either raw base64 or a data URL and verifies the actual image signature. */
function parseReceiptImage(body: Json): ReceiptImage | null {
  const rawValue = body.receipt_image_base64 ?? body.receipt_image ?? "";
  const raw = typeof rawValue === "string" ? rawValue.trim() : "";
  if (!raw) return null;
  if (raw.length > 7_100_000) throw new Error("RECEIPT_TOO_LARGE");

  const dataUrl = raw.match(/^data:(image\/(?:jpeg|png|webp));base64,([A-Za-z0-9+/=\r\n]+)$/i);
  const mimeType = String(dataUrl?.[1] ?? body.receipt_mime_type ?? "").toLowerCase();
  const base64 = (dataUrl?.[2] ?? raw).replace(/\s/g, "");
  const allowed = ["image/jpeg", "image/png", "image/webp"];
  if (!allowed.includes(mimeType)) throw new Error("RECEIPT_MIME_NOT_ALLOWED");

  let binary: string;
  try {
    binary = atob(base64);
  } catch {
    throw new Error("RECEIPT_BASE64_INVALID");
  }
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) {
    bytes[index] = binary.charCodeAt(index);
  }
  if (bytes.length === 0 || bytes.length > 5 * 1024 * 1024) {
    throw new Error("RECEIPT_TOO_LARGE");
  }

  const isPng = bytes.length >= 8 &&
    bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47 &&
    bytes[4] === 0x0d && bytes[5] === 0x0a && bytes[6] === 0x1a && bytes[7] === 0x0a;
  const isJpeg = bytes.length >= 3 &&
    bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  const isWebp = bytes.length >= 12 &&
    String.fromCharCode(...bytes.slice(0, 4)) === "RIFF" &&
    String.fromCharCode(...bytes.slice(8, 12)) === "WEBP";

  if (
    (mimeType === "image/png" && !isPng) ||
    (mimeType === "image/jpeg" && !isJpeg) ||
    (mimeType === "image/webp" && !isWebp)
  ) {
    throw new Error("RECEIPT_SIGNATURE_MISMATCH");
  }

  return {
    bytes,
    mimeType: mimeType as ReceiptImage["mimeType"],
    extension: mimeType === "image/jpeg" ? "jpg" : mimeType === "image/png" ? "png" : "webp",
  };
}

async function verifyTurnstile(token: string, remoteIp: string): Promise<boolean> {
  const secret = Deno.env.get("TURNSTILE_SECRET_KEY") ?? "";
  if (!secret || !token) return false;
  const body = new URLSearchParams({ secret, response: token });
  if (remoteIp) body.set("remoteip", remoteIp);
  try {
    const response = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body,
    });
    if (!response.ok) return false;
    const result = await response.json() as { success?: boolean };
    return result.success === true;
  } catch {
    return false;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const contentLength = Number(req.headers.get("content-length") ?? 0);
  if (req.method === "POST" && contentLength > 8_000_000) return error("request_too_large", 413);

  const ip = req.headers.get("cf-connecting-ip")?.trim()
    ?? req.headers.get("x-real-ip")?.trim()
    ?? req.headers.get("x-forwarded-for")?.split(",")[0]?.trim()
    ?? "unknown";

  const url = new URL(req.url);
  const action = url.searchParams.get("action") ?? "";
  const slug = (url.searchParams.get("slug") ?? "").trim();
  if (!slug) return error("public_booking_not_found", 404);

  const client = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

  if (await rateLimited(client, ip)) return error("rate_limit_exceeded", 429);

  try {
    const business = await resolveBusiness(client, slug);
    if (!business) return error("public_booking_not_found", 404);

    if (action === "config") {
      const security = (business.settings.security ?? {}) as Json;
      return json({ turnstile_enabled: asBool(security.turnstile_enabled, true) });
    }

    if (action === "catalog") {
      if (!business.rules.allow_online_booking) return error("online_booking_disabled", 403);
      const servicesResult = await client
        .from("services")
        .select(
          "id, title, description, category, duration_minutes, price_toman, prep_minutes, buffer_minutes, image_url, advance_days, requires_confirmation, max_per_day, sort_order, online_payment_enabled, card_transfer_enabled, receipt_upload_enabled, receipt_required, deposit_toman",
        )
        .eq("business_id", business.businessId)
        .eq("is_active", true)
        .order("sort_order", { ascending: true })
        .order("created_at", { ascending: true });
      if (servicesResult.error) {
        console.error("public-booking catalog failed", servicesResult.error);
        return error("catalog_failed", 500);
      }
      const profile = (business.settings.profile ?? {}) as Json;
      const security = (business.settings.security ?? {}) as Json;
      const location = (business.settings.location ?? {}) as Json;
      const payment = (business.settings.payment ?? {}) as Json;
      const gallerySource = Array.isArray(business.bookingForm.gallery)
        ? business.bookingForm.gallery
        : Array.isArray(business.settings.gallery)
          ? business.settings.gallery
          : Array.isArray(profile.gallery) ? profile.gallery : [];
      const gallery = gallerySource
        .map((item) => {
          const value = typeof item === "string" ? item : "";
          if (!value) return null;
          if (/^https:\/\//i.test(value)) return value;
          return client.storage.from("business-gallery").getPublicUrl(value).data.publicUrl;
        })
        .filter((value): value is string => Boolean(value));
      return json({
        business: {
          name: business.businessName,
          phone: String(profile.mobile ?? profile.phone ?? ""),
          call_button_enabled: asBool(security.floating_call_button_enabled, true),
          logo_url: String(profile.logo_url ?? ""),
          instagram_url: String(profile.instagram ?? ""),
          form: business.bookingForm,
          location: {
            address: String(location.address ?? ""),
            latitude: Number(location.latitude ?? 0),
            longitude: Number(location.longitude ?? 0),
            image_url: String(location.image_url ?? ""),
          },
          gallery,
          payment: {
            enabled: payment.enabled === true,
            bank_name: payment.enabled === true ? String(payment.bank_name ?? "") : "",
            card_number: payment.enabled === true ? String(payment.card_number ?? "").replace(/\D/g, "") : "",
            card_holder: payment.enabled === true ? String(payment.card_holder ?? "") : "",
            sheba: payment.enabled === true ? String(payment.sheba ?? "") : "",
            instructions: payment.enabled === true ? String(payment.instructions ?? "") : "",
            bank_logo_url: payment.enabled === true ? String(payment.bank_logo_url ?? "") : "",
          },
        },
        services: servicesResult.data ?? [],
        slot_interval_minutes: business.rules.slot_interval_minutes,
        max_advance_days: business.rules.max_advance_days,
        security: { turnstile_enabled: asBool((business.settings.security as Json | undefined)?.turnstile_enabled, true) },
      });
    }

    if (action === "calendar") {
      if (!business.rules.allow_online_booking) return error("online_booking_disabled", 403);
      const serviceId = url.searchParams.get("service_id") ?? "";
      const startDate = url.searchParams.get("start_date") ?? "";
      const requestedDays = asInt(url.searchParams.get("days"), 30);
      if (!serviceId || !/^\d{4}-\d{2}-\d{2}$/.test(startDate) || !Number.isInteger(requestedDays) || requestedDays < 1 || requestedDays > 60) {
        return error("invalid_request");
      }
      const service = await serviceRow(client, business, serviceId);
      if (!service) return error("service_not_found", 404);
      const maxDays = Math.min(requestedDays, Math.max(0, Math.min(asInt(service.advance_days, business.rules.max_advance_days), business.rules.max_advance_days)) + 1);
      const start = new Date(startDate + "T00:00:00Z");
      if (Number.isNaN(start.getTime()) || start.toISOString().slice(0, 10) !== startDate) return error("invalid_request");
      const dates: Array<{ date: string; is_available: boolean; reason: string | null }> = [];
      for (let offset = 0; offset < maxDays; offset += 1) {
        const date = new Date(start);
        date.setUTCDate(date.getUTCDate() + offset);
        const dateIso = date.toISOString().slice(0, 10);
        const availability = await buildSlots(client, business, serviceId, dateIso);
        if ("error" in availability) {
          dates.push({ date: dateIso, is_available: false, reason: availability.error === "date_out_of_booking_range" ? "خارج از بازه رزرو" : "دریافت ظرفیت ناموفق بود" });
          continue;
        }
        const slots = availability.slots as Slot[];
        const available = slots.some((slot) => slot.is_available);
        dates.push({ date: dateIso, is_available: available, reason: available ? null : availability.holiday_title || (slots.length ? "تکمیل ظرفیت" : "خارج از ساعات کاری") });
      }
      return json({ dates });
    }

    if (action === "slots") {
      if (!business.rules.allow_online_booking) return error("online_booking_disabled", 403);
      const serviceId = url.searchParams.get("service_id") ?? "";
      const date = url.searchParams.get("date") ?? "";
      if (!serviceId || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return error("invalid_request");
      const result = await buildSlots(client, business, serviceId, date);
      if ("error" in result) return error(String(result.error ?? "slots_unavailable"));
      return json(result);
    }

    if (action === "book" && req.method === "POST") {
      if (!business.rules.allow_online_booking) return error("online_booking_disabled", 403);
      const body = (await req.json().catch(() => ({}))) as Json;
      const security = (business.settings.security ?? {}) as Json;
      const turnstileEnabled = asBool(security.turnstile_enabled, true);
      const turnstileToken = String(body.turnstile_token ?? "");
      if (turnstileEnabled && !await verifyTurnstile(turnstileToken, ip)) return error("human_verification_failed", 403);
      let receiptImage: ReceiptImage | null;
      try {
        receiptImage = parseReceiptImage(body);
      } catch (receiptError) {
        const code = receiptError instanceof Error ? receiptError.message : "INVALID_RECEIPT_IMAGE";
        return error(code, code === "RECEIPT_TOO_LARGE" ? 413 : 400);
      }
      const serviceId = String(body.service_id ?? "");
      const startsAtRaw = String(body.starts_at ?? "");
      const name = String(body.name ?? "").trim();
      const phone = String(body.phone ?? "").trim();
      const note = String(body.note ?? "").trim();
      if (name.length < 2 || name.length > 160) return error("invalid_name");
      if (normalizePhone(phone).length < 10 || phone.length > 32) return error("invalid_phone");
      if (!serviceId || !startsAtRaw) return error("invalid_request");

      const startsAt = new Date(startsAtRaw);
      if (Number.isNaN(startsAt.getTime())) return error("invalid_request");
      const dateIso = dateOnlyInTimezone(startsAt, business.timezone);
      const availability = await buildSlots(client, business, serviceId, dateIso);
      if ("error" in availability) return error(String(availability.error ?? "availability_unavailable"));
      const match = (availability.slots as Slot[]).find(
        (slot) => Math.abs(new Date(slot.starts_at).getTime() - startsAt.getTime()) < 60_000,
      );
      if (!match) return error("date_out_of_booking_range");
      if (!match.is_available) return error("slot_unavailable", 409);

      const service = await serviceRow(client, business, serviceId);
      if (!service) return error("service_not_found");
      const receiptEnabled = asBool(service.receipt_upload_enabled, false);
      const receiptRequired = receiptEnabled && asBool(service.receipt_required, false);
      if (receiptImage && !receiptEnabled) return error("receipt_upload_disabled", 422);
      if (receiptRequired && !receiptImage) return error("receipt_required", 422);
      const depositToman = Math.max(0, asInt(service.deposit_toman, 0));
      if (depositToman > Number(availability.price_toman ?? 0)) return error("invalid_service_deposit", 422);

      const customer = await upsertCustomer(client, business, name, phone);
      if (!customer?.id) return error("invalid_phone");

      const appointmentId = crypto.randomUUID();
      const receiptPath = receiptImage
        ? `${business.businessId}/${appointmentId}/${crypto.randomUUID()}.${receiptImage.extension}`
        : null;

      if (receiptImage && receiptPath) {
        const upload = await client.storage
          .from("appointment-receipts")
          .upload(receiptPath, receiptImage.bytes.buffer as ArrayBuffer, {
            contentType: receiptImage.mimeType,
            cacheControl: "3600",
            upsert: false,
          });
        if (upload.error) {
          console.error("public-booking receipt upload failed", upload.error);
          return error("receipt_upload_failed", 500);
        }
      }

      // The database unique constraint arbitrates simultaneous requests. On a
      // reference collision, generate another code and retry the insert.
      let reference = "";
      let insert: { data: { id: string } | null; error: { code?: string; message?: string } | null } = { data: null, error: null };
      for (let attempt = 0; attempt < 12; attempt += 1) {
        reference = createTrackingCode();
        const idempotencyKey = `public-${reference}`;
        insert = await client
          .from("appointments")
          .insert({
            id: appointmentId,
            business_id: business.businessId,
            reference,
            customer_id: customer.id,
            employee_id: business.ownerId,
            starts_at: match.starts_at,
            ends_at: new Date(new Date(match.starts_at).getTime() + availability.duration_minutes * 60_000).toISOString(),
            status: receiptImage || receiptRequired || business.rules.require_confirmation || Boolean(service.requires_confirmation) ? "pending" : "confirmed",
            booking_source: "public_form",
            note,
            price_toman: availability.price_toman,
            idempotency_key: idempotencyKey,
            created_by: business.ownerUserId,
          })
          .select("id")
          .single();
        if (!insert.error) break;
        if (String(insert.error.code) === "23505") continue;
        break;
      }
      if (insert.error || !insert.data) {
        if (receiptPath) await client.storage.from("appointment-receipts").remove([receiptPath]);
        if (String(insert.error?.code) === "23P01") return error("slot_conflict", 409);
        if (String(insert.error?.code) === "23505") return error("tracking_code_generation_failed", 503);
        console.error("public-booking insert failed", insert.error);
        return error("booking_failed", 500);
      }

      const serviceInsert = await client.from("appointment_services").insert({
        business_id: business.businessId,
        appointment_id: appointmentId,
        service_id: serviceId,
        title_snapshot: String(service.title ?? ""),
        duration_minutes: asInt(service.duration_minutes, 30),
        price_toman: asInt(service.price_toman, 0),
        sort_order: 0,
      });
      if (serviceInsert.error) {
        console.error("public-booking service snapshot failed", serviceInsert.error);
      }

      let receiptId: string | null = null;
      if (receiptImage && receiptPath) {
        const receiptInsert = await client.from("appointment_receipts").insert({
          business_id: business.businessId,
          appointment_id: appointmentId,
          storage_path: receiptPath,
          mime_type: receiptImage.mimeType,
          file_size_bytes: receiptImage.bytes.length,
          status: "pending",
        }).select("id").single();

        if (receiptInsert.error) {
          console.error("public-booking receipt record failed", receiptInsert.error);
          await client.storage.from("appointment-receipts").remove([receiptPath]);
          await client.from("appointments").update({
            status: "rejected",
            cancel_reason: "ثبت رسید پرداخت ناموفق بود",
          }).eq("id", appointmentId).eq("business_id", business.businessId);
          return error("receipt_save_failed", 500);
        }
        receiptId = String(receiptInsert.data.id);
      }

      // Notify the manager immediately after the customer booking and any receipt
      // review record have been persisted. SMS failure must never roll back a
      // valid booking or block the customer's confirmation page.
      try {
        const projectUrl = Deno.env.get("SUPABASE_URL") ?? "";
        const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
        if (projectUrl && serviceRoleKey) {
          const smsBaseUrl = projectUrl.endsWith("/") ? projectUrl.slice(0, -1) : projectUrl;
          const smsResponse = await fetch(`${smsBaseUrl}/functions/v1/sms-reminders`, {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              "Authorization": `Bearer ${serviceRoleKey}`,
            },
            body: JSON.stringify({
              action: "booking-created",
              business_id: business.businessId,
              appointment_id: appointmentId,
            }),
            redirect: "error",
            signal: AbortSignal.timeout(12_000),
          });
          if (!smsResponse.ok) {
            console.error("public-booking admin SMS request failed", smsResponse.status);
          }
        }
      } catch (smsError) {
        console.error("public-booking admin SMS dispatch failed", smsError);
      }

      const payload = await loadAppointmentPayload(client, appointmentId);
      return json({
        appointment: payload,
        receipt: receiptId ? { id: receiptId, status: "pending" } : null,
        requires_receipt_review: Boolean(receiptId),
        payment: { deposit_toman: depositToman, receipt_status: receiptId ? 'pending' : null },
      });
    }

    if (action === "lookup") {
      const security = (business.settings.security ?? {}) as Json;
      if (asBool(security.turnstile_enabled, true)) {
        const turnstileToken = req.headers.get("x-turnstile-token") ?? "";
        if (!await verifyTurnstile(turnstileToken, ip)) return error("human_verification_failed", 403);
      }
      const reference = (url.searchParams.get("reference") ?? "").trim().toUpperCase();
      // New numeric references and legacy DT-/alphanumeric references remain searchable.
      if (!/^(?:\d{6}|DT-[A-F0-9]{16}|[0-9A-Z]{9,12})$/.test(reference)) return error("invalid_tracking_code");
      const result = await client
        .from("appointments")
        .select("id, reference, starts_at, ends_at, status, price_toman, appointment_services(title_snapshot, duration_minutes)")
        .eq("business_id", business.businessId)
        .eq("reference", reference)
        .maybeSingle();
      if (result.error) {
        console.error("public-booking lookup failed", result.error);
        return error("lookup_failed", 500);
      }
      if (!result.data) return error("booking_not_found", 404);
      const row = result.data;
      const services = (row.appointment_services ?? []) as Json[];
      const latestReceipt = await client.from("appointment_receipts")
        .select("status,rejection_reason,submitted_at")
        .eq("business_id", business.businessId)
        .eq("appointment_id", row.id)
        .order("submitted_at", { ascending: false })
        .limit(1)
        .maybeSingle();
      return json({
        appointments: [{
          reference: String(row.reference),
          starts_at: String(row.starts_at),
          ends_at: String(row.ends_at),
          status: String(row.status),
          price_toman: Number(row.price_toman ?? 0),
          service_title: services.map((item) => String(item.title_snapshot ?? "")).filter(Boolean).join("، "),
          duration_minutes: services.reduce((sum, item) => sum + asInt(item.duration_minutes, 0), 0),
          receipt_status: latestReceipt.data?.status ?? null,
          receipt_rejection_reason: latestReceipt.data?.rejection_reason ?? null,
        }],
      });
    }

    if ((action === "receipt-upload" || action === "receipt-delete") && req.method === "POST") {
      const body = (await req.json().catch(() => ({}))) as Json;
      const reference = String(body.reference ?? "").trim().toUpperCase();
      const phone = normalizePhone(body.phone);
      if (!/^(?:\d{6}|DT-[A-F0-9]{16}|[0-9A-Z]{9,12})$/.test(reference) || phone.length < 10 || phone.length > 16) {
        return error("invalid_receipt_owner", 400);
      }
      const appointmentResult = await client.from("appointments")
        .select("id,customer_id,status")
        .eq("business_id", business.businessId)
        .eq("reference", reference)
        .maybeSingle();
      if (appointmentResult.error || !appointmentResult.data) return error("booking_not_found", 404);
      const appointment = appointmentResult.data;
      const customerResult = await client.from("customers").select("phone")
        .eq("business_id", business.businessId).eq("id", appointment.customer_id).maybeSingle();
      if (!customerResult.data || normalizePhone(customerResult.data.phone) !== phone) return error("receipt_owner_verification_failed", 403);
      const serviceLinks = await client.from("appointment_services").select("service_id")
        .eq("business_id", business.businessId).eq("appointment_id", appointment.id).limit(5);
      const serviceId = String(serviceLinks.data?.[0]?.service_id ?? "");
      const service = serviceId ? await serviceRow(client, business, serviceId) : null;
      if (!service || !asBool(service.receipt_upload_enabled, false)) return error("receipt_upload_disabled", 403);
      const existing = await client.from("appointment_receipts").select("id,storage_path,status")
        .eq("business_id", business.businessId).eq("appointment_id", appointment.id)
        .order("submitted_at", { ascending: false }).limit(1).maybeSingle();
      if (existing.data?.status === "approved") return error("receipt_already_approved", 409);
      if (action === "receipt-delete") {
        if (!existing.data || !["pending", "rejected"].includes(String(existing.data.status))) return error("receipt_not_editable", 409);
        const removed = await client.storage.from("appointment-receipts").remove([String(existing.data.storage_path)]);
        if (removed.error) return error("receipt_delete_failed", 500);
        const recordDelete = await client.from("appointment_receipts").delete()
          .eq("business_id", business.businessId).eq("id", existing.data.id);
        if (recordDelete.error) return error("receipt_delete_failed", 500);
        return json({ success: true, receipt_status: null });
      }
      if (appointment.status === "completed" || appointment.status === "cancelled") {
        return error("receipt_not_editable", 409);
      }
      let receiptImage: ReceiptImage;
      try {
        const parsed = parseReceiptImage(body);
        if (!parsed) return error("receipt_image_required", 400);
        receiptImage = parsed;
      } catch (receiptError) {
        const code = receiptError instanceof Error ? receiptError.message : "INVALID_RECEIPT_IMAGE";
        return error(code, code === "RECEIPT_TOO_LARGE" ? 413 : 400);
      }
      const path = `${business.businessId}/${appointment.id}/${crypto.randomUUID()}.${receiptImage.extension}`;
      const upload = await client.storage.from("appointment-receipts").upload(
        path, receiptImage.bytes.buffer as ArrayBuffer,
        { contentType: receiptImage.mimeType, cacheControl: "3600", upsert: false },
      );
      if (upload.error) return error("receipt_upload_failed", 500);
      const inserted = await client.from("appointment_receipts").insert({
        business_id: business.businessId, appointment_id: appointment.id, storage_path: path,
        mime_type: receiptImage.mimeType, file_size_bytes: receiptImage.bytes.length, status: "pending",
      }).select("id").single();
      if (inserted.error) {
        await client.storage.from("appointment-receipts").remove([path]);
        return error("receipt_save_failed", 500);
      }
      if (existing.data) {
        await client.storage.from("appointment-receipts").remove([String(existing.data.storage_path)]);
        await client.from("appointment_receipts").delete().eq("business_id", business.businessId).eq("id", existing.data.id);
      }
      return json({ success: true, receipt_status: "pending" });
    }

    if (action === "cancel" || action === "reschedule") {
      return error("customer_changes_disabled", 403);
    }

    return error("invalid_request", 404);
  } catch (err) {
    console.error("public-booking unexpected failure", err);
    return error("booking_failed", 500);
  }
});

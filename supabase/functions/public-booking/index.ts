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

import { createClient } from "npm:@supabase/supabase-js@2.57.4";

// This endpoint is called server-to-server by Cloudflare Pages Functions.
// No browser Origin is authorized to call Supabase directly.
const corsHeaders = {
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

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

// deno-lint-ignore no-explicit-any
async function consumeRateLimit(client: any, ip: string, slug: string, action: string): Promise<boolean> {
  const limits: Record<string, number> = { catalog: 60, calendar: 30, slots: 90, book: 5, lookup: 8 };
  const keyHash = await sha256Hex(`${slug}:${action}:${ip || "unknown"}`);
  const result = await client.rpc("consume_public_booking_rate_limit", {
    p_key_hash: keyHash,
    p_limit: limits[action] ?? 30,
    p_window_seconds: 60,
  });
  if (result.error) {
    console.error("public-booking rate limit check failed", result.error);
    return false; // Fail closed when abuse protection is unavailable.
  }
  return result.data === true;
}

async function verifyTurnstile(token: string, remoteIp: string): Promise<boolean> {
  const secret = Deno.env.get("TURNSTILE_SECRET_KEY") ?? "";
  if (!secret || !token || token.length > 2048) return false;
  try {
    const body = new URLSearchParams({ secret, response: token });
    if (remoteIp && remoteIp !== "unknown") body.set("remoteip", remoteIp);
    const response = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body,
    });
    if (!response.ok) return false;
    const result = await response.json();
    return result.success === true;
  } catch (verificationError) {
    console.error("Turnstile verification unavailable", verificationError);
    return false;
  }
}

function safeHttpsUrl(value: unknown): string | null {
  const raw = String(value ?? "").trim();
  if (!raw) return null;
  try {
    const url = new URL(raw);
    return url.protocol === "https:" ? url.toString() : null;
  } catch {
    return null;
  }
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

function createTrackingCode(): string {
  const bytes = new Uint8Array(8);
  crypto.getRandomValues(bytes);
  return `DT-${Array.from(bytes, (value) => value.toString(16).padStart(2, "0")).join("").toUpperCase()}`;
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
    bookingForm: (settingsRow.booking_form ?? {}) as Json,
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
  if (specific.error) throw new Error("HOLIDAY_LOOKUP_FAILED");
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
      "id, title, description, category, duration_minutes, price_toman, discount_price_toman, discount_starts_on, discount_ends_on, deposit_toman, prep_minutes, buffer_minutes, image_url, advance_days, requires_confirmation, max_per_day, direct_cost_toman",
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
  if (hoursResult.error) {
    console.error("public-booking working-hours query failed", hoursResult.error);
    return { error: "availability_unavailable" as const };
  }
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
  if (appointmentsResult.error) {
    console.error("public-booking appointments query failed", appointmentsResult.error);
    return { error: "availability_unavailable" as const };
  }
  const appointmentRows = (appointmentsResult.data ?? []) as Json[];
  const maxPerDay = Math.max(0, asInt(service.max_per_day, 0));
  const appointmentsForDate = appointmentRows.filter((row) =>
    dateOnlyInTimezone(new Date(String(row.starts_at)), business.timezone) === dateIso
  );
  const busy = appointmentRows.map((row) => ({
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
      } else if (maxPerDay > 0 && appointmentsForDate.length >= maxPerDay) {
        available = false;
        reason = "ظرفیت روز تکمیل";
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

  const date = dateIso;
  const discountStart = service.discount_starts_on ? String(service.discount_starts_on) : null;
  const discountEnd = service.discount_ends_on ? String(service.discount_ends_on) : null;
  const hasDiscount = service.discount_price_toman !== null &&
    service.discount_price_toman !== undefined &&
    (!discountStart || date >= discountStart) &&
    (!discountEnd || date <= discountEnd);
  return {
    duration_minutes: duration,
    price_toman: Number(hasDiscount ? service.discount_price_toman : service.price_toman ?? 0),
    deposit_toman: Math.max(0, Number(service.deposit_toman ?? 0)),
    slot_interval_minutes: interval,
    slots,
    holiday_title: null,
  };
}


// Build a compact availability calendar in one bounded set of Supabase queries.
// This lets the public form mark weekly/specific holidays and fully booked days
// without issuing one network request per date.
async function buildCalendar(
  client: any,
  business: BusinessContext,
  serviceId: string,
  startDate: string,
  requestedDays: number,
) {
  const service = await serviceRow(client, business, serviceId);
  if (!service) return { error: "service_not_found" as const };

  const todayIso = dateOnlyInTimezone(new Date(), business.timezone);
  if (!/^\\d{4}-\\d{2}-\\d{2}$/.test(startDate) || startDate < todayIso) {
    return { error: "date_out_of_booking_range" as const };
  }
  const maxAdvance = Math.max(
    Math.min(
      asInt(service.advance_days, business.rules.max_advance_days),
      business.rules.max_advance_days,
    ),
    0,
  );
  const maxDate = new Date(`${todayIso}T00:00:00Z`);
  maxDate.setUTCDate(maxDate.getUTCDate() + maxAdvance);
  const maxDateIso = maxDate.toISOString().slice(0, 10);
  const dayCount = Math.max(1, Math.min(requestedDays, 60, maxAdvance + 1));
  const dates: string[] = [];
  for (let i = 0; i < dayCount; i++) {
    const date = new Date(`${startDate}T00:00:00Z`);
    date.setUTCDate(date.getUTCDate() + i);
    const iso = date.toISOString().slice(0, 10);
    if (iso > maxDateIso) break;
    dates.push(iso);
  }
  if (!dates.length) return { error: "date_out_of_booking_range" as const };

  const first = new Date(`${dates[0]}T00:00:00Z`);
  first.setUTCDate(first.getUTCDate() - 2);
  const last = new Date(`${dates[dates.length - 1]}T00:00:00Z`);
  last.setUTCDate(last.getUTCDate() + 2);

  const [holidaysResult, hoursResult, appointmentsResult] = await Promise.all([
    client.from("business_holidays")
      .select("holiday_date,title")
      .eq("business_id", business.businessId)
      .gte("holiday_date", dates[0])
      .lte("holiday_date", dates[dates.length - 1]),
    client.from("employee_working_hours")
      .select("weekday,starts_at,ends_at,break_starts_at,break_ends_at,valid_from,valid_until")
      .eq("business_id", business.businessId)
      .eq("employee_id", business.ownerId)
      .eq("is_active", true),
    client.from("appointments")
      .select("starts_at,ends_at,status")
      .eq("business_id", business.businessId)
      .in("status", ["pending", "confirmed"])
      .gte("starts_at", first.toISOString())
      .lt("starts_at", last.toISOString()),
  ]);
  if (holidaysResult.error || hoursResult.error || appointmentsResult.error) {
    console.error("public-booking calendar query failed", holidaysResult.error, hoursResult.error, appointmentsResult.error);
    return { error: "calendar_unavailable" as const };
  }

  const specificHolidays = new Map<string, string>();
  for (const row of (holidaysResult.data ?? []) as Json[]) {
    specificHolidays.set(String(row.holiday_date), String(row.title ?? "تعطیل"));
  }
  const weeklyHolidays = Array.isArray(business.settings.holidays)
    ? business.settings.holidays.map((value: unknown) => String(value))
    : [];
  const hours = (hoursResult.data ?? []) as Json[];
  const appointments = (appointmentsResult.data ?? []) as Json[];
  const duration = asInt(service.duration_minutes, 30) +
    asInt(service.buffer_minutes, 0) +
    asInt(service.prep_minutes, 0);
  const interval = Math.max(5, asInt(business.rules.slot_interval_minutes, 15));
  const maxPerDay = Math.max(0, asInt(service.max_per_day, 0));

  const result = dates.map((dateIso) => {
    const weekday = appWeekday(dateIso);
    const holidayTitle = specificHolidays.get(dateIso);
    if (holidayTitle || weeklyHolidays.includes(String(weekday))) {
      return { date: dateIso, is_available: false, reason: holidayTitle || "تعطیلی هفتگی", is_closed: true };
    }

    const shifts = hours.filter((shift) => {
      if (asInt(shift.weekday, -1) !== pgWeekday(dateIso)) return false;
      const validFrom = shift.valid_from ? String(shift.valid_from) : null;
      const validUntil = shift.valid_until ? String(shift.valid_until) : null;
      return (!validFrom || validFrom <= dateIso) && (!validUntil || validUntil >= dateIso);
    });
    if (!shifts.length) {
      return { date: dateIso, is_available: false, reason: "خارج از ساعات کاری", is_closed: true };
    }

    const dayAppointments = appointments.filter((row) =>
      dateOnlyInTimezone(new Date(String(row.starts_at)), business.timezone) === dateIso
    );
    if (maxPerDay > 0 && dayAppointments.length >= maxPerDay) {
      return { date: dateIso, is_available: false, reason: "ظرفیت روز تکمیل", is_closed: false };
    }
    const busy = dayAppointments.map((row) => ({
      start: new Date(String(row.starts_at)).getTime(),
      end: new Date(String(row.ends_at)).getTime(),
    }));

    let hasFutureSlot = false;
    const now = Date.now();
    for (const shift of shifts) {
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
        if (startMs <= now) continue;
        if (breakStart !== null && breakEnd !== null && breakStart < slotEnd && breakEnd > minute) continue;
        if (busy.some((item) => item.start < endMs && startMs < item.end)) continue;
        hasFutureSlot = true;
        break;
      }
      if (hasFutureSlot) break;
    }
    return {
      date: dateIso,
      is_available: hasFutureSlot,
      reason: hasFutureSlot ? null : "ظرفیت این روز تکمیل است",
      is_closed: false,
    };
  });

  return { max_advance_days: maxAdvance, dates: result };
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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const contentLength = Number(req.headers.get("content-length") ?? 0);
  if (req.method === "POST" && contentLength > 8_000_000) return error("request_too_large", 413);

  const ip = req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ??
    req.headers.get("cf-connecting-ip")?.trim() ?? "unknown";
  const url = new URL(req.url);
  const action = url.searchParams.get("action") ?? "";
  const slug = (url.searchParams.get("slug") ?? "").trim();
  if (!slug) return error("public_booking_not_found", 404);
  if (!["catalog", "calendar", "slots", "book", "lookup"].includes(action)) return error("invalid_request", 404);

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!supabaseUrl || !serviceRoleKey) {
    console.error("public-booking server credentials are missing");
    return error("server_configuration_error", 500);
  }
  // Use the legacy service_role JWT here because the database RPCs deliberately
  // verify the JWT role claim. Do not replace this with a publishable/secret key.
  const client = createClient(supabaseUrl, serviceRoleKey, {
    auth: {
      autoRefreshToken: false,
      persistSession: false,
      detectSessionInUrl: false,
    },
  });

  try {
    if (!await consumeRateLimit(client, ip, slug, action)) return error("rate_limit_exceeded", 429);

    let requestBody: Json = {};
    if (action === "book" && req.method === "POST") {
      requestBody = (await req.json().catch(() => ({}))) as Json;
      const token = String(requestBody.turnstile_token ?? "");
      if (!await verifyTurnstile(token, ip)) return error("human_verification_failed", 403);
    }
    if (action === "lookup") {
      const token = req.headers.get("x-turnstile-token") ?? "";
      if (!await verifyTurnstile(token, ip)) return error("human_verification_failed", 403);
    }

    const business = await resolveBusiness(client, slug);
    if (!business) return error("public_booking_not_found", 404);

    if (action === "catalog") {
      if (!business.rules.allow_online_booking) return error("online_booking_disabled", 403);
      const servicesResult = await client
        .from("services")
        .select(
          "id, title, description, category, duration_minutes, price_toman, discount_price_toman, discount_starts_on, discount_ends_on, deposit_toman, prep_minutes, buffer_minutes, image_url, advance_days, requires_confirmation, max_per_day, sort_order",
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
      const location = (business.settings.location ?? {}) as Json;
      const payment = (business.settings.payment ?? profile.payment ?? {}) as Json;
      const galleryRaw = Array.isArray(business.settings.gallery)
        ? business.settings.gallery
        : Array.isArray(profile.gallery) ? profile.gallery : [];
      const gallery = galleryRaw
        .map((item) => {
          const candidate = typeof item === "string"
            ? item
            : item && typeof item === "object" ? (item as Json).url : "";
          return safeHttpsUrl(candidate);
        })
        .filter((item): item is string => Boolean(item))
        .slice(0, 12);
      const publicPayment = {
        enabled: payment.enabled === true,
        bank_name: String(payment.bank_name ?? ""),
        account_holder: String(payment.account_holder ?? payment.card_holder ?? ""),
        card_holder: String(payment.card_holder ?? payment.account_holder ?? ""),
        card_number: String(payment.card_number ?? ""),
        sheba: String(payment.sheba ?? ""),
        instructions: String(payment.instructions ?? ""),
      };
      return json({
        business: {
          name: business.businessName,
          timezone: business.timezone,
          phone: String(profile.mobile ?? profile.phone ?? ""),
          address: String(location.address ?? ""),
          city: String(location.city ?? ""),
          instagram_url: safeHttpsUrl(profile.instagram),
          logo_url: safeHttpsUrl(profile.logo_url),
          location: {
            address: String(location.address ?? ""),
            city: String(location.city ?? ""),
            province: String(location.province ?? ""),
            latitude: Number(location.latitude ?? 0),
            longitude: Number(location.longitude ?? 0),
            image_url: safeHttpsUrl(location.image_url),
          },
          gallery,
          payment: publicPayment,
          form: {
            theme_id: String(business.bookingForm.theme_id ?? "pastel_pink"),
          },
        },
        services: (servicesResult.data ?? []).map((service) => ({
          ...service,
          price_toman: Number(service.price_toman ?? 0),
          deposit_toman: Math.max(0, Number(service.deposit_toman ?? 0)),
        })),
        slot_interval_minutes: business.rules.slot_interval_minutes,
        max_advance_days: business.rules.max_advance_days,
      });
    }

    if (action === "calendar") {
      if (!business.rules.allow_online_booking) return error("online_booking_disabled", 403);
      const serviceId = url.searchParams.get("service_id") ?? "";
      const startDate = url.searchParams.get("start_date") ?? "";
      const days = Math.min(60, Math.max(1, asInt(url.searchParams.get("days"), 30)));
      if (!serviceId || !/^\\d{4}-\\d{2}-\\d{2}$/.test(startDate)) return error("invalid_request");
      const result = await buildCalendar(client, business, serviceId, startDate, days);
      if ("error" in result && result.error) return error(result.error, 503);
      return json(result);
    }

    if (action === "slots") {
      if (!business.rules.allow_online_booking) return error("online_booking_disabled", 403);
      const serviceId = url.searchParams.get("service_id") ?? "";
      const date = url.searchParams.get("date") ?? "";
      if (!serviceId || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return error("invalid_request");
      const result = await buildSlots(client, business, serviceId, date);
      if ("error" in result && result.error) return error(result.error, result.error === "availability_unavailable" ? 503 : 400);
      return json(result);
    }

    if (action === "book" && req.method === "POST") {
      if (!business.rules.allow_online_booking) return error("online_booking_disabled", 403);
      const body = requestBody;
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
      if ("error" in availability && availability.error) return error(availability.error);
      const match = (availability.slots as Slot[]).find(
        (slot) => Math.abs(new Date(slot.starts_at).getTime() - startsAt.getTime()) < 60_000,
      );
      if (!match) return error("date_out_of_booking_range");
      if (!match.is_available) return error("slot_unavailable", 409);

      const service = await serviceRow(client, business, serviceId);
      if (!service) return error("service_not_found");
      const depositToman = Math.max(0, Number(availability.deposit_toman ?? 0));
      if (depositToman > Number(availability.price_toman ?? 0)) {
        return error("deposit_exceeds_service_price", 422);
      }
      const payment = (business.settings.payment ?? (business.settings.profile as Json | undefined)?.payment ?? {}) as Json;
      const cardDigits = String(payment.card_number ?? "").replace(/\D/g, "");
      const normalizedSheba = String(payment.sheba ?? "").replace(/\s/g, "").toUpperCase();
      const paymentConfigured = cardDigits.length === 16 || /^IR\d{24}$/.test(normalizedSheba);
      if (depositToman > 0 && (payment.enabled !== true || !paymentConfigured || !receiptImage)) {
        return error("deposit_receipt_required", 422);
      }

      const customer = await upsertCustomer(client, business, name, phone);
      if (!customer?.id) return error("invalid_phone");

      const appointmentId = crypto.randomUUID();
      const reference = createTrackingCode();
      const idempotencyKey = `public-${reference}`;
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

      const bookingStatus = receiptImage || business.rules.require_confirmation ||
        asBool(service.requires_confirmation, false) ? "pending" : "confirmed";
      const rpcResult = await client.rpc("create_public_booking", {
        p_business_id: business.businessId,
        p_customer_id: customer.id,
        p_employee_id: business.ownerId,
        p_appointment_id: appointmentId,
        p_reference: reference,
        p_starts_at: match.starts_at,
        p_ends_at: new Date(new Date(match.starts_at).getTime() + availability.duration_minutes * 60_000).toISOString(),
        p_status: bookingStatus,
        p_note: note,
        p_price_toman: availability.price_toman,
        p_created_by: business.ownerUserId,
        p_service_id: serviceId,
        p_service_title: String(service.title ?? ""),
        p_service_category: String(service.category ?? ""),
        p_service_description: String(service.description ?? ""),
        p_service_duration: availability.duration_minutes,
        p_service_price_toman: Number(service.price_toman ?? availability.price_toman),
        p_receipt_path: receiptPath,
        p_receipt_mime_type: receiptImage?.mimeType ?? null,
        p_receipt_size: receiptImage?.bytes.length ?? null,
      });
      if (rpcResult.error) {
        if (receiptPath) await client.storage.from("appointment-receipts").remove([receiptPath]);
        const code = String(rpcResult.error.code ?? "");
        if (code === "23P01" || String(rpcResult.error.message ?? "").includes("APPOINTMENT_TIME_CONFLICT")) {
          return error("slot_conflict", 409);
        }
        console.error("public-booking atomic transaction failed", rpcResult.error);
        return error("booking_failed", 500);
      }

      return json({
        appointment: {
          reference,
          starts_at: match.starts_at,
          ends_at: new Date(new Date(match.starts_at).getTime() + availability.duration_minutes * 60_000).toISOString(),
          status: bookingStatus,
          price_toman: availability.price_toman,
          service_title: String(service.title ?? ""),
          duration_minutes: availability.duration_minutes,
        },
        receipt: receiptImage ? { status: "pending" } : null,
        requires_receipt_review: Boolean(receiptImage),
        deposit_toman: depositToman,
      });
    }

    if (action === "lookup") {
      const reference = (url.searchParams.get("reference") ?? "").trim().toUpperCase();
      if (!/^DT-(?:[A-F0-9]{16}|[0-9A-Z]{9,12})$/.test(reference)) return error("invalid_tracking_code");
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
      return json({
        appointments: [{
          reference: String(row.reference),
          starts_at: String(row.starts_at),
          ends_at: String(row.ends_at),
          status: String(row.status),
          price_toman: Number(row.price_toman ?? 0),
          service_title: services.map((item) => String(item.title_snapshot ?? "")).filter(Boolean).join("، "),
          duration_minutes: services.reduce((sum, item) => sum + asInt(item.duration_minutes, 0), 0),
        }],
      });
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

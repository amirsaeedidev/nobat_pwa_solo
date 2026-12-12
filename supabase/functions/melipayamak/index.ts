// DateTime — Melipayamak pattern (body) management edge function.
//
// Manages the salon's service patterns on Melipayamak through the official
// REST API documented at melipayamak.com/api:
//   POST https://rest.payamak-panel.com/api/ShareService/GetBodies
//   POST https://rest.payamak-panel.com/api/ShareService/AddBody
//   POST https://rest.payamak-panel.com/api/ShareService/EditBody
//   POST https://rest.payamak-panel.com/api/ShareService/DeleteBody
//
// The panel credentials (username + API key) are read from the tenant's
// business settings; the caller must be an authenticated member.
//
// Deploy: supabase functions deploy melipayamak
//
// Request (POST JSON): { "business_id": "...", "action": "bodies" | "addBody"
//   | "editBody" | "deleteBody" | "test", "keyword"?, "status"?,
//   "bodyId"?, "title"?, "body"? }

import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const DEFAULT_ENDPOINT = "https://rest.payamak-panel.com";

function providerFetch(url: string, init: RequestInit = {}): Promise<Response> {
  const target = new URL(url);
  if (target.protocol !== "https:" || target.hostname !== "rest.payamak-panel.com" ||
      (target.port && target.port !== "443")) {
    throw new Error("sms_provider_endpoint_not_allowed");
  }
  return fetch(url, {
    ...init,
    redirect: "error",
    signal: AbortSignal.timeout(10_000),
  });
}

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

interface Provider {
  providerName: string;
  username: string;
  apiKey: string;
  endpoint: string;
  isEnabled: boolean;
}

/** Melipayamak ShareService Value codes → Persian messages. */
function bodyValueMessage(value: string): string {
  switch (value.trim()) {
    case "0":
      return "نام کاربری یا API Key صحیح نیست.";
    case "-1":
      return "حساب شما مجوز درج الگوی خدماتی ندارد؛ با پشتیبانی ملی‌پیامک تماس بگیرید.";
    case "-2":
      return "عنوان الگو خالی یا فقط فاصله است.";
    case "-3":
      return "متن الگو خالی است.";
    case "-6":
      return "ایجاد لیست سیاه خودکار ناموفق بود.";
    case "-8":
      return "عنوان الگو بیشتر از ۵۰ کاراکتر است.";
    case "-9":
      return "اندیس متغیر با ارقام فارسی یا عربی نوشته شده است؛ فقط {0} تا {19} لاتین مجاز است.";
    case "-10":
      return "برای متغیر از پرانتز استفاده شده است؛ فرمت صحیح {0} است.";
    case "-11":
      return "ساختار متغیر نامعتبر است (مانند {x} یا {0:N2}).";
    case "-12":
      return "اندیس متغیر بیشتر از ۱۹ است.";
    case "-13":
      return "آکولاد بسته بدون آکولاد باز وجود دارد.";
    case "-14":
      return "هیچ متغیر واقعی در متن الگو وجود ندارد؛ حداقل یک {0} لازم است.";
    case "-15":
      return "قالب نهایی متن معتبر نیست.";
    case "-100":
      return "خطای داخلی سامانه ملی‌پیامک.";
    case "-108":
      return "کنترل امنیتی تعداد درخواست یا مسدودسازی فعال شد.";
    case "-109":
      return "IP مجاز برای وب‌سرویس تنظیم نشده است.";
    case "-110":
      return "استفاده از API Key الزامی است (رمز عبور قابل قبول نیست).";
    case "-111":
      return "IP درخواست در پنل ملی‌پیامک مجاز نیست.";
    case "-112":
      return "دسترسی وب‌سرویس در پنل شما غیرفعال است.";
    default:
      return `پاسخ نامعتبر از ملی‌پیامک: ${value}`;
  }
}

/** نقشه وضعیت تحویل GetDeliveries2 مطابق مستندات ملی‌پیامک. */
function deliveryStatus(recId: string, code: string): Record<string, unknown> {
  switch (code) {
    case "1":
      return { rec_id: recId, code, status: "delivered", message: "رسیده به گوشی" };
    case "0":
      return { rec_id: recId, code, status: "sent", message: "ارسال شده به مخابرات" };
    case "8":
      return { rec_id: recId, code, status: "sent", message: "رسیده به مخابرات" };
    case "200":
      return { rec_id: recId, code, status: "sent", message: "ارسال شده" };
    case "400":
      return { rec_id: recId, code, status: "sent", message: "در لیست ارسال" };
    case "100":
      return { rec_id: recId, code, status: "sent", message: "وضعیت نامشخص" };
    case "2":
      return { rec_id: recId, code, status: "failed", message: "نرسیده به گوشی" };
    case "3":
      return { rec_id: recId, code, status: "failed", message: "خطای مخابراتی" };
    case "5":
      return { rec_id: recId, code, status: "failed", message: "خطای نامشخص" };
    case "16":
      return { rec_id: recId, code, status: "failed", message: "نرسیده به مخابرات" };
    case "35":
      return { rec_id: recId, code, status: "failed", message: "شماره در لیست سیاه مخابرات است" };
    case "300":
      return { rec_id: recId, code, status: "failed", message: "پیامک فیلتر شده است" };
    case "500":
      return { rec_id: recId, code, status: "failed", message: "عدم پذیرش" };
    case "-1":
      return { rec_id: recId, code, status: "failed", message: "ارسال نشده است" };
    case "-3":
      return { rec_id: recId, code, status: "unknown", message: "نام کاربری یا رمز عبور نادرست است" };
    case "-2":
      return { rec_id: recId, code, status: "unknown", message: "تعداد کدهای ارسالی بیش از حد مجاز است" };
    case "-10":
      return { rec_id: recId, code, status: "unknown", message: "خطا در دریافت گزارش تحویل" };
    case "-108":
      return { rec_id: recId, code, status: "unknown", message: "کنترل امنیتی نرخ درخواست" };
    case "-109":
      return { rec_id: recId, code, status: "unknown", message: "IP مجاز تنظیم نشده است" };
    case "-110":
      return { rec_id: recId, code, status: "unknown", message: "استفاده از API Key الزامی است" };
    default:
      return { rec_id: recId, code, status: "unknown", message: `کد وضعیت ناشناخته: ${code}` };
  }
}

function baseMessage(status: number): string | null {
  switch (status) {
    case 0:
      return "نام کاربری یا API Key صحیح نیست.";
    case 35:
      return "داده یا محدودیت امنیتی نامعتبر است (فیلتر/وضعیت/نوع کلیدواژه را بررسی کنید).";
    case 36:
      return "حساب مجوز لازم را ندارد.";
    case 9:
      return "خطای داخلی سامانه ملی‌پیامک.";
    case 25:
      return "عملیات لیست سیاه ناموفق بود.";
    default:
      return null;
  }
}

async function fetchCredit(provider: Provider): Promise<{ credit: number | null; raw: string }> {
  const form = new URLSearchParams({
    UserName: provider.username,
    PassWord: provider.apiKey,
  });
  const response = await providerFetch(`${provider.endpoint}/api/SendSMS/GetCredit`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form.toString(),
  });
  const raw = (await response.text()).trim();
  if (!response.ok) return { credit: null, raw };
  let parsed: Record<string, unknown> | null = null;
  try {
    parsed = JSON.parse(raw) as Record<string, unknown>;
  } catch {
    // Older panel gateways may return a plain numeric value.
  }
  if (parsed) {
    const retStatus = Number(parsed.RetStatus ?? 0);
    const value = Number(parsed.Value ?? NaN);
    return {
      credit: retStatus === 1 && Number.isFinite(value) && value >= 0 ? Math.floor(value) : null,
      raw: String(parsed.StrRetStatus ?? parsed.Value ?? raw),
    };
  }
  const numeric = Number(raw.replace(/^"|"$/g, ""));
  return { credit: Number.isFinite(numeric) && numeric >= 0 ? Math.floor(numeric) : null, raw };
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

  let payload: Record<string, unknown>;
  try {
    payload = await req.json();
  } catch (_) {
    return json({ error: "invalid_json" }, 400);
  }

  const businessId = String(payload.business_id ?? "").trim();
  const action = String(payload.action ?? "bodies");
  if (!businessId) return json({ error: "invalid_request" }, 400);

  const permission = await client.rpc("can_manage_sms_settings", {
    p_business_id: businessId,
  });
  if (permission.error || permission.data !== true) return json({ error: "forbidden" }, 403);
  const secretRow = await secretsClient.from("sms_provider_secrets")
    .select("provider_name,username,api_key,is_enabled")
    .eq("business_id", businessId).maybeSingle();
  if (secretRow.error || !secretRow.data) return json({ error: "credentials_missing" }, 409);
  const rawSms = secretRow.data as Record<string, unknown>;
  const provider: Provider = {
    providerName: String(rawSms.provider_name ?? ""),
    username: String(rawSms.username ?? ""),
    apiKey: String(rawSms.api_key ?? ""),
    endpoint: DEFAULT_ENDPOINT,
    isEnabled: rawSms.is_enabled === true,
  };

  const isMelipayamak = provider.providerName.includes("ملی") ||
    provider.endpoint.includes("payamak-panel") ||
    provider.providerName.toLowerCase().includes("melipayamak");
  if (!isMelipayamak) {
    return json({ error: "provider_not_melipayamak" }, 409);
  }
  if (provider.username.trim().length === 0 || provider.apiKey.trim().length === 0) {
    return json({ error: "credentials_missing" }, 409);
  }

  async function shareService(path: string, body: Record<string, unknown>) {
    const response = await providerFetch(`${provider.endpoint}/api/ShareService/${path}`, {
      method: "POST",
      headers: { "Content-Type": "application/json; charset=utf-8", Accept: "application/json" },
      body: JSON.stringify({
        username: provider.username,
        password: provider.apiKey,
        ...body,
      }),
    });
    const text = await response.text();
    let data: Record<string, unknown> = {};
    try {
      data = JSON.parse(text);
    } catch (_) {
      return { error: "invalid_response", detail: text.slice(0, 300) };
    }
    return { data };
  }

  try {
    if (action === "test" || action === "bodies") {
      const keyword = payload.keyword == null ? "" : String(payload.keyword);
      const status = typeof payload.status === "number" ? payload.status : -1;
      const result = await shareService("GetBodies", { keyword, status });
      if ("error" in result) return json(result, 502);
      const data = result.data as Record<string, unknown>;
      const base = (data.MyBase ?? data) as Record<string, unknown>;
      const retStatus = Number(base.RetStatus ?? 0);
      const message = baseMessage(retStatus);
      if (retStatus !== 1) {
        return json({
          error: "melipayamak_error",
          ret_status: retStatus,
          message: message ?? "دریافت فهرست الگوها ناموفق بود.",
        }, 502);
      }
      const rows = Array.isArray(data.Data) ? data.Data : [];
      const bodies = rows.map((row) => {
        const item = row as Record<string, unknown>;
        return {
          body_id: Number(item.BodyID ?? 0),
          title: String(item.Title ?? ""),
          body: String(item.Body ?? ""),
          status: Number(item.BodyStatus ?? 0),
          description: String(item.Description ?? ""),
          insert_date: item.InsertDate ? String(item.InsertDate) : null,
        };
      });
      if (action === "test") {
        let credit: number | null = null;
        try {
          const balance = await fetchCredit(provider);
          credit = balance.credit;
          if (credit !== null) {
            await secretsClient.from("sms_provider_secrets")
              .update({ credit, status: "connected", last_checked_at: new Date().toISOString() })
              .eq("business_id", businessId);
          }
        } catch (creditError) {
          console.warn("MeliPayamak credit lookup failed", String(creditError));
        }
        return json({ connected: true, bodies_count: bodies.length, credit });
      }
      return json({ bodies });
    }

    if (action === "deliveries") {
      const recIds = Array.isArray(payload.rec_ids)
        ? payload.rec_ids.map((value) => String(value)).filter((value) => value.length > 0).slice(0, 20)
        : [];
      if (recIds.length === 0) return json({ statuses: [] });
      const statuses: Record<string, unknown>[] = [];
      for (const recId of recIds) {
        const form = new URLSearchParams({
          UserName: provider.username,
          PassWord: provider.apiKey,
          recID: recId,
        });
        try {
          const response = await providerFetch(`${provider.endpoint}/api/SendSMS/GetDeliveries2`, {
            method: "POST",
            headers: { "Content-Type": "application/x-www-form-urlencoded" },
            body: form.toString(),
          });
          const raw = (await response.text()).trim();
          let parsed: Record<string, unknown> | null = null;
          try {
            parsed = JSON.parse(raw) as Record<string, unknown>;
          } catch {
            // Some gateways return the delivery code as a plain string.
          }
          const envelopeStatus = Number(parsed?.RetStatus ?? (response.ok ? 1 : 0));
          const value = String(parsed?.Value ?? raw.replace(/^"|"$/g, ""));
          if (!response.ok || envelopeStatus !== 1) {
            statuses.push({
              rec_id: recId,
              code: String(parsed?.RetStatus ?? response.status),
              status: "unknown",
              message: String(parsed?.StrRetStatus ?? "دریافت وضعیت تحویل ناموفق بود."),
            });
          } else {
            statuses.push(deliveryStatus(recId, value));
          }
        } catch (error) {
          statuses.push({ rec_id: recId, code: "network", status: "unknown", message: String(error) });
        }
      }
      return json({ statuses });
    }

    if (action === "addBody") {
      const title = String(payload.title ?? "").trim();
      const body = String(payload.body ?? "").trim();
      if (title.length === 0 || title.length > 50 || body.length === 0) {
        return json({ error: "invalid_request", message: "عنوان (حداکثر ۵۰ کاراکتر) و متن الگو الزامی است." }, 400);
      }
      const result = await shareService("AddBody", { title, body });
      if ("error" in result) return json(result, 502);
      const data = result.data as Record<string, unknown>;
      const base = (data.MyBase ?? data) as Record<string, unknown>;
      const value = String((data.Value ?? base.Value ?? "")).trim();
      const retStatus = Number(base.RetStatus ?? 0);
      const message = baseMessage(retStatus);
      if (retStatus !== 1 || value.startsWith("-") || value === "0") {
        return json({
          error: "melipayamak_error",
          ret_status: retStatus,
          value,
          message: message ?? bodyValueMessage(value),
        }, 502);
      }
      return json({ value, status: "pending_approval", message: "الگو ثبت شد و در انتظار تأیید است." });
    }

    if (action === "editBody") {
      const bodyId = Number(payload.bodyId ?? 0);
      const title = String(payload.title ?? "").trim();
      const body = String(payload.body ?? "").trim();
      if (!Number.isFinite(bodyId) || bodyId <= 0 || title.length === 0 || body.length === 0) {
        return json({ error: "invalid_request" }, 400);
      }
      const result = await shareService("EditBody", { bodyId, title, body });
      if ("error" in result) return json(result, 502);
      const data = result.data as Record<string, unknown>;
      const base = (data.MyBase ?? data) as Record<string, unknown>;
      const value = String((data.Value ?? base.Value ?? "")).trim();
      const retStatus = Number(base.RetStatus ?? 0);
      if (retStatus !== 1 || value.startsWith("-") || value === "0") {
        return json({
          error: "melipayamak_error",
          ret_status: retStatus,
          value,
          message: baseMessage(retStatus) ?? bodyValueMessage(value),
        }, 502);
      }
      return json({ value, status: "pending_approval", message: "ویرایش ثبت شد و در انتظار تأیید است." });
    }

    if (action === "deleteBody") {
      const bodyId = Number(payload.bodyId ?? 0);
      if (!Number.isFinite(bodyId) || bodyId <= 0) return json({ error: "invalid_request" }, 400);
      const result = await shareService("DeleteBody", { bodyId });
      if ("error" in result) return json(result, 502);
      const data = result.data as Record<string, unknown>;
      const base = (data.MyBase ?? data) as Record<string, unknown>;
      const value = String((data.Value ?? base.Value ?? "")).trim();
      const retStatus = Number(base.RetStatus ?? 0);
      if (retStatus !== 1 || value.startsWith("-") || value === "0") {
        return json({
          error: "melipayamak_error",
          ret_status: retStatus,
          value,
          message: baseMessage(retStatus) ?? bodyValueMessage(value),
        }, 502);
      }
      return json({ value, message: "الگو حذف شد." });
    }

    return json({ error: "invalid_action" }, 400);
  } catch (error) {
    return json({ error: "melipayamak_unreachable", detail: String(error) }, 502);
  }
});

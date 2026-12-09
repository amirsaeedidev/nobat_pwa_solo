# راه‌اندازی فرم رزرو Cloudflare + Supabase

این راهنما مربوط به شاخه `cloudflare-form-integration` است. فرم مشتری روی Cloudflare Pages اجرا می‌شود و داده‌ها فقط از طریق Edge Function `public-booking` خوانده/ثبت می‌شوند.

## معماری

- Flutter: مدیریت پروفایل عمومی سالن، گالری، اطلاعات پرداخت، خدمات، مبلغ بیعانه و تم رنگی فرم.
- Cloudflare Pages: میزبانی رابط فرم و API proxy هم‌مبدأ.
- Supabase Edge Function: کنترل ورودی، اعتبارسنجی Turnstile، محدودیت نرخ و منطق رزرو.
- Supabase Database: خدمات، مشتری، نوبت، Snapshot خدمت، رسید و تنظیمات سالن.
- Supabase Storage: تصاویر گالری در bucket عمومی `business-logos` و رسیدها در bucket خصوصی `appointment-receipts`.

**کلید `service_role` یا `sb_secret` هرگز نباید در Flutter، Cloudflare Pages Variables، فایل‌های نمونه یا Git قرار بگیرد.** Edge Function به‌صورت داخلی از کلید service role خود Supabase استفاده می‌کند.

## ۱. اعمال Migration

فایل زیر را روی پروژه Supabase همان سالن اعمال کن:

`supabase/migrations/20261208100000_cloudflare_public_booking_hardening.sql`

این Migration:
- ستون `services.deposit_toman` را اضافه می‌کند.
- ذخیره بیعانه را از همان RPC ذخیره خدمت انجام می‌دهد.
- جدول محدودیت نرخ درخواست را با کلید SHA-256 نگه می‌دارد؛ IP خام ذخیره نمی‌شود.
- RPC محدودیت نرخ فقط برای `service_role` قابل اجراست.
- ثبت appointment + appointment_services + appointment_receipts را در یک تراکنش انجام می‌دهد.
- RPC پروفایل را برای ذخیره gallery و payment توسعه می‌دهد.

قبل از اعمال روی پروژه واقعی، از دیتابیس نسخه پشتیبان بگیر و ابتدا روی پروژه آزمایشی اجرا کن.

## ۲. تنظیم Turnstile در Supabase

یک Turnstile Widget برای دامنه فرم بساز. مقدار Secret را فقط به‌عنوان Secret در Supabase ذخیره کن:

```bash
supabase secrets set --project-ref YOUR_PROJECT_REF TURNSTILE_SECRET_KEY=YOUR_TURNSTILE_SECRET
```

این مقدار باید با Secret همان Widget در تنظیمات Cloudflare Pages یکسان باشد. Site Key محرمانه نیست؛ Secret Key محرمانه است.

## ۳. Deploy Edge Function

بعد از اعمال Migration و ثبت Secret:

```bash
supabase functions deploy public-booking --no-verify-jwt --project-ref YOUR_PROJECT_REF
```

در این endpoint، JWT Gateway عمداً خاموش است؛ چون درخواست عمومی از طریق فرم رزرو می‌آید. جایگزین آن کنترل‌های داخل تابع هستند: Turnstile server-side، rate limit پایدار، شناسه عمومی سالن، اعتبارسنجی داده و دسترسی service-role فقط در سمت سرور. بدون Secret معتبر Turnstile، رزرو و رهگیری رد می‌شوند.

## ۴. تنظیم Cloudflare Pages

در پروژه Pages که از پوشه `cloudflare-form` ساخته شده، این Variables را ثبت کن:

- `SUPABASE_URL`: آدرس پروژه Supabase
- `SUPABASE_PUBLISHABLE_KEY`: کلید publishable همان پروژه؛ این کلید عمومی است.
- `PUBLIC_BOOKING_SLUG`: شناسه عمومی سالن که در صفحه «اتصال فرم Cloudflare» ذخیره شده است.
- `TURNSTILE_SITE_KEY`: Site Key ویجت Turnstile

این مورد را فقط در بخش **Secrets** ذخیره کن:

- `TURNSTILE_SECRET_KEY`: Secret ویجت Turnstile

Build:
- Root directory: `cloudflare-form`
- Build command: `npm run build`
- Output directory: `dist`

دامنه `pages.dev` به‌صورت پیش‌فرض فعال می‌شود؛ دامنه اختصاصی را بعداً از تنظیمات Cloudflare Pages اضافه کن.

## ۵. تنظیمات داخل اپلیکیشن

در اپلیکیشن:
1. در صفحه «اتصال فرم Cloudflare» شناسه سالن را ذخیره کن.
2. آدرس تصاویر گالری را وارد کن یا از دستگاه تصویر انتخاب کن تا در Supabase Storage بارگذاری شود.
3. در صفحه «ظاهر برنامه» یکی از سه تم فرم (صورتی پاستیلی، کرم و قهوه‌ای، سفید مینیمال) را انتخاب کن؛ این مقدار در `business_settings.booking_form` ذخیره و به فرم Cloudflare ارسال می‌شود.
4. در صورت دریافت بیعانه، نمایش اطلاعات پرداخت را فعال و اطلاعات عمومی حساب را ثبت کن.
5. در صفحه مدیریت خدمات، برای هر خدمت مقدار «بیعانه رزرو آنلاین» را تعیین کن. مقدار صفر یعنی بدون بیعانه.

اگر بیعانه یک خدمت بیشتر از صفر باشد، API ثبت نوبت بدون رسید معتبر را قبول نمی‌کند و نوبت تا بررسی رسید در وضعیت pending می‌ماند.

## ۶. نکات امنیتی و محدودیت‌های نسخه فعلی

- رسیدها در bucket خصوصی ذخیره می‌شوند؛ لینک عمومی برای رسید ساخته نمی‌شود.
- تصاویر گالری عمومی هستند؛ اطلاعات کارت/شبا نیز عمداً برای مشتری قابل مشاهده است.
- رمز یا CVV کارت بانکی را هرگز ذخیره نکن.
- کد رهگیری برای جست‌وجو کافی است؛ آن را محرمانه نگه دار و در اختیار افراد دیگر قرار نده.
- لغو توسط مشتری و تغییر نوبت از endpoint عمومی غیرفعال است.
- rate limit پایدار است، اما برای مقیاس بالا باید Cloudflare WAF/Rate Limiting نیز فعال شود.
- عملیات رزرو در دیتابیس اتمیک است؛ فایل رسید پیش از تراکنش بارگذاری می‌شود و در صورت شکست تراکنش حذف خواهد شد.
- تم رنگی قابل انتخاب است؛ ویرایش عنوان/زیرعنوان، ترتیب بخش‌ها و نمایش/عدم نمایش هر بخش هنوز پیاده‌سازی نشده است.
- این شاخه به‌تنهایی به معنی deploy شدن Migration یا Edge Function روی پروژه مشتری نیست. پس از deploy باید تست واقعی catalog، slots، booking، receipt و lookup انجام شود.

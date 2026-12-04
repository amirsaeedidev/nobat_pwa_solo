# راهنمای کامل دیپلوی — از Push تا دامنه اختصاصی

این سند قدم‌به‌قدم توضیح می‌دهد چطور کد را روی GitHub بگذارید، فایل `.env` بسازید،
خروجی وب (فولدر `build/web`) را تولید کنید، آن را روی هاست/GitHub Pages آپلود کنید،
دامنه اختصاصی وصل کنید و در پایان همه‌چیز را تست کنید.

مقادیر پروژه شما (برای کپی مستقیم در مراحل بعدی):

```
SUPABASE_URL=https://ccwukjmjonfvzwpndlpd.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_r0rvNSmF4fHUNpgjSYCTdw_WazHCcyS
PUBLIC_SLUG=datetime-salon
GitHub repo: https://github.com/amirsaeedidev/Nobat_pwa_single
Branch: solo-salon
```

---

## بخش ۱ — Push کردن کد به GitHub

### روش الف) از همین دستیار بخواهید push کند (سریع‌ترین راه)

1. وارد <https://github.com/settings/tokens?type=beta> شوید (یا از منوی
   Settings → Developer settings → Personal access tokens → Fine-grained tokens).
2. **Generate new token** را بزنید.
3. **Resource owner**: اکانت/سازمانی که ریپوی `Nobat_pwa_single` در آن است.
4. **Repository access** → **Only select repositories** → `Nobat_pwa_single` را انتخاب کنید.
5. در **Permissions** → **Repository permissions** → `Contents` را روی
   **Read and write** بگذارید (بقیه را دست نزنید).
6. **Generate token** را بزنید و توکن (با پیشوند `github_pat_...`) را کپی کنید
   — فقط همین یک‌بار نمایش داده می‌شود.
7. توکن را همین‌جا در چت برای من بفرستید تا بلافاصله ۱۱ کامیت آماده را
   روی برنچ `solo-salon` push کنم.

> توکن را بعد از پایان کار می‌توانید از همان صفحه حذف/Revoke کنید.

### روش ب) خودتان از یک کامپیوتر دیگر Push کنید

اگر ریپو را از قبل کلون کرده‌اید:

```bash
git fetch origin
git checkout solo-salon
git pull origin solo-salon
# فایل‌های جدید را از این Sandbox کپی کنید، سپس:
git add -A
git commit -m "sync changes"
git push origin solo-salon
```

اگر هنوز کلون نکرده‌اید و می‌خواهید از صفر شروع کنید، باید فایل‌های پوشه
`nobat_pwa` را دانلود کرده و در یک ریپوی گیت محلی قرار دهید، سپس:

```bash
git init
git remote add origin https://github.com/amirsaeedidev/Nobat_pwa_single.git
git checkout -b solo-salon
git add -A
git commit -m "initial import"
git push -u origin solo-salon
```

هنگام push، گیت‌هاب یوزرنیم/پسورد کلاسیک را دیگر قبول نمی‌کند؛ باید همان
Personal Access Token بالا را به‌جای پسورد وارد کنید.

---

## بخش ۲ — ساخت فایل `.env`

این فایل مقادیر Supabase را در زمان **build** به اپ تزریق می‌کند (در کد یا
مخزن گیت ذخیره نمی‌شود — به همین دلیل `.env` در `.gitignore` است).

۱. در ریشهٔ پروژه (کنار `pubspec.yaml`) فایلی به نام `.env` بسازید:

```json
{
  "SUPABASE_ENABLED": "true",
  "SUPABASE_URL": "https://ccwukjmjonfvzwpndlpd.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_r0rvNSmF4fHUNpgjSYCTdw_WazHCcyS",
  "PUBLIC_SLUG": "datetime-salon"
}
```

۲. این فایل را **هرگز** کامیت/پوش نکنید (کلید publishable مشکلی ندارد لو برود،
   ولی تمیزتر است جدا نگه دارید؛ فایل `.env.example` نمونهٔ بدون مقدار واقعی است).

---

## بخش ۳ — ساخت خروجی وب (فولدر `build/web`)

```bash
flutter pub get
flutter build web --release --dart-define-from-file=.env
```

بعد از اتمام، پوشهٔ **`build/web`** ساخته می‌شود — همین پوشه (شامل
`index.html`, `main.dart.js`, `assets/`, ...) چیزی است که باید روی هاست
آپلود شود. **کل محتوای داخل `build/web`** را آپلود کنید، نه خود پوشهٔ `build`.

---

## بخش ۴ — دیپلوی/آپلود (۳ روش، یکی را انتخاب کنید)

### روش ۱ — GitHub Pages با دیپلوی خودکار (توصیه‌شده، چون کدتان همین‌جا روی GitHub است)

یک Workflow آماده در مسیر `.github/workflows/deploy-web.yml` در ریپو گذاشته
شده که با هر push روی `solo-salon` به‌صورت خودکار build و دیپلوی می‌کند.
فقط یک‌بار باید تنظیمش کنید:

1. در گیت‌هاب: **Settings → Secrets and variables → Actions → New repository secret**
   و این سه مقدار را یکی‌یکی اضافه کنید:
   | Name | Value |
   |---|---|
   | `SUPABASE_URL` | `https://ccwukjmjonfvzwpndlpd.supabase.co` |
   | `SUPABASE_PUBLISHABLE_KEY` | `sb_publishable_r0rvNSmF4fHUNpgjSYCTdw_WazHCcyS` |
   | `PUBLIC_SLUG` | `datetime-salon` |
2. **Settings → Pages → Build and deployment → Source** را روی
   **GitHub Actions** بگذارید.
3. اگر **دامنهٔ اختصاصی** دارید (بخش ۵)، در همان فایل Workflow مقدار
   `BASE_HREF: "/"` را دست نزنید (پیش‌فرض درست است).
   اگر دامنه ندارید و فقط از آدرس پیش‌فرض
   `https://amirsaeedidev.github.io/Nobat_pwa_single/` استفاده می‌کنید،
   در فایل `.github/workflows/deploy-web.yml` مقدار
   `BASE_HREF: "/"` را به `BASE_HREF: "/Nobat_pwa_single/"` تغییر دهید.
4. با هر `git push origin solo-salon` بعدی، تب **Actions** در گیت‌هاب
   وضعیت build/دیپلوی را نشان می‌دهد؛ چند دقیقه طول می‌کشد.
5. آدرس نهایی (تا قبل از اتصال دامنه):
   `https://amirsaeedidev.github.io/Nobat_pwa_single/#/book`

### روش ۲ — Netlify Drop (ساده‌ترین، بدون نیاز به تنظیم Secrets)

1. دستور بخش ۳ را همین‌جا یا روی سیستم خودتان اجرا کنید تا `build/web` ساخته شود.
2. به <https://app.netlify.com/drop> بروید.
3. پوشهٔ `build/web` را با ماوس بکشید و در صفحه رها کنید.
4. در عرض چند ثانیه یک آدرس مثل `https://my-salon-123.netlify.app` می‌گیرید.
5. برای هر آپدیت بعدی، دوباره build بگیرید و همین کار را تکرار کنید (یا حساب
   بسازید و ریپو را به Netlify وصل کنید تا خودکار شود).

### روش ۳ — هاست اشتراکی/cPanel ایرانی

1. دستور بخش ۳ را اجرا کنید تا `build/web` ساخته شود.
2. وارد File Manager هاست یا FTP شوید.
3. **همهٔ فایل‌های داخل** `build/web` (نه خود پوشه) را در `public_html`
   (یا `public_html/book` اگر زیرمسیر می‌خواهید) آپلود کنید.
4. چون مسیریابی اپ از نوع Hash است (`/#/book`)، نیازی به تنظیم rewrite خاصی
   نیست؛ همین که `index.html` در ریشه باشد کافی است.

---

## بخش ۵ — اتصال دامنه اختصاصی

### اگر از GitHub Pages استفاده می‌کنید
1. **Settings → Pages → Custom domain** → دامنه را بنویسید (مثلاً `booking.mysalon.ir`) و Save.
2. نزد ارائه‌دهندهٔ دامنه (مثلاً سرویس DNS) یک رکورد اضافه کنید:
   - برای ساب‌دامین (`booking.mysalon.ir`): رکورد **CNAME** به مقصد
     `amirsaeedidev.github.io`
   - برای دامنهٔ ریشه (`mysalon.ir`): ۴ رکورد **A** به آی‌پی‌های گیت‌هاب:
     `185.199.108.153` / `.109.153` / `.110.153` / `.111.153`
3. چند دقیقه تا چند ساعت صبر کنید تا DNS منتشر شود؛ گیت‌هاب گواهی HTTPS را
   خودش (رایگان) صادر می‌کند — تیک **Enforce HTTPS** را بعد از فعال شدن بزنید.

### اگر از Netlify استفاده می‌کنید
1. در داشبورد سایت → **Domain settings → Add a domain**.
2. دامنه را وارد کنید؛ Netlify دستور DNS دقیق (CNAME یا Netlify DNS) را نشان می‌دهد.
3. HTTPS به‌صورت خودکار و رایگان فعال می‌شود.

### اگر از هاست cPanel استفاده می‌کنید
دامنه را از همان پنل هاست (یا ثبت‌کنندهٔ دامنه) به IP هاست وصل کنید؛ معمولاً
همین الان این کار انجام‌شده چون سایت روی همان هاست است.

---

## بخش ۶ — یک تنظیم مهم در Supabase بعد از گرفتن دامنه نهایی

وارد Supabase Dashboard → **Authentication → URL Configuration** شوید و
دامنهٔ نهایی را به **Redirect URLs** اضافه کنید (برای ورود مالک از روی وب):

```
https://booking.mysalon.ir/*
```

(اگر فقط فرم رزرو مشتری را روی وب می‌گذارید و ورود مالک فقط از اپ موبایل/دسکتاپ
است، این مرحله اختیاری است.)

---

## بخش ۷ — چک‌لیست تست نهایی

بعد از آپلود، این موارد را به‌ترتیب تست کنید:

- [ ] باز کردن `https://DOMAIN/#/book` → لیست خدمات (کاتالوگ) نمایش داده می‌شود
- [ ] انتخاب خدمت → تقویم/اسلات‌های خالی نمایش داده می‌شود
- [ ] تکمیل فرم با نام و شماره تست → پیام موفقیت و کد پیگیری (`DT-...`) دریافت می‌شود
- [ ] در اپ اصلی (پنل مدیریت)، همان نوبت در تقویم ظاهر می‌شود (تأیید sync زنده)
- [ ] جست‌وجوی نوبت با شماره تلفن در همان صفحهٔ وب (`/#/book/manage`) کار می‌کند
- [ ] لغو/جابه‌جایی نوبت از همان صفحه کار می‌کند
- [ ] (در صورت فعال بودن پیامک) پیامک تأیید نوبت واقعاً به گوشی می‌رسد

اگر هرکدام fail شد، اول Console مرورگر (F12 → Console/Network) را چک کنید؛
بیشتر مشکلات یا از مقادیر اشتباه در `.env`/Secrets است یا از عدم تطابق
`PUBLIC_SLUG` با اسلاگ واقعی کسب‌وکار در تنظیمات.

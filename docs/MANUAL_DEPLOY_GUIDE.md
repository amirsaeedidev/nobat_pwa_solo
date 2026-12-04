# راهنمای کامل اجرای ۱۰۰٪ دستی — از دانلود تا دامنه

این راهنما برای کسی نوشته شده که می‌خواهد **همه‌چیز را خودش، روی کامپیوتر
خودش** انجام دهد: دانلود پروژه، Push به GitHub، اتصال به Supabase، ساخت
ساب‌دامین و اتصال نهایی — بدون این‌که دستیار هیچ توکن یا دسترسی‌ای داشته باشد.

مقادیر پروژهٔ شما (در تمام مراحل بعدی از همین‌جا کپی کنید):

```
GitHub repo   : https://github.com/amirsaeedidev/Nobat_pwa_single.git
Branch        : solo-salon
SUPABASE_URL  : https://ccwukjmjonfvzwpndlpd.supabase.co
SUPABASE_PUBLISHABLE_KEY : sb_publishable_r0rvNSmF4fHUNpgjSYCTdw_WazHCcyS
PUBLIC_SLUG   : datetime-salon
```

---

## مرحله ۰ — دانلود فایل‌های پروژه از این محیط

یک فایل فشرده آماده‌شده: **`nobat_pwa_source.zip`** (شامل کل کد، تاریخچهٔ
گیت فعلی در پوشهٔ `.git/`، و همین راهنماها) در پنل فایل‌های این محیط کنار
چت قابل مشاهده/دانلود است. آن را روی کامپیوتر خودتان دانلود و در یک پوشه
مثل `C:\Projects\nobat_pwa` یا `~/Projects/nobat_pwa` اکسترکت (Extract) کنید.

> نکتهٔ امنیتی: این زیپ کلید `service_role` یا رمز هیچ پنلی را ندارد؛ فقط
> کد و کلید عمومی (publishable) Supabase در آن هست که برای کار کردن اپ لازم
> است و افشای آن مشکلی ایجاد نمی‌کند.

---

## مرحله ۱ — نصب پیش‌نیازها روی کامپیوتر خودتان

۱. **Git** را نصب کنید: <https://git-scm.com/downloads>
   بعد از نصب در ترمینال/CMD تست کنید: `git --version`

۲. **Flutter SDK نسخهٔ ۳.۵۰.۱ یا بالاتر** را نصب کنید:
   <https://docs.flutter.dev/get-started/install>
   بعد از نصب تست کنید: `flutter --version` (باید Dart SDK نسخهٔ ۳.۹ یا بالاتر را نشان دهد)
   سپس: `flutter doctor` را اجرا کنید و مطمئن شوید خطای حیاتی ندارد (برای
   build وب فقط Chrome/یک مرورگر لازم است، نیازی به Android Studio نیست).

---

## مرحله ۲ — بررسی پروژهٔ دانلودشده

در ترمینال، وارد پوشهٔ اکسترکت‌شده شوید:

```bash
cd nobat_pwa
git status
git log --oneline -5
```

باید حدود ۱۲ کامیت با پیام‌هایی مثل `feat(solo): convert DateTime to
single-owner salon edition` ببینید. اگر `git status` خطای
"not a git repository" داد یعنی پوشهٔ `.git` در زیپ گم شده — در این صورت
به بخش «اگر تاریخچهٔ گیت را ندارید» در پایین همین مرحله مراجعه کنید.

### اگر تاریخچهٔ گیت را ندارید (شروع از صفر)
```bash
git init
git checkout -b solo-salon
git add -A
git commit -m "initial import"
```

---

## مرحله ۳ — ساخت Personal Access Token در GitHub

گیت‌هاب دیگر یوزرنیم/پسورد ساده را برای Push قبول نمی‌کند؛ باید توکن بسازید:

1. وارد <https://github.com/settings/tokens?type=beta> شوید.
2. **Generate new token** را بزنید.
3. **Token name**: مثلاً `nobat-pwa-push`
4. **Resource owner**: اکانتی که صاحب ریپوی `Nobat_pwa_single` است.
5. **Repository access** → **Only select repositories** → `Nobat_pwa_single`
6. **Permissions → Repository permissions → Contents** → **Read and write**
7. **Generate token** و رشتهٔ `github_pat_...` را در جای امنی (مثلاً Notepad) کپی کنید — فقط یک‌بار نشان داده می‌شود.

---

## مرحله ۴ — اتصال ریموت و Push دستی

```bash
cd nobat_pwa
git remote -v
```

- اگر `origin` نشان داد، به مرحلهٔ بعد بروید.
- اگر چیزی نشان نداد:
  ```bash
  git remote add origin https://github.com/amirsaeedidev/Nobat_pwa_single.git
  ```

حالا Push کنید:

```bash
git push -u origin solo-salon
```

- وقتی **Username** خواست: یوزرنیم گیت‌هاب خودتان را بزنید.
- وقتی **Password** خواست: پسورد را نزنید؛ **توکن مرحلهٔ ۳** را به‌جای پسورد
  Paste کنید.

اگر پیام `rejected (non-fast-forward)` دیدید یعنی ریپوی گیت‌هاب از قبل
کامیت‌هایی دارد که این پوشه ندارد؛ یکی از این دو را انتخاب کنید:

```bash
# الف) تاریخچهٔ گیت‌هاب را بگیرید و merge کنید
git pull origin solo-salon --allow-unrelated-histories
git push origin solo-salon

# ب) اگر مطمئنید نسخهٔ شما درست‌تر است و می‌خواهید جایگزین کنید (احتیاط!)
git push origin solo-salon --force
```

Push موفق را در صفحهٔ گیت‌هاب، تب **Code**، برنچ `solo-salon` چک کنید.

---

## مرحله ۵ — اتصال به Supabase (ساخت فایل `.env`)

بک‌اند Supabase از قبل کامل راه‌اندازی شده (دیتابیس، Edge Functionها، ادمین).
شما فقط باید اپ را برای **استفاده از همان پروژه** پیکربندی کنید.

در ریشهٔ پروژه (کنار `pubspec.yaml`) فایلی دقیقاً به نام **`.env`** بسازید
(نه `.env.txt`؛ در ویندوز موقع Save As گزینهٔ "Save as type" را روی
"All Files" بگذارید) با این محتوا:

```json
{
  "SUPABASE_ENABLED": "true",
  "SUPABASE_URL": "https://ccwukjmjonfvzwpndlpd.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_r0rvNSmF4fHUNpgjSYCTdw_WazHCcyS",
  "PUBLIC_SLUG": "datetime-salon"
}
```

این فایل در `.gitignore` قرار دارد و هرگز نباید Push شود (صرفاً برای Build
محلی روی کامپیوتر شماست).

---

## مرحله ۶ — ساخت خروجی وب

```bash
flutter pub get
flutter build web --release --dart-define-from-file=.env
```

بعد از چند دقیقه، پوشهٔ **`build/web`** ساخته می‌شود. تمام فایل‌های **داخل**
این پوشه (`index.html`, `main.dart.js`, `assets/`, …) چیزی است که روی
هاست آپلود خواهید کرد.

برای تست سریع قبل از آپلود، می‌توانید محلی اجرا کنید:
```bash
cd build/web
python3 -m http.server 8080
```
و در مرورگر `http://localhost:8080/#/book` را باز کنید.

---

## مرحله ۷ — آپلود روی هاست (یکی را انتخاب کنید)

### گزینه الف) هاست اشتراکی/cPanel (رایج‌ترین برای دامنه‌های ir.)

1. وارد **cPanel → File Manager** شوید.
2. اگر می‌خواهید روی یک ساب‌دامین جدا باشد (پیشنهاد می‌شود)، اول به
   مرحلهٔ ۸ بروید و ساب‌دامین را بسازید؛ cPanel یک پوشه مثل
   `public_html/booking` برایش می‌سازد.
3. وارد همان پوشه شوید و **همهٔ فایل‌های داخل `build/web`** (نه خود پوشه)
   را Upload کنید (می‌توانید اول یک zip از محتوای `build/web` بسازید،
   آپلود کنید و در File Manager با گزینهٔ Extract باز کنید — سریع‌تر است).
4. مطمئن شوید `index.html` مستقیماً داخل همان پوشه است، نه یک لایه‌تودرتو.

### گزینه ب) Netlify (رایگان، بدون نیاز به هاست جداگانه)

1. به <https://app.netlify.com/drop> بروید (نیازی به ثبت‌نام هم نیست برای تست اولیه).
2. پوشهٔ `build/web` را با ماوس بکشید و رها کنید.
3. یک آدرس موقت مثل `https://xyz123.netlify.app` می‌گیرید؛ ساب‌دامین
   اختصاصی را در مرحلهٔ ۸ وصل می‌کنید.

### گزینه ج) GitHub Pages (چون کد همین‌جا روی GitHub است)

1. در گیت‌هاب: **Settings → Secrets and variables → Actions → New repository secret**
   و این سه را اضافه کنید:
   | Name | Value |
   |---|---|
   | `SUPABASE_URL` | `https://ccwukjmjonfvzwpndlpd.supabase.co` |
   | `SUPABASE_PUBLISHABLE_KEY` | `sb_publishable_r0rvNSmF4fHUNpgjSYCTdw_WazHCcyS` |
   | `PUBLIC_SLUG` | `datetime-salon` |
2. **Settings → Pages → Build and deployment → Source** → **GitHub Actions**.
3. یک Workflow آماده در مسیر `.github/workflows/deploy-web.yml` همین الان
   در پروژه هست؛ با هر `git push` روی `solo-salon` خودش build/دیپلوی می‌کند
   (تب **Actions** در گیت‌هاب پیشرفت را نشان می‌دهد).
4. اگر ساب‌دامین اختصاصی وصل می‌کنید (مرحلهٔ ۸)، مقدار `BASE_HREF: "/"`
   در همان فایل Workflow را دست نزنید. اگر فقط از آدرس پیش‌فرض
   `amirsaeedidev.github.io/Nobat_pwa_single` استفاده می‌کنید، آن را به
   `"/Nobat_pwa_single/"` تغییر دهید، کامیت و Push کنید.

---

## مرحله ۸ — ساخت ساب‌دامین و اتصال DNS

فرض: دامنهٔ اصلی `mysalon.ir` را از قبل دارید و می‌خواهید
`booking.mysalon.ir` به فرم رزرو اشاره کند.

### اگر هاست cPanel دارید (ساده‌ترین حالت — دامنه و هاست یکی است)
1. **cPanel → Domains → Subdomains**
2. Subdomain: `booking` — Domain: `mysalon.ir` — Document Root: پیشنهادی را بپذیرید یا `public_html/booking` بگذارید.
3. **Create**. چند دقیقه بعد `booking.mysalon.ir` فعال می‌شود (DNS داخلی
   هاست خودکار تنظیم می‌شود چون دامنه و هاست یکی‌اند).
4. فایل‌های مرحلهٔ ۷-الف را دقیقاً در همین پوشهٔ ساخته‌شده آپلود کنید.

### اگر دامنه جای دیگری ثبت شده ولی هاست/Netlify/GitHub Pages جداست
باید یک رکورد DNS نزد **ارائه‌دهندهٔ دامنه** (جایی که دامنه را خریده‌اید؛
پنل DNS معمولاً در همان‌جاست) اضافه کنید:

**برای Netlify:**
| نوع رکورد | Host/Name | مقدار (Value/Target) |
|---|---|---|
| CNAME | `booking` | آدرسی که Netlify در Domain settings نشان می‌دهد (مثل `xyz123.netlify.app`) |

سپس در Netlify: **Site settings → Domain management → Add a custom domain** → `booking.mysalon.ir` را وارد کنید. Netlify خودش HTTPS رایگان صادر می‌کند.

**برای GitHub Pages:**
| نوع رکورد | Host/Name | مقدار (Value/Target) |
|---|---|---|
| CNAME | `booking` | `amirsaeedidev.github.io` |

سپس در گیت‌هاب: **Settings → Pages → Custom domain** → `booking.mysalon.ir`
را وارد و Save کنید. بعد از چند دقیقه تا چند ساعت (انتشار DNS)، تیک
**Enforce HTTPS** را فعال کنید.

> راهنمای دقیق افزودن رکورد DNS در هر ثبت‌کنندهٔ دامنه کمی فرق دارد؛ معمولاً
> مسیر «مدیریت DNS» یا «DNS Zone» در پنل همان سایتی است که دامنه را از آن
> خریده‌اید. اگر نام آن ثبت‌کننده را بگویید، مراحل دقیق‌تر برایش می‌نویسم.

### تست انتشار DNS
```bash
nslookup booking.mysalon.ir
```
یا در سایت <https://dnschecker.org> آدرس ساب‌دامین را وارد کنید تا ببینید
در مناطق مختلف دنیا به مقصد درست resolve شده یا نه.

---

## مرحله ۹ — تنظیم نهایی در Supabase

بعد از این‌که `https://booking.mysalon.ir` بالا آمد:

1. وارد داشبورد Supabase پروژه (`ccwukjmjonfvzwpndlpd`) شوید.
2. **Authentication → URL Configuration → Redirect URLs** → اضافه کنید:
   ```
   https://booking.mysalon.ir/*
   ```
3. **Save**.

(این مرحله فقط برای ورود مالک/کارمند از همین دامنهٔ وب لازم است؛ فرم
عمومی رزرو مشتری بدون نیاز به ورود کار می‌کند و به این تنظیم وابسته نیست.)

---

## مرحله ۱۰ — چک‌لیست تست نهایی

- [ ] باز کردن `https://booking.mysalon.ir/#/book` → خدمات نمایش داده می‌شود
- [ ] انتخاب خدمت → اسلات‌های خالی نمایش داده می‌شود
- [ ] ثبت یک نوبت تستی → کد پیگیری (`DT-...`) دریافت می‌شود
- [ ] در پنل مدیریت (اپ اصلی)، همان نوبت در تقویم دیده می‌شود
- [ ] جست‌وجوی نوبت با شماره تلفن در `/#/book/manage` کار می‌کند
- [ ] گواهی HTTPS سبز/معتبر است (قفل کنار آدرس در مرورگر)

اگر جایی گیر کردید، دقیقاً بگویید کدام مرحله و چه پیام خطایی دیدید تا
دقیق‌تر راهنمایی کنم.

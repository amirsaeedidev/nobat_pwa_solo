# اتصال DateTime به Supabase — نسخه آرایشگاه تک‌نفره (کامل + ریل‌تایم)

## وضعیت معماری

- برنامه به‌صورت پیش‌فرض با داده‌های محلی `Datamonck` اجرا می‌شود (حالت آفلاین، بدون شبکه).
- Supabase فقط وقتی فعال می‌شود که `SUPABASE_ENABLED=true` و URL و Publishable Key در زمان Build تزریق شده باشند.
- Startup هیچ Query شبکه‌ای اجرا نمی‌کند؛ اگر Supabase غیرفعال یا غیرقابل مقداردهی باشد، برنامه در حالت آفلاین باقی می‌ماند.
- کلید Publishable برای کلاینت است. هرگز `service_role` یا `sb_secret` را در اپ، فایل env کلاینت یا Git قرار ندهید.
- در حالت ابری، تا وقتی نشست فعال نباشد صفحه ورود مالک نمایش داده می‌شود و پس از ورود، همه Providerها داده را از سرور بارگذاری می‌کنند.

## تنظیم محیط

1. فایل `.env.example` را به `.env` کپی کنید.
2. مقادیر URL و Publishable Key را از Supabase Dashboard > Connect بردارید.
3. برای صفحه رزرو عمومی، شناسه عمومی مجموعه را هم تزریق کنید (پیش‌فرض `datetime-salon`):

```json
{
  "SUPABASE_ENABLED": "true",
  "SUPABASE_URL": "https://<PROJECT>.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_...",
  "PUBLIC_SLUG": "my-salon"
}
```

4. اجرا و ساخت:

```bash
flutter pub get
flutter run --dart-define-from-file=.env
flutter build web --release --dart-define-from-file=.env --no-tree-shake-icons
flutter build apk --release --dart-define-from-file=.env
```

برای Build آفلاین و بدون اتصال، فایل `.env` را تزریق نکنید.

## مهاجرت‌های دیتابیس

پوشه `supabase/migrations` شامل تمام Schema، RLS، RPC و Indexهای پروژه است. برای اعمال روی پروژه:

```bash
supabase link --project-ref <PROJECT_REF>
supabase db push
```

مهم‌ترین مهاجرت‌ها:

| مهاجرت | کاربرد |
|---|---|
| `20261119210110_datetime_core_records.sql` | `businesses`، `business_memberships`، `app_records` |
| `20261124164613_datetime_relational_business_schema.sql` | مشتریان، خدمات، پرسنل، نوبت‌ها، RPCهای چرخه نوبت |
| `20261125184918_datetime_business_settings.sql` | تنظیمات مجموعه و RPC پروفایل |
| `20261128180007_datetime_business_profile_rpc.sql` | ذخیره اتمیک پروفایل/مکان |
| `20261201120000_datetime_solo_salon_operations_settings.sql` | ذخیره ساعات کاری، تعطیلات، قواعد رزرو، پیامک و اعلان‌ها |
| `20261201150000_datetime_sms_and_realtime.sql` | جدول‌های پیامک، قالب‌های پیش‌فرض و فعال‌سازی Realtime |
| `20261201170000_datetime_melipayamak_patterns.sql` | ستون‌های کد الگو (BodyID) و متغیرهای پترن در قالب‌ها |
| `20261201180000_datetime_service_images_storage.sql` | باکت `service-images` و سیاست‌های آپلود/خواندن تصویر خدمت |
| `20261201190000_datetime_business_backups.sql` | جدول پشتیبان‌ها + نگهداری ۳۰ نسخه آخر |

> در نسخه تک‌نفره، یک ردیف فعال در `employees` (مالک) وجود دارد و تمام نوبت‌ها به همان مالک متصل می‌شوند؛ هیچ Staff یا نقش پرسنلی در UI مدیریت نمی‌شود.

## ساخت پروژه جدید (از صفر)

1. در [supabase.com](https://supabase.com) یک پروژه جدید بسازید (منطقه نزدیک ایران، مثلاً `eu-central-1`).
2. از مسیر **Project Settings → API Keys** مقدار `Publishable key` و از **Data API** مقدار Project URL را بردارید و در `.env` بگذارید.
3. ابزار CLI را نصب و به پروژه وصل شوید:

```bash
npm install -g supabase
supabase login
supabase link --project-ref <PROJECT_REF>
```

4. تمام Migrationها را اعمال کنید:

```bash
supabase db push
```

5. توابع لبه را Deploy کنید:

```bash
supabase functions deploy public-booking
supabase functions deploy send-sms
supabase functions deploy melipayamak
supabase functions deploy backup
```

6. در **Database → Replication → supabase_realtime** بررسی کنید جدول‌های زیر عضو Publication باشند (Migration `20261201150000` این کار را انجام می‌دهد):
   `appointments`, `appointment_services`, `customers`, `services`, `employee_working_hours`, `business_holidays`, `business_settings`, `business_activity_events`, `appointment_payments`, `business_expenses`, `sms_messages`, `sms_templates`.

7. خروجی وب/اپ را با فایل محیطی بسازید:

```bash
flutter build web --release --no-tree-shake-icons --dart-define-from-file=.env
```

## ایجاد اولین مجموعه و عضویت مالک

1. در Supabase Auth یک کاربر مالک بسازید (یا از صفحه «ثبت‌نام مالک» در خود اپ استفاده کنید).
2. در SQL Editor شناسه Auth همان کاربر را جایگزین کنید:

```sql
insert into public.businesses (name, created_by)
values ('سالن زیبایی من', '<AUTH_USER_UUID>')
returning id;
```

3. شناسه برگشتی را در دستورهای بعدی قرار دهید:

```sql
insert into public.business_memberships (business_id, user_id, role, permissions)
values ('<BUSINESS_UUID>', '<AUTH_USER_UUID>', 'owner', '{}'::jsonb);

insert into public.business_settings (business_id, settings, created_by, updated_by)
values (
  '<BUSINESS_UUID>',
  jsonb_build_object(
    'profile', jsonb_build_object('public_slug', 'my-salon'),
    'location', '{}'::jsonb,
    'working_hours', jsonb_build_object(
      '0', jsonb_build_array(jsonb_build_object('start','09:00','end','13:30'), jsonb_build_object('start','15:00','end','20:00')),
      '1', jsonb_build_array(jsonb_build_object('start','09:00','end','13:30'), jsonb_build_object('start','15:00','end','20:00')),
      '2', jsonb_build_array(jsonb_build_object('start','09:00','end','13:30'), jsonb_build_object('start','15:00','end','20:00')),
      '3', jsonb_build_array(jsonb_build_object('start','09:00','end','13:30'), jsonb_build_object('start','15:00','end','20:00')),
      '4', jsonb_build_array(jsonb_build_object('start','09:00','end','13:30'), jsonb_build_object('start','15:00','end','20:00')),
      '5', jsonb_build_array(jsonb_build_object('start','09:00','end','13:30'), jsonb_build_object('start','15:00','end','20:00'))
    ),
    'holidays', jsonb_build_array(6),
    'booking_rules', jsonb_build_object('slot_interval_minutes', 15, 'max_advance_days', 30)
  ),
  '<AUTH_USER_UUID>',
  '<AUTH_USER_UUID>'
);

insert into public.employees (business_id, auth_user_id, full_name, is_active)
values ('<BUSINESS_UUID>', '<AUTH_USER_UUID>', 'نام مالک', true);
```

4. برای مالک، ساعات کاری هفتگی را در `employee_working_hours` ثبت کنید (PostgreSQL: یکشنبه = 0):

```sql
insert into public.employee_working_hours (business_id, employee_id, weekday, starts_at, ends_at, break_starts_at, break_ends_at)
values
  ('<BUSINESS_UUID>', '<EMPLOYEE_UUID>', 6, '09:00', '20:00', '13:30', '15:00'),
  ('<BUSINESS_UUID>', '<EMPLOYEE_UUID>', 0, '09:00', '20:00', '13:30', '15:00'),
  ('<BUSINESS_UUID>', '<EMPLOYEE_UUID>', 1, '09:00', '20:00', '13:30', '15:00'),
  ('<BUSINESS_UUID>', '<EMPLOYEE_UUID>', 2, '09:00', '20:00', '13:30', '15:00'),
  ('<BUSINESS_UUID>', '<EMPLOYEE_UUID>', 3, '09:00', '20:00', '13:30', '15:00'),
  ('<BUSINESS_UUID>', '<EMPLOYEE_UUID>', 4, '09:00', '20:00', '13:30', '15:00');
```

## اتصال صفحه رزرو عمومی (Web)

صفحه `/book` در حالت ابری از Edge Function با نام `public-booking` استفاده می‌کند و هیچ جدولی را مستقیم از مرورگر نمی‌خواند.

```bash
supabase functions deploy public-booking
```

اکشن‌های تابع:

| اکشن | روش | ورودی | خروجی |
|---|---|---|---|
| `catalog` | GET | `slug` | نام مجموعه و خدمات فعال |
| `slots` | GET | `slug`، `service_id`، `date` | خانه‌های زمانی آزاد/رزرو‌شده |
| `book` | POST | `slug` + بدنه `{service_id, starts_at, name, phone, note}` | نوبت ثبت‌شده |
| `lookup` | GET | `slug`، `phone` یا `reference` | نوبت‌های مشتری |
| `cancel` | POST | `slug` + بدنه `{reference, phone, reason}` | نوبت لغوشده |
| `reschedule` | POST | `slug` + بدنه `{reference, phone, starts_at}` | نوبت جابه‌جاشده |

تابع با Service Role اجرا می‌شود، قواعد کاری مجموعه (ساعات کاری مالک، تعطیلات، تداخل) را اعتبارسنجی می‌کند و در صورت تداخل، خطای `slot_conflict` برمی‌گرداند.

## Repositoryها

| ماژول | پیاده‌سازی ابری | وضعیت |
|---|---|---|
| نوبت‌ها | `SupabaseAppointmentRepository` | فعال (RPCهای چرخه نوبت) |
| مشتریان | `SupabaseCustomerRepository` | فعال |
| خدمات | `SupabaseServiceCatalogRepository` | فعال |
| تنظیمات و پروفایل | `SupabaseSettingsRepository` | فعال (پروفایل، مکان، ساعات کاری، تعطیلات، قواعد رزرو) |
| احراز هویت | `SupabaseAuthRepository` + صفحه ورود مالک | فعال |
| رزرو عمومی | `SupabasePublicBookingRepository` | فعال (Edge Function) |
| پیامک | `SupabaseSmsRepository` + Edge Function `send-sms` | فعال (پیام‌ها/قالب‌ها در سرور، ارسال واقعی با پنل مالک) |
| فعالیت و Undo | `SupabaseActivityRepository` + RPC `undo_business_activity_event` | فعال |
| مالی (دریافت/برگشت/هزینه) | `SupabaseFinanceRepository` + RPCهای مالی | فعال |
| پیشخوان و گزارش‌ها | محاسبه از حافظه همگام‌شده با Supabase | فعال |
| همگام‌سازی و ریل‌تایم | `CloudSyncService` (Hydration + Realtime) | فعال |

## همگام‌سازی و ریل‌تایم

- بعد از ورود مالک، `CloudSyncService` یک بار همه داده (مشتریان، خدمات، نوبت‌ها، مالی، پیامک، فعالیت، تنظیمات) را از سرور می‌خواند و در حافظه برنامه قرار می‌دهد؛ پیشخوان و گزارش‌ها از همین داده محاسبه می‌شوند.
- سپس روی جدول‌های فهرست‌شده در بخش ۶ مشترک می‌شود؛ هر تغییر (حتی از سمت Edge Function رزرو عمومی) با Debounce کوتاه، داده را دوباره همگام و UI را به‌روز می‌کند.
- هنگام خروج از حساب، حافظه محلی پاک می‌شود تا داده مستأجر قبلی باقی نماند.
- اگر Realtime موقتاً قطع باشد، دکمه «بازآوری» هر صفحه داده را دوباره از سرور می‌خواند.

## ارسال پیامک — ملی‌پیامک (حالت پترن)

- قالب‌ها و تاریخچه در جدول‌های `sms_templates` و `sms_messages` ذخیره می‌شوند.
- در تنظیمات پیامک: ارائه‌دهنده «ملی‌پیامک»، نام کاربری پنل و API Key را وارد کنید و «حالت پترن» را فعال بگذارید. «تست اتصال» با `GetBodies` واقعی بررسی می‌شود.
- در صفحه «قالب‌های پیامک» می‌توانید الگوهای پنل را دریافت، الگوی جدید درج و الگو حذف کنید (GetBodies / AddBody / DeleteBody). هر قالب را به BodyID وصل کنید و ترتیب متغیرهای برنامه را مشخص کنید.
- ارسال با متد رسمی `POST {endpoint}/api/SendSMS/BaseServiceNumber` انجام می‌شود؛ متغیرها به‌ترتیب با `;` جدا می‌شوند و کد بازگشتی (recId) واقعی ثبت می‌گردد.
- اگر پنل فعال نباشد یا الگو تأیید نشده باشد، پیام با وضعیت «ناموفق» و علت واقعی (کد خطای ملی‌پیامک) ثبت می‌شود؛ هیچ موفقیت جعلی نمایش داده نمی‌شود.
- توابع لبه مرتبط: `send-sms` (ارسال) و `melipayamak` (مدیریت الگوها).

Repositoryهای Mock عمداً به‌عنوان حالت آفلاین باقی مانده‌اند و هیچ‌گاه جای داده واقعی ابری را در حالت متصل نمی‌گیرند.


## تصویر خدمت (Storage)

- باکت عمومی `service-images` با مسیر `{business_id}/{timestamp}.{ext}` ساخته می‌شود.
- آپلود فقط برای عضو فعال همان مجموعه مجاز است؛ خواندن عمومی است تا تصویر در صفحه رزرو نمایش داده شود.
- در فرم خدمت، دکمه «بارگذاری تصویر» فایل را از گالری می‌گیرد، در Storage آپلود و نشانی عمومی را در خدمت ذخیره می‌کند.

## پشتیبان‌گیری خودکار

- تابع `backup` سه اکشن دارد: `create` (ساخت JSON از خدمات، مشتریان، نوبت‌ها، مالی، پیامک، فعالیت، تنظیمات، پرسنل و ساعات کاری)، `list` و `download`.
- پس از اولین همگام‌سازی هر روز، یک نسخه خودکار ساخته می‌شود؛ نسخه دستی و دانلود JSON از مسیر تنظیمات → پشتیبان‌گیری انجام می‌شود.
- حداکثر ۳۰ نسخه اخیر هر مجموعه نگهداری می‌شود (پاک‌سازی خودکار با Trigger).

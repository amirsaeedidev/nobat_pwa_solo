/// تنظیمات اجرایی مستأجر (آرایشگاه) برای اتصال عمومی وب.
///
/// مقادیر از `--dart-define` خوانده می‌شوند تا خروجی وب بدون ورود مالک هم
/// بتواند نشانی عمومی آرایشگاه را بداند. مقدار پیش‌فرض فقط یک شناسه نمونه
/// است و داده‌ای ایجاد نمی‌کند.
class RuntimeTenantConfig {
  const RuntimeTenantConfig({
    required this.publicSlug,
    this.businessId,
  });

  final String publicSlug;
  final String? businessId;

  static const String configuredBusinessId =
      String.fromEnvironment('BUSINESS_ID');

  static const String configuredPublicSlug =
      String.fromEnvironment('PUBLIC_SLUG', defaultValue: 'datetime-salon');

  static RuntimeTenantConfig get current => RuntimeTenantConfig(
        publicSlug: configuredPublicSlug,
        businessId: configuredBusinessId.trim().isEmpty
            ? null
            : configuredBusinessId.trim(),
      );

  RuntimeTenantConfig copyWith({String? publicSlug, String? businessId}) =>
      RuntimeTenantConfig(
        publicSlug: publicSlug ?? this.publicSlug,
        businessId: businessId ?? this.businessId,
      );
}

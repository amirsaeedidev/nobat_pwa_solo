import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';

import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/repositories/supabase_employee_repository.dart';
import '../../../../data/models/service.dart';
import '../../../../data/mock/app_database.dart';
import '../providers/services_provider.dart';

/// فرم افزودن/ویرایش خدمت با تنظیمات اختصاصی زمان‌بندی و قواعد رزرو.
class ServiceFormPage extends StatefulWidget {
  const ServiceFormPage({super.key, this.serviceId});

  final String? serviceId;

  @override
  State<ServiceFormPage> createState() => _ServiceFormPageState();
}

class _ServiceFormPageState extends State<ServiceFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _directCost = TextEditingController();
  final _imageUrl = TextEditingController();
  final _discountPrice = TextEditingController();
  final _discountStartsAt = TextEditingController();
  final _discountEndsAt = TextEditingController();
  final _duration = TextEditingController(text: '45');
  final _prep = TextEditingController(text: '0');
  final _buffer = TextEditingController(text: '5');
  final _maxPerDay = TextEditingController();
  final _advanceDays = TextEditingController(text: '30');
  final _depositToman = TextEditingController(text: '0');

  String _category = 'مو';
  bool _isActive = true;
  bool _requiresConfirmation = false;
  bool _onlinePaymentEnabled = false;
  bool _cardTransferEnabled = true;
  bool _receiptUploadEnabled = false;
  bool _receiptRequired = false;
  bool _saving = false;
  bool _uploadingImage = false;
  double _imageUploadProgress = 0;
  Timer? _imageUploadProgressTimer;
  bool _prefilled = false;
  Service? _existing;


  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    if (widget.serviceId != null) {
      final service = context.read<ServicesProvider>().items.where((s) => s.id == widget.serviceId).firstOrNull;
      if (service != null) {
        _existing = service;
        _title.text = service.title;
        _description.text = service.description;
        _price.text = service.price.toString();
        _directCost.text = service.directCost?.toString() ?? '';
        _imageUrl.text = service.imageUrl ?? '';
        _discountPrice.text = service.discountPrice?.toString() ?? '';
        _discountStartsAt.text = service.discountStartsAt?.toIso8601String().substring(0, 10) ?? '';
        _discountEndsAt.text = service.discountEndsAt?.toIso8601String().substring(0, 10) ?? '';
        _duration.text = service.durationMinutes.toString();
        _prep.text = service.prepMinutes.toString();
        _buffer.text = service.bufferMinutes.toString();
        _maxPerDay.text = service.maxPerDay?.toString() ?? '';
        _advanceDays.text = service.advanceDays.toString();
        _category = service.category;
        _isActive = service.isActive;
        _requiresConfirmation = service.requiresConfirmation;
        _onlinePaymentEnabled = service.onlinePaymentEnabled;
        _cardTransferEnabled = service.cardTransferEnabled;
        _receiptUploadEnabled = service.receiptUploadEnabled;
        _receiptRequired = service.receiptRequired;
        _depositToman.text = service.depositToman.toString();
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    _directCost.dispose();
    _imageUrl.dispose();
    _discountPrice.dispose();
    _discountStartsAt.dispose();
    _discountEndsAt.dispose();
    _duration.dispose();
    _prep.dispose();
    _buffer.dispose();
    _maxPerDay.dispose();
    _advanceDays.dispose();
    _depositToman.dispose();
    _imageUploadProgressTimer?.cancel();
    super.dispose();
  }

  /// بارگذاری تصویر خدمت در Supabase Storage و ثبت نشانی عمومی آن.
  Future<void> _pickAndUploadImage() async {
    final client = SupabaseService.client;
    if (client == null) {
      AppToast.show(context, 'برای بارگذاری تصویر باید به سامانه ابری متصل باشید.', success: false);
      return;
    }

    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;

      setState(() {
        _uploadingImage = true;
        _imageUploadProgress = 0.04;
      });
      _imageUploadProgressTimer?.cancel();
      _imageUploadProgressTimer = Timer.periodic(
        const Duration(milliseconds: 120),
        (timer) {
          if (!mounted || !_uploadingImage) {
            timer.cancel();
            return;
          }
          if (_imageUploadProgress < 0.88) {
            setState(() {
              _imageUploadProgress =
                  (_imageUploadProgress + 0.035).clamp(0.0, 0.88).toDouble();
            });
          }
        },
      );

      final businessId = await SupabaseEmployeeTenantScope(client).businessId;
      final bytes = await picked.readAsBytes();
      final mimeType = picked.mimeType?.toLowerCase();
      final sourceExtension = picked.name.contains('.')
          ? picked.name.split('.').last.toLowerCase()
          : '';
      final extension = switch (mimeType) {
        'image/png' => 'png',
        'image/jpeg' || 'image/jpg' => 'jpg',
        'image/webp' => 'webp',
        _ => const {'png', 'jpg', 'jpeg', 'webp'}.contains(sourceExtension)
            ? sourceExtension
            : null,
      };
      if (extension == null) {
        throw ArgumentError('فرمت تصویر باید PNG، JPG یا WEBP باشد.');
      }
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        throw ArgumentError('حجم تصویر باید کمتر از ۵ مگابایت باشد.');
      }

      final contentType = switch (extension) {
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        _ => 'image/webp',
      };
      final path = '$businessId/${DateTime.now().microsecondsSinceEpoch}.$extension';
      await client.storage.from('service-images').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: false),
          );
      final url = client.storage.from('service-images').getPublicUrl(path);
      if (!mounted) return;

      setState(() {
        _imageUrl.text = url;
        _imageUploadProgress = 1;
      });
      await Future<void>.delayed(const Duration(milliseconds: 220));
      AppToast.show(context, 'تصویر خدمت با موفقیت بارگذاری شد');
    } catch (error) {
      if (mounted) {
        AppToast.showError(context, error, fallback: 'بارگذاری تصویر ممکن نشد');
      }
    } finally {
      _imageUploadProgressTimer?.cancel();
      _imageUploadProgressTimer = null;
      if (mounted) {
        setState(() {
          _uploadingImage = false;
          _imageUploadProgress = 0;
        });
      }
    }
  }

  Widget _buildServiceImageUploader(BuildContext context) {
    final pal = context.pal;
    final imageUrl = _imageUrl.text.trim();
    final hasImage = imageUrl.isNotEmpty;

    Widget preview;
    if (!hasImage) {
      preview = const SizedBox.shrink();
    } else if (imageUrl.startsWith('http')) {
      preview = Image.network(
        imageUrl,
        width: double.infinity,
        height: 156,
        fit: BoxFit.cover,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          final loaded = wasSynchronouslyLoaded || frame != null;
          return AnimatedOpacity(
            opacity: loaded ? 1 : 0,
            duration: const Duration(milliseconds: 480),
            curve: Curves.easeOutCubic,
            child: child,
          );
        },
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    } else {
      preview = Image.asset(
        imageUrl,
        width: double.infinity,
        height: 156,
        fit: BoxFit.cover,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          final loaded = wasSynchronouslyLoaded || frame != null;
          return AnimatedOpacity(
            opacity: loaded ? 1 : 0,
            duration: const Duration(milliseconds: 480),
            curve: Curves.easeOutCubic,
            child: child,
          );
        },
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'تصویر خدمت',
          style: TextStyle(
            color: pal.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _uploadingImage || _saving ? null : _pickAndUploadImage,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              height: 50,
              decoration: BoxDecoration(
                color: pal.surfaceAlt,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: pal.borderStrong),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        begin: 0,
                        end: _uploadingImage ? _imageUploadProgress : 0,
                      ),
                      duration: const Duration(milliseconds: 150),
                      curve: Curves.easeOut,
                      builder: (context, progress, child) {
                        return Align(
                          alignment: Alignment.centerRight,
                          child: FractionallySizedBox(
                            widthFactor: progress,
                            heightFactor: 1,
                            alignment: Alignment.centerRight,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerRight,
                                  end: Alignment.centerLeft,
                                  colors: [
                                    pal.primary,
                                    pal.primaryBright,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _uploadingImage
                                ? Icons.cloud_upload_rounded
                                : Icons.add_photo_alternate_outlined,
                            size: 19,
                            color: _uploadingImage ? Colors.white : pal.textPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _uploadingImage ? 'در حال بارگذاری تصویر...' : 'آپلود تصویر',
                            style: TextStyle(
                              color: _uploadingImage ? Colors.white : pal.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (hasImage) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: double.infinity,
              height: 156,
              child: preview,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _deleteStoredImage(String url) async {
    final client = SupabaseService.client;
    if (client == null) return;
    final uri = Uri.tryParse(url);
    const marker = '/storage/v1/object/public/service-images/';
    if (uri == null || !uri.path.contains(marker)) return;
    final businessId = await SupabaseEmployeeTenantScope(client).businessId;
    final markerIndex = uri.path.indexOf(marker);
    final objectPath = Uri.decodeComponent(uri.path.substring(markerIndex + marker.length));
    if (!objectPath.startsWith('$businessId/')) return;
    await client.storage.from('service-images').remove([objectPath]);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final discountStart = _discountStartsAt.text.trim().isEmpty ? null : DateTime.tryParse(_discountStartsAt.text.trim());
    final discountEnd = _discountEndsAt.text.trim().isEmpty ? null : DateTime.tryParse(_discountEndsAt.text.trim());
    if (discountStart != null && discountEnd != null && discountEnd.isBefore(discountStart)) {
      AppToast.show(context, 'پایان تخفیف نمی‌تواند قبل از شروع آن باشد', success: false);
      return;
    }
    final servicePrice = num.tryParse(FaNum.toLatin(_price.text)) ?? 0;
    final deposit = int.tryParse(FaNum.toLatin(_depositToman.text)) ?? 0;
    if (deposit < 0 || deposit > servicePrice) {
      AppToast.show(context, 'پیش‌پرداخت باید بین صفر و قیمت خدمت باشد.', success: false);
      return;
    }
    if (_receiptRequired && !_receiptUploadEnabled) {
      AppToast.show(context, 'برای اجباری‌کردن رسید، ابتدا ارسال رسید را فعال کنید.', success: false);
      return;
    }
    setState(() => _saving = true);
    final provider = context.read<ServicesProvider>();
    final serviceId = _existing?.id ?? provider.nextId();
    final service = (_existing ?? Service(id: serviceId, title: '', price: 0, durationMinutes: 45)).copyWith(
      title: _title.text.trim(),
      description: _description.text.trim(),
      price: num.tryParse(FaNum.toLatin(_price.text)) ?? 0,
      directCost: _directCost.text.trim().isEmpty ? null : num.tryParse(FaNum.toLatin(_directCost.text)),
      clearDirectCost: _directCost.text.trim().isEmpty,
      imageUrl: _imageUrl.text.trim().isEmpty ? null : _imageUrl.text.trim(),
      clearImageUrl: _imageUrl.text.trim().isEmpty,
      discountPrice: _discountPrice.text.trim().isEmpty ? null : num.tryParse(FaNum.toLatin(_discountPrice.text)),
      clearDiscountPrice: _discountPrice.text.trim().isEmpty,
      discountStartsAt: _discountStartsAt.text.trim().isEmpty ? null : DateTime.tryParse(_discountStartsAt.text.trim()),
      clearDiscountStartsAt: _discountStartsAt.text.trim().isEmpty,
      discountEndsAt: _discountEndsAt.text.trim().isEmpty ? null : DateTime.tryParse(_discountEndsAt.text.trim()),
      clearDiscountEndsAt: _discountEndsAt.text.trim().isEmpty,
      durationMinutes: int.tryParse(FaNum.toLatin(_duration.text)) ?? 45,
      prepMinutes: int.tryParse(FaNum.toLatin(_prep.text)) ?? 0,
      bufferMinutes: int.tryParse(FaNum.toLatin(_buffer.text)) ?? 5,
      maxPerDay: int.tryParse(FaNum.toLatin(_maxPerDay.text)),
      advanceDays: int.tryParse(FaNum.toLatin(_advanceDays.text)) ?? 30,
      category: _category,
      isActive: _isActive,
      requiresConfirmation: _requiresConfirmation,
      onlinePaymentEnabled: _onlinePaymentEnabled,
      cardTransferEnabled: _cardTransferEnabled,
      receiptUploadEnabled: _receiptUploadEnabled,
      receiptRequired: _receiptRequired,
      depositToman: int.tryParse(FaNum.toLatin(_depositToman.text)) ?? 0,
      employeeIds: context.read<AppDatabase>().employees.map((e) => e.id).toList(),
    );
    try {
      if (_existing != null) {
        await provider.update(service);
        final oldImage = _existing!.imageUrl?.trim() ?? '';
        if (oldImage.isNotEmpty && oldImage != (_imageUrl.text.trim())) {
          try {
            await _deleteStoredImage(oldImage);
          } catch (error) {
            debugPrint('[DateTime][ServiceImage] Old image cleanup failed: $error');
          }
        }
      } else {
        await provider.create(service);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        AppToast.showError(context, error, fallback: 'ذخیره تنظیمات خدمت ناموفق بود');
      }
      return;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    AppToast.show(context, _existing != null ? 'خدمت به‌روزرسانی شد' : 'خدمت جدید ثبت شد');
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/services');
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<ServicesProvider>().categories;

    return PageScaffold(
      bottomContentPadding: 176,
      title: widget.serviceId == null ? 'خدمت جدید' : 'ویرایش خدمت',
      subtitle: 'تنظیمات قیمت، زمان و قواعد رزرو',
      icon: Icons.content_cut_rounded,
      showBackButton: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                final basic = AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader(title: 'اطلاعات خدمت'),
                      const SizedBox(height: 14),
                      AppTextField(
                        controller: _title,
                        label: 'عنوان خدمت',
                        hint: 'مثلاً کراتینه و ویتامینه',
                        icon: Icons.content_cut_rounded,
                        validator: (v) => Validators.required(v, label: 'عنوان خدمت'),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _description,
                        label: 'توضیحات',
                        hint: 'توضیح کوتاه درباره خدمت...',
                        maxLines: 3,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: _price,
                              label: 'قیمت (تومان)',
                              hint: '۵۵۰۰۰۰',
                              icon: Icons.sell_outlined,
                              keyboardType: TextInputType.number,
                              numericFa: true,
                              validator: Validators.price,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppDropdown<String>(
                              label: 'دسته‌بندی',
                              items: categories.isEmpty ? const ['عمومی'] : categories,
                              value: categories.contains(_category) ? _category : (categories.isEmpty ? 'عمومی' : categories.first),
                              onChanged: (v) => setState(() => _category = v ?? _category),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildServiceImageUploader(context),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _discountPrice,
                        label: 'قیمت تخفیفی (تومان)',
                        hint: 'اختیاری',
                        icon: Icons.local_offer_outlined,
                        keyboardType: TextInputType.number,
                        numericFa: true,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) return null;
                          final discount = num.tryParse(FaNum.toLatin(value));
                          final price = num.tryParse(FaNum.toLatin(_price.text));
                          if (discount == null || discount < 0 || price == null || discount >= price) {
                            return 'قیمت تخفیفی باید کمتر از قیمت اصلی باشد.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: AppTextField(
                          controller: _discountStartsAt,
                          label: 'شروع تخفیف',
                          hint: 'YYYY-MM-DD',
                          icon: Icons.event_available_outlined,
                          validator: (value) => value != null && value.trim().isNotEmpty && DateTime.tryParse(value.trim()) == null ? 'تاریخ معتبر وارد کنید.' : null,
                        )),
                        const SizedBox(width: 10),
                        Expanded(child: AppTextField(
                          controller: _discountEndsAt,
                          label: 'پایان تخفیف',
                          hint: 'YYYY-MM-DD',
                          icon: Icons.event_busy_outlined,
                          validator: (value) => value != null && value.trim().isNotEmpty && DateTime.tryParse(value.trim()) == null ? 'تاریخ معتبر وارد کنید.' : null,
                        )),
                      ]),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _directCost,
                        label: 'هزینه مستقیم هر بار ارائه (تومان)',
                        hint: 'اختیاری؛ مواد مصرفی و هزینه مستقیم',
                        icon: Icons.sell_outlined,
                        keyboardType: TextInputType.number,
                        numericFa: true,
                        helper: 'خالی بماند یعنی هزینه مستقیم این خدمت ثبت نشده است؛ در گزارش سود تخمینی نمایش داده نمی‌شود.',
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) return null;
                          final amount = num.tryParse(FaNum.toLatin(value));
                          if (amount == null || amount < 0) return 'هزینه باید عددی و صفر یا بیشتر باشد.';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: _duration,
                              label: 'مدت (دقیقه)',
                              icon: Icons.timelapse_rounded,
                              keyboardType: TextInputType.number,
                              numericFa: true,
                              validator: (v) => Validators.positiveInt(v, label: 'مدت', min: 5, max: 480),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppTextField(
                              controller: _prep,
                              label: 'آماده‌سازی (دقیقه)',
                              icon: Icons.hourglass_top_rounded,
                              keyboardType: TextInputType.number,
                              numericFa: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppTextField(
                              controller: _buffer,
                              label: 'استراحت (دقیقه)',
                              icon: Icons.pause_circle_outline_rounded,
                              keyboardType: TextInputType.number,
                              numericFa: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );

                final rules = AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader(title: 'زمان‌بندی و قواعد رزرو'),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: _advanceDays,
                              label: 'حداکثر روز رزرو جلوتر',
                              icon: Icons.date_range_rounded,
                              keyboardType: TextInputType.number,
                              numericFa: true,
                              helper: 'مشتری تا چند روز آینده می‌تواند رزرو کند',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppTextField(
                              controller: _maxPerDay,
                              label: 'حداکثر رزرو روزانه',
                              icon: Icons.filter_9_plus_rounded,
                              keyboardType: TextInputType.number,
                              numericFa: true,
                              helper: 'خالی = بدون محدودیت',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      AppSwitchRow(
                        title: 'خدمت فعال است',
                        description: 'خدمات غیرفعال در صفحه رزرو نمایش داده نمی‌شوند.',
                        value: _isActive,
                        onChanged: (v) => setState(() => _isActive = v),
                        icon: Icons.toggle_on_outlined,
                      ),
                      const SizedBox(height: 18),
                      const SectionHeader(title: 'پرداخت و رسید این خدمت'),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _depositToman,
                        label: 'مبلغ پیش‌پرداخت (تومان)',
                        icon: Icons.payments_outlined,
                        keyboardType: TextInputType.number,
                        numericFa: true,
                        helper: '۰ = بدون پیش‌پرداخت',
                        validator: (v) {
                          final amount = int.tryParse(FaNum.toLatin(v ?? '0')) ?? 0;
                          return amount < 0 ? 'مبلغ پیش‌پرداخت معتبر نیست.' : null;
                        },
                      ),
                      AppSwitchRow(
                        title: 'پرداخت آنلاین',
                        description: 'فعال‌سازی پرداخت آنلاین برای این خدمت (درگاه باید جداگانه متصل باشد).',
                        value: _onlinePaymentEnabled,
                        onChanged: (v) => setState(() => _onlinePaymentEnabled = v),
                        icon: Icons.language_rounded,
                      ),
                      AppSwitchRow(
                        title: 'پرداخت کارت‌به‌کارت',
                        description: 'نمایش اطلاعات کارت مجموعه برای این خدمت.',
                        value: _cardTransferEnabled,
                        onChanged: (v) => setState(() => _cardTransferEnabled = v),
                        icon: Icons.credit_card_rounded,
                      ),
                      AppSwitchRow(
                        title: 'امکان ارسال رسید',
                        description: 'مشتری بتواند تصویر رسید پرداخت را ارسال کند.',
                        value: _receiptUploadEnabled,
                        onChanged: (v) => setState(() {
                          _receiptUploadEnabled = v;
                          if (!v) _receiptRequired = false;
                        }),
                        icon: Icons.receipt_long_rounded,
                      ),
                      AppSwitchRow(
                        title: 'رسید اجباری است',
                        description: 'در صورت فعال بودن، مشتری باید رسید را ارسال کند تا نوبت ثبت شود.',
                        value: _receiptRequired,
                        onChanged: (v) => setState(() {
                          _receiptRequired = _receiptUploadEnabled && v;
                        }),
                        icon: Icons.fact_check_outlined,
                      ),
                      const SizedBox(height: 14),
                      AppSwitchRow(
                        title: 'نیاز به تأیید دستی',
                        description: 'نوبت‌های این خدمت در وضعیت «در انتظار» ثبت می‌شوند.',
                        value: _requiresConfirmation,
                        onChanged: (v) => setState(() => _requiresConfirmation = v),
                        icon: Icons.verified_outlined,
                      ),
                    ],
                  ),
                );

                if (!wide) {
                  return Column(children: [basic, const SizedBox(height: 12), rules]);
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: basic),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: rules),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: SolidButton(label: 'ذخیره خدمت', icon: Icons.check_rounded, loading: _saving, onPressed: _save),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SolidButton(
                    label: 'انصراف',
                    outlined: true,
                    onPressed: () => context.canPop() ? context.pop() : context.go('/services'),
                  ),
                ),
              ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

 

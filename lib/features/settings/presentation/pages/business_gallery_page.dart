import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/repositories/settings_repository.dart';

/// Public gallery images managed by the salon owner and displayed on the booking form.
class BusinessGalleryPage extends StatefulWidget {
  const BusinessGalleryPage({super.key});

  @override
  State<BusinessGalleryPage> createState() => _BusinessGalleryPageState();
}

class _BusinessGalleryPageState extends State<BusinessGalleryPage> {
  final List<String> _paths = [];
  bool _loading = true;
  bool _uploading = false;
  String? _error;

  SettingsRepository get _repository => context.read<SettingsRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final paths = await _repository.fetchBookingFormGallery();
      if (!mounted) return;
      setState(() {
        _paths
          ..clear()
          ..addAll(paths.take(12));
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _extensionFor(XFile file) {
    final mime = file.mimeType?.toLowerCase();
    if (mime == 'image/png') return 'png';
    if (mime == 'image/jpeg' || mime == 'image/jpg') return 'jpg';
    if (mime == 'image/webp') return 'webp';
    final ext = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : '';
    return const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext) ? ext : null;
  }

  Future<void> _pickImages() async {
    if (_uploading || _paths.length >= 12) return;
    try {
      final picked = await ImagePicker().pickMultiImage(
        maxWidth: 1600,
        imageQuality: 84,
      );
      if (picked.isEmpty || !mounted) return;
      setState(() => _uploading = true);
      var added = 0;
      final nextPaths = List<String>.from(_paths);
      for (final file in picked) {
        if (nextPaths.length >= 12) break;
        final extension = _extensionFor(file);
        if (extension == null) {
          AppToast.show(context, 'فقط تصاویر PNG، JPG و WEBP پشتیبانی می‌شوند.', success: false);
          continue;
        }
        final Uint8List bytes = await file.readAsBytes();
        final path = await _repository.uploadGalleryImage(bytes, extension);
        nextPaths.add(path);
        await _repository.saveBookingFormGallery(List<String>.from(nextPaths));
        added++;
      }
      if (mounted && added > 0) {
        setState(() {
          _paths
            ..clear()
            ..addAll(nextPaths);
        });
        AppToast.show(context, '$added تصویر به گالری اضافه شد');
      }
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'بارگذاری تصاویر گالری ناموفق بود');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _remove(String path) async {
    final next = List<String>.from(_paths)..remove(path);
    try {
      await _repository.saveBookingFormGallery(next);
      if (!mounted) return;
      setState(() {
        _paths
          ..clear()
          ..addAll(next);
      });
      try {
        await _repository.deleteGalleryImage(path);
      } catch (_) {
        // The image is no longer referenced by the booking form; an orphaned
        // object can be cleaned up later without breaking the public gallery.
      }
      if (mounted) AppToast.show(context, 'تصویر از گالری حذف شد');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'حذف تصویر ناموفق بود');
    }
  }

  Future<void> _move(int index, int delta) async {
    final target = index + delta;
    if (target < 0 || target >= _paths.length) return;
    final next = List<String>.from(_paths);
    final value = next.removeAt(index);
    next.insert(target, value);
    try {
      await _repository.saveBookingFormGallery(next);
      if (mounted) setState(() {
        _paths
          ..clear()
          ..addAll(next);
      });
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'ذخیره ترتیب تصاویر ناموفق بود');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return PageScaffold(
      title: 'گالری مجموعه',
      subtitle: 'تصاویر این بخش در انتهای فرم رزرو نمایش داده می‌شوند.',
      icon: Icons.photo_library_outlined,
      showBackButton: true,
      bottomContentPadding: 140,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('تصاویر گالری', style: TextStyle(color: pal.textPrimary, fontSize: 14, fontWeight: FontWeight.w800)),
                    ),
                    Text('${_paths.length} از ۱۲', style: TextStyle(color: pal.textMuted, fontSize: 11)),
                  ],
                ),
                const SizedBox(height: 8),
                Text('فرمت مجاز PNG، JPG و WEBP؛ حداکثر حجم هر عکس ۵ مگابایت است.',
                  style: TextStyle(color: pal.textMuted, fontSize: 11, height: 1.6)),
                const SizedBox(height: 12),
                SolidButton(
                  label: _uploading ? 'در حال بارگذاری تصاویر...' : 'افزودن تصاویر',
                  icon: Icons.add_photo_alternate_outlined,
                  loading: _uploading,
                  onPressed: _uploading || _paths.length >= 12 ? null : _pickImages,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          if (_error != null)
            AppCard(child: Column(
              children: [
                Text('دریافت گالری ناموفق بود. $_error', style: TextStyle(color: pal.danger, fontSize: 12)),
                const SizedBox(height: 10),
                SoftButton(label: 'تلاش دوباره', icon: Icons.refresh_rounded, onTap: _load),
              ],
            )),
          if (!_loading && _error == null && _paths.isEmpty)
            AppCard(child: Column(
              children: [
                Icon(Icons.photo_library_outlined, size: 42, color: pal.textMuted),
                const SizedBox(height: 8),
                Text('هنوز تصویری در گالری ثبت نشده است.', style: TextStyle(color: pal.textMuted, fontSize: 12)),
              ],
            )),
          if (!_loading && _paths.isNotEmpty)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'مدیریت و ترتیب نمایش'),
                  const SizedBox(height: 12),
                  for (var index = 0; index < _paths.length; index++) ...[
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            _repository.galleryImageUrl(_paths[index]),
                            width: 76,
                            height: 76,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 76, height: 76, color: pal.surfaceAlt,
                              child: Icon(Icons.broken_image_outlined, color: pal.textMuted),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('تصویر ${index + 1}', style: TextStyle(color: pal.textPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          tooltip: 'انتقال به بالا',
                          onPressed: index == 0 ? null : () => _move(index, -1),
                          icon: const Icon(Icons.arrow_upward_rounded),
                        ),
                        IconButton(
                          tooltip: 'انتقال به پایین',
                          onPressed: index == _paths.length - 1 ? null : () => _move(index, 1),
                          icon: const Icon(Icons.arrow_downward_rounded),
                        ),
                        IconButton(
                          tooltip: 'حذف تصویر',
                          onPressed: _uploading ? null : () => _remove(_paths[index]),
                          icon: Icon(Icons.delete_outline_rounded, color: pal.danger),
                        ),
                      ],
                    ),
                    if (index != _paths.length - 1) Divider(color: pal.border, height: 18),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../data/repositories/supabase_auth_repository.dart';

/// ورود مالک آرایشگاه به سامانه ابری.
///
/// این صفحه فقط زمانی نمایش داده می‌شود که Supabase پیکربندی شده باشد و
/// نشست فعالی وجود نداشته باشد.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<SupabaseAuthRepository>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await auth.signIn(email: _email.text, password: _password.text);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = _authMessage(error));
    } catch (error) {
      if (mounted) setState(() => _error = 'اتصال به سامانه ممکن نشد؛ شبکه را بررسی کنید.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _authMessage(AuthException error) {
    final code = error.statusCode;
    if (code == '400' || error.message.toLowerCase().contains('invalid')) {
      return 'ایمیل یا رمز عبور نادرست است.';
    }
    if (code == '422') return 'ایمیل معتبر نیست یا رمز عبور کوتاه است.';
    if (code == '429') return 'تلاش‌های زیاد؛ کمی بعد دوباره امتحان کنید.';
    return error.message;
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      backgroundColor: pal.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: 'Data',
                            style: TextStyle(
                              fontFamily: 'CatzRegular',
                              fontSize: 34,
                              fontWeight: FontWeight.w400,
                              color: pal.textPrimary,
                            ),
                          ),
                          TextSpan(
                            text: 'Date',
                            style: TextStyle(
                              fontFamily: 'CatzRegular',
                              fontSize: 34,
                              fontWeight: FontWeight.w400,
                              color: pal.primaryBright,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'ورود مالک آرایشگاه',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: pal.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'برای مدیریت نوبت‌ها، مشتریان و امور مالی مجموعه وارد شوید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.7),
                  ),
                  const SizedBox(height: 18),
                  AppCard(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppTextField(
                            controller: _email,
                            label: 'ایمیل',
                            hint: 'owner@example.com',
                            icon: Icons.alternate_email_rounded,
                            keyboardType: TextInputType.emailAddress,
                            validator: (value) {
                              final text = value?.trim() ?? '';
                              if (text.isEmpty || !text.contains('@')) return 'ایمیل معتبر وارد کنید';
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          AppTextField(
                            controller: _password,
                            label: 'رمز عبور',
                            icon: Icons.lock_outline_rounded,
                            obscure: true,
                            validator: (value) =>
                                (value ?? '').length < 6 ? 'رمز عبور حداقل ۶ کاراکتر باشد' : null,
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: pal.danger.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                border: Border.all(color: pal.danger.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                _error!,
                                style: TextStyle(fontSize: 11, color: pal.danger, height: 1.6),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          SolidButton(
                            label: 'ورود به سامانه',
                            icon: Icons.login_rounded,
                            gradient: true,
                            height: 52,
                            loading: _loading,
                            onPressed: _submit,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'حساب مالک توسط مدیر سامانه در Supabase ساخته می‌شود؛ سپس با همین صفحه وارد شوید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, color: pal.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../providers/user_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_text_field.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  bool _hideCurrent = true;
  bool _hideNext = true;
  bool _hideConfirm = true;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await context
        .read<UserProvider>()
        .changePassword(_current.text, _next.text);
    if (!mounted) return;
    if (error == null) {
      final auth = context.read<AuthProvider>();
      try {
        final saved = await auth.rememberedCredentials();
        if (saved != null && saved.password == _current.text) {
          await auth.saveRememberedCredentials(saved.username, _next.text,
              remember: true);
        }
      } catch (_) {
        // Không ảnh hưởng đến kết quả đổi mật khẩu trên máy chủ.
      }
      if (!mounted) return;
    }
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(error ?? 'Đã đổi mật khẩu.'),
      backgroundColor: error == null ? AppColors.secondary : AppColors.error,
    ));
    if (error == null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Thay đổi mật khẩu')),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Bảo vệ tài khoản của bạn',
                  style: AppTypography.headlineSm.copyWith(
                      fontWeight: FontWeight.w600, color: AppColors.onSurface)),
              const SizedBox(height: 6),
              Text(
                  'Nhập mật khẩu hiện tại và chọn mật khẩu mới có ít nhất 8 ký tự.',
                  style: AppTypography.bodyMd
                      .copyWith(color: AppColors.onSurfaceVariant)),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                      color: AppColors.pastelBlush.withValues(alpha: 0.5)),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppTextField(
                        label: 'Mật khẩu hiện tại',
                        controller: _current,
                        hintText: 'Nhập mật khẩu hiện tại',
                        prefixIcon: Icons.lock_outline,
                        obscureText: _hideCurrent,
                        onToggleObscure: () =>
                            setState(() => _hideCurrent = !_hideCurrent),
                        validator: (v) => v == null || v.isEmpty
                            ? 'Nhập mật khẩu hiện tại.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      AppTextField(
                        label: 'Mật khẩu mới',
                        controller: _next,
                        hintText: 'Tối thiểu 8 ký tự',
                        prefixIcon: Icons.lock_outline,
                        obscureText: _hideNext,
                        onToggleObscure: () =>
                            setState(() => _hideNext = !_hideNext),
                        validator: (v) => v == null || v.length < 8
                            ? 'Mật khẩu tối thiểu 8 ký tự.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      AppTextField(
                        label: 'Nhập lại mật khẩu mới',
                        controller: _confirm,
                        hintText: 'Nhập lại mật khẩu mới',
                        prefixIcon: Icons.lock_outline,
                        obscureText: _hideConfirm,
                        onToggleObscure: () =>
                            setState(() => _hideConfirm = !_hideConfirm),
                        validator: (v) => v != _next.text
                            ? 'Mật khẩu nhập lại chưa khớp.'
                            : null,
                      ),
                    ]),
              ),
              const SizedBox(height: 20),
              AppButton(
                  label: _saving ? 'Đang lưu...' : 'Cập nhật mật khẩu',
                  onPressed: _saving ? () {} : _submit),
            ],
          ),
        ),
      );
}

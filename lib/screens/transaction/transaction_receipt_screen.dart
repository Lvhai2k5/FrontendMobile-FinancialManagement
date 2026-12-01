import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../api/receipt_ocr_api.dart';
import '../../config/theme.dart';
import '../../providers/family_provider.dart';
import '../../routes/app_routes.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/inline_picker.dart';
import 'transaction_form_screen.dart';

class TransactionReceiptScreen extends StatefulWidget {
  const TransactionReceiptScreen({super.key, required this.familyId});

  final int? familyId;

  @override
  State<TransactionReceiptScreen> createState() =>
      _TransactionReceiptScreenState();
}

class _TransactionReceiptScreenState extends State<TransactionReceiptScreen> {
  static const _maxBytes = 5 * 1024 * 1024;
  final _picker = ImagePicker();
  final _api = ReceiptOcrApi();
  XFile? _file;
  Uint8List? _preview;
  bool _scanning = false;
  String? _errorMessage;
  int? _selectedFamilyId;

  @override
  void initState() {
    super.initState();
    _selectedFamilyId =
        widget.familyId ?? context.read<FamilyProvider>().selectedFamilyId;
  }

  String _errorFor(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        for (final key in ['message', 'detail', 'error']) {
          final message = data[key];
          if (message is String && message.trim().isNotEmpty) {
            return message.trim();
          }
        }
      }
      switch (error.response?.statusCode) {
        case 401:
          return 'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.';
        case 403:
          return 'Bạn không có quyền ghi giao dịch trong gia đình này.';
        case 404:
          return 'Chưa thể đọc hóa đơn lúc này. Bạn có thể thử lại hoặc nhập giao dịch thủ công.';
        case 413:
          return 'Ảnh quá lớn. Hãy chọn ảnh không vượt quá 5 MiB.';
        case 429:
          return 'Dịch vụ OCR đang quá tải. Hãy thử lại sau.';
        case 502:
        case 503:
          return 'Chưa thể đọc hóa đơn lúc này. Bạn có thể thử lại sau hoặc nhập giao dịch thủ công.';
      }
      if (error.response == null) {
        return 'Không thể kết nối để đọc hóa đơn. Hãy thử lại hoặc nhập giao dịch thủ công.';
      }
      return 'Đã xảy ra lỗi khi đọc hóa đơn. Hãy thử lại hoặc nhập giao dịch thủ công.';
    }
    if (error is FormatException || error is TypeError) {
      return 'Không thể đọc thông tin trên hóa đơn. Hãy thử ảnh khác hoặc nhập giao dịch thủ công.';
    }
    return 'Không thể đọc hóa đơn lúc này. Hãy thử lại hoặc nhập giao dịch thủ công.';
  }

  void _showError(Object error) {
    if (mounted) setState(() => _errorMessage = _errorFor(error));
  }

  void _clearError() {
    if (_errorMessage != null) setState(() => _errorMessage = null);
  }

  Future<void> _choose(ImageSource source) async {
    if (_selectedFamilyId == null) {
      setState(
          () => _errorMessage = 'Hãy chọn gia đình trước khi chọn hóa đơn.');
      return;
    }
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 2000,
        maxHeight: 2000,
      );
      if (!mounted || file == null) return;
      _clearError();
      final extension = file.name.split('.').last.toLowerCase();
      final mime = switch (extension) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => null,
      };
      if (mime == null) {
        setState(() {
          _file = null;
          _preview = null;
        });
        setState(() => _errorMessage = 'Chỉ hỗ trợ ảnh JPEG, PNG hoặc WebP.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxBytes) {
        setState(() {
          _file = null;
          _preview = null;
        });
        setState(() => _errorMessage =
            'Ảnh không được vượt quá 5 MiB. Hãy chọn ảnh nhỏ hơn.');
        return;
      }
      setState(() {
        _file = file;
        _preview = bytes;
      });
    } catch (error) {
      if (!mounted) return;
      if (error is PlatformException) {
        setState(() => _errorMessage =
            'Không thể mở camera/thư viện ảnh. Hãy kiểm tra quyền truy cập.');
      } else {
        _showError(error);
      }
    }
  }

  Future<void> _scan() async {
    final file = _file;
    final bytes = _preview;
    final familyId = _selectedFamilyId;
    if (_scanning) return;
    if (familyId == null ||
        context.read<FamilyProvider>().detail(familyId)?.canWrite != true) {
      setState(() => _errorMessage =
          'Hãy chọn gia đình có quyền Ghi trước khi quét hóa đơn.');
      return;
    }
    if (file == null || bytes == null) {
      setState(() => _errorMessage = 'Hãy chụp hoặc chọn ảnh hóa đơn.');
      return;
    }
    _clearError();
    setState(() => _scanning = true);
    try {
      final extension = file.name.split('.').last.toLowerCase();
      final mime = extension == 'png'
          ? 'image/png'
          : extension == 'webp'
              ? 'image/webp'
              : 'image/jpeg';
      final result = await _api.scan(
        familyId: familyId,
        bytes: bytes,
        fileName: file.name,
        mimeType: mime,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacementNamed(
        AppRoutes.transactionFormPrefilled,
        arguments: TransactionFormArgs(
          familyId: familyId,
          receiptPrefill: result,
          receiptImageBytes: bytes,
        ),
      );
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final familyProvider = context.watch<FamilyProvider>();
    final writableFamilies = familyProvider.families
        .where((family) =>
            familyProvider.detail(family.familyId)?.canWrite == true)
        .toList();
    final familyId =
        writableFamilies.any((family) => family.familyId == _selectedFamilyId)
            ? _selectedFamilyId
            : null;
    final file = _file;
    final preview = _preview;
    final size = preview == null ? null : (preview.length / (1024 * 1024));
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Quét hóa đơn'),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.onSurface,
        elevation: 0,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          children: [
            Text('Tạo giao dịch nhanh hơn',
                style: AppTypography.headlineLgMobile),
            const SizedBox(height: 5),
            Text('Chụp hoặc chọn ảnh hóa đơn để điền thông tin.',
                style: AppTypography.bodyMd
                    .copyWith(color: AppColors.onSurfaceVariant)),
            const SizedBox(height: 18),
            Text('Gia đình', style: AppTypography.titleSm),
            const SizedBox(height: 8),
            if (writableFamilies.isEmpty)
              _ReceiptError(
                message: familyProvider.loading
                    ? 'Đang tải gia đình…'
                    : 'Bạn cần gia đình có quyền Ghi để quét hóa đơn.',
              )
            else
              InlinePicker<int>(
                placeholder: 'Chọn gia đình trước khi quét',
                value: familyId,
                options: {
                  for (final family in writableFamilies)
                    family.familyId: family.name
                },
                prominent: true,
                onChanged: _scanning
                    ? null
                    : (newFamilyId) {
                        if (newFamilyId == familyId) return;
                        setState(() {
                          _selectedFamilyId = newFamilyId;
                          _file = null;
                          _preview = null;
                          _errorMessage = null;
                        });
                      },
              ),
            const SizedBox(height: 18),
            Container(
              height: MediaQuery.sizeOf(context).height * .39,
              constraints: const BoxConstraints(minHeight: 220, maxHeight: 380),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.ctaSecondaryBorder),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x10000000),
                    blurRadius: 20,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: preview == null
                  ? InkWell(
                      onTap: _scanning || familyId == null
                          ? null
                          : () => _choose(ImageSource.gallery),
                      child: const _ReceiptPlaceholder(),
                    )
                  : Stack(
                      children: [
                        Positioned.fill(
                          child: InkWell(
                            onTap: _scanning || familyId == null
                                ? null
                                : () => _choose(ImageSource.gallery),
                            child: Image.memory(preview, fit: BoxFit.contain),
                          ),
                        ),
                        Positioned(
                          right: 10,
                          top: 10,
                          child: IconButton.filledTonal(
                            tooltip: 'Bỏ ảnh',
                            onPressed: _scanning
                                ? null
                                : () => setState(() {
                                      _file = null;
                                      _preview = null;
                                      _errorMessage = null;
                                    }),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 9),
            Center(
              child: Text(
                file == null
                    ? 'JPG, PNG hoặc WebP · Tối đa 5 MiB'
                    : '${file.name} · ${size!.toStringAsFixed(1)} MiB',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySm
                    .copyWith(color: AppColors.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _SourceButton(
                    icon: Icons.photo_camera_outlined,
                    label: 'Chụp ảnh',
                    onPressed: _scanning || familyId == null
                        ? null
                        : () => _choose(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SourceButton(
                    icon: Icons.photo_library_outlined,
                    label: 'Thư viện',
                    onPressed: _scanning || familyId == null
                        ? null
                        : () => _choose(ImageSource.gallery),
                  ),
                ),
              ],
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 14),
              _ReceiptError(message: _errorMessage!),
            ],
            if (_scanning) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(minHeight: 3),
              const SizedBox(height: 8),
              Center(
                child: Text('Đang đọc hóa đơn…',
                    style: AppTypography.bodySm
                        .copyWith(color: AppColors.onSurfaceVariant)),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border:
                Border(top: BorderSide(color: AppColors.ctaSecondaryBorder)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton(
                label: _scanning
                    ? 'Đang nhận diện…'
                    : familyId == null
                        ? 'Chọn gia đình trước'
                        : 'Đọc hóa đơn',
                trailingIcon:
                    _scanning ? null : Icons.document_scanner_outlined,
                backgroundColor: AppColors.primaryContainer,
                onPressed: _scanning ? () {} : _scan,
              ),
              TextButton(
                onPressed: _scanning
                    ? null
                    : () => Navigator.of(context).pushReplacementNamed(
                          AppRoutes.transactionForm,
                          arguments: familyId,
                        ),
                child: const Text('Nhập thủ công'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReceiptPlaceholder extends StatelessWidget {
  const _ReceiptPlaceholder();

  @override
  Widget build(BuildContext context) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: const BoxDecoration(
              color: AppColors.surfaceContainerLow,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.document_scanner_outlined,
                size: 34, color: AppColors.primary),
          ),
          const SizedBox(height: 13),
          Text('Ảnh hóa đơn sẽ hiển thị tại đây', style: AppTypography.titleSm),
          const SizedBox(height: 4),
          Text('Chạm để chọn ảnh từ thư viện',
              style: AppTypography.bodySm
                  .copyWith(color: AppColors.onSurfaceVariant)),
        ],
      );
}

class _SourceButton extends StatelessWidget {
  const _SourceButton(
      {required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          backgroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          side: const BorderSide(color: AppColors.ctaSecondaryBorder),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      );
}

class _ReceiptError extends StatelessWidget {
  const _ReceiptError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.error.withValues(alpha: .2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 20),
            const SizedBox(width: 9),
            Expanded(
              child: Text(message,
                  style: AppTypography.bodySm.copyWith(color: AppColors.error)),
            ),
          ],
        ),
      );
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../models/transaction_model.dart';
import '../../models/receipt_scan_result.dart';
import '../../models/voice_parse_result.dart';
import '../../providers/family_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../routes/app_routes.dart';
import '../family/family_actions.dart' show promptCreateCategory;
import '../../utils/format_currency.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_text_field.dart';
import '../../widgets/common/inline_picker.dart';

/// Tham số route cho form được điền sẵn (từ giọng nói hoặc OCR hóa đơn).
class TransactionFormArgs {
  const TransactionFormArgs(
      {required this.familyId,
      this.prefill,
      this.receiptPrefill,
      this.receiptImageBytes});

  final int? familyId;
  final VoiceParseResult? prefill;
  final ReceiptScanResult? receiptPrefill;
  final Uint8List? receiptImageBytes;
}

/// "Nhập thủ công" — form xác nhận tạo `Transaction` thật; Giọng nói chỉ điền
/// sẵn form này (các kênh khác ở tab Giao dịch chưa có). Danh mục lấy từ gia
/// đình đang chọn; Backend quyết định giao dịch được ghi nhận ngay hay phải
/// chờ Chủ hộ duyệt (vượt ngưỡng cần duyệt).
class TransactionFormScreen extends StatefulWidget {
  const TransactionFormScreen(
      {super.key,
      this.familyId,
      this.prefill,
      this.receiptPrefill,
      this.receiptImageBytes});

  final int? familyId;

  /// Gợi ý từ giọng nói — chỉ điền sẵn, người dùng vẫn phải xem lại và bấm Lưu.
  final VoiceParseResult? prefill;
  final ReceiptScanResult? receiptPrefill;
  final Uint8List? receiptImageBytes;

  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  final _contentController = TextEditingController();
  final _amountController = TextEditingController();
  TransactionType _type = TransactionType.expense;
  int? _familyId;
  int? _categoryId;
  String? _rawData;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _familyId =
        widget.familyId ?? context.read<FamilyProvider>().selectedFamilyId;
    final prefill = widget.prefill;
    if (prefill != null) {
      _type = prefill.type;
      _contentController.text = prefill.content ?? '';
      final amount = prefill.amount;
      if (amount != null) _amountController.text = formatCurrency(amount);
      _categoryId = prefill.categoryId;
    }
    final receipt = widget.receiptPrefill;
    if (receipt != null) {
      _type = TransactionType.expense;
      _contentController.text = receipt.content ?? '';
      if (receipt.amount != null) {
        _amountController.text = formatCurrency(receipt.amount!);
      }
      _categoryId = receipt.categoryId;
      _rawData = receipt.rawData;
    }
  }

  @override
  void dispose() {
    _contentController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _showMessage(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? AppColors.error : AppColors.secondary,
      ),
    );
  }

  Future<void> _showReceiptImage() async {
    final bytes = widget.receiptImageBytes;
    if (bytes == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(20),
        child: SizedBox(
          width: MediaQuery.sizeOf(dialogContext).width * .88,
          height: MediaQuery.sizeOf(dialogContext).height * .78,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5,
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton.filledTonal(
                  tooltip: 'Đóng ảnh',
                  onPressed: () => Navigator.pop(dialogContext),
                  icon: const Icon(Icons.close),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _selectFamily(int? familyId) async {
    if (familyId == null || familyId == _familyId || _saving) return;
    if (widget.receiptPrefill != null) {
      final shouldRescan = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Đổi gia đình?'),
          content: const Text(
              'Kết quả OCR thuộc gia đình hiện tại. Đổi gia đình sẽ xóa kết quả này và yêu cầu quét lại hóa đơn.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Ở lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Đổi và quét lại'),
            ),
          ],
        ),
      );
      if (!mounted || shouldRescan != true) return;
      Navigator.of(context).pushReplacementNamed(
        AppRoutes.transactionReceipt,
        arguments: familyId,
      );
      return;
    }
    setState(() {
      _familyId = familyId;
      _categoryId = null;
    });
  }

  Future<void> _handleSubmit() async {
    final content = _contentController.text.trim();
    final amount = parseCurrencyInput(_amountController.text);
    if (_saving) return;
    if (content.isEmpty ||
        amount == null ||
        !amount.isFinite ||
        amount <= 0 ||
        amount >= 1e12) {
      _showMessage('Vui lòng nhập đầy đủ nội dung và số tiền hợp lệ.',
          error: true);
      return;
    }
    if (_categoryId == null) {
      _showMessage('Vui lòng chọn danh mục.', error: true);
      return;
    }

    final families = context.read<FamilyProvider>();
    final detail = families.detail(_familyId ?? families.selectedFamilyId);
    if (detail == null ||
        !detail.canWrite ||
        !detail.actionCategories.any((c) => c.id == _categoryId && !c.locked)) {
      _showMessage('Bạn cần quyền Ghi và một danh mục đang mở.', error: true);
      return;
    }
    setState(() => _saving = true);
    final notifications = context.read<NotificationProvider>();
    final result =
        await context.read<TransactionProvider>().addManualTransaction(
              financialCategoryId: _categoryId!,
              content: content,
              amount: amount,
              type: _type,
              rawData: _rawData,
            );
    if (!mounted) return;
    if (result.error != null) {
      setState(() => _saving = false);
      _showMessage(result.error!, error: true);
      return;
    }
    if (result.queued) {
      Navigator.of(context).pop();
      _showMessage(
          'Đã lưu trên thiết bị. Bạn có thể theo dõi tại mục Đồng bộ giao dịch.');
      return;
    }
    // Cập nhật số dư, hạn mức và thông báo sau khi máy chủ ghi nhận.
    await families.load();
    await notifications.load();
    if (!mounted) return;
    final pending = result.created?.status == TransactionStatus.pend;
    Navigator.of(context).pop();
    _showMessage(pending
        ? 'Giao dịch vượt hạn mức cần duyệt, đã gửi chờ Chủ hộ.'
        : 'Đã ghi nhận giao dịch.');
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FamilyProvider>();
    final families = widget.receiptPrefill == null
        ? provider.families
        : provider.families
            .where(
                (family) => provider.detail(family.familyId)?.canWrite == true)
            .toList();
    final requestedFamilyId = _familyId ?? provider.selectedFamilyId;
    final familyId = families.any((f) => f.familyId == requestedFamilyId)
        ? requestedFamilyId
        : null;
    final detail = provider.detail(familyId);
    final categories = detail?.actionCategories ?? const [];
    final suggestedCategoryName = widget.receiptPrefill?.suggestedCategoryName;
    final showCategorySuggestion = suggestedCategoryName != null &&
        !categories.any((category) =>
            !category.locked &&
            category.name.trim().toLowerCase() ==
                suggestedCategoryName.trim().toLowerCase());

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.onSurface,
        title: Text(widget.receiptPrefill == null
            ? 'Nhập thủ công'
            : 'Xác nhận giao dịch'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (widget.receiptImageBytes != null) ...[
            Text('Đối chiếu hóa đơn',
                style: AppTypography.titleSm
                    .copyWith(color: AppColors.onSurfaceVariant)),
            const SizedBox(height: 8),
            InkWell(
              onTap: _showReceiptImage,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: 190,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.ctaSecondaryBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.memory(
                  widget.receiptImageBytes!,
                  width: double.infinity,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _showReceiptImage,
                icon: const Icon(Icons.zoom_in, size: 18),
                label: const Text('Phóng to để xem'),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (families.isEmpty)
            _InfoBox(
                'Bạn chưa thuộc gia đình nào. Hãy tạo gia đình hoặc nhập mã mời ở tab Gia đình trước khi ghi giao dịch.')
          else ...[
            Text('Gia đình',
                style: AppTypography.titleSm
                    .copyWith(color: AppColors.onSurfaceVariant)),
            const SizedBox(height: 8),
            InlinePicker<int>(
              placeholder: 'Chọn gia đình',
              value: familyId,
              options: {for (final f in families) f.familyId: f.name},
              onChanged: _saving ? null : _selectFamily,
            ),
            const SizedBox(height: 16),
            if (familyId == null)
              const _InfoBox('Chọn gia đình để xem danh mục.')
            else if (detail?.canWrite != true)
              const _InfoBox('Bạn chưa có quyền Ghi trong gia đình này.')
            else ...[
              Row(
                children: [
                  Expanded(
                    child: _TypeToggle(
                      label: 'Chi tiêu',
                      icon: Icons.arrow_upward,
                      selected: _type == TransactionType.expense,
                      onTap: () =>
                          setState(() => _type = TransactionType.expense),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TypeToggle(
                      label: 'Thu nhập',
                      icon: Icons.arrow_downward,
                      selected: _type == TransactionType.income,
                      onTap: () =>
                          setState(() => _type = TransactionType.income),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Nội dung',
                controller: _contentController,
                hintText: widget.receiptPrefill == null
                    ? 'Ví dụ: Siêu thị WinMart'
                    : 'Tên cửa hàng hoặc nội dung chi',
                prefixIcon: Icons.edit_note,
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Số tiền',
                controller: _amountController,
                hintText: '0',
                prefixIcon: Icons.payments_outlined,
                suffixText: 'đ',
                keyboardType: TextInputType.number,
                inputFormatters: const [CurrencyInputFormatter()],
              ),
              const SizedBox(height: 16),
              Text('Danh mục',
                  style: AppTypography.titleSm
                      .copyWith(color: AppColors.onSurfaceVariant)),
              const SizedBox(height: 8),
              if (categories.isEmpty)
                const _InfoBox(
                    'Gia đình này chưa có danh mục. Bạn có thể tạo danh mục từ gợi ý bên dưới.'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in categories)
                    ChoiceChip(
                      label: Text(c.locked ? '${c.name} (khoá)' : c.name),
                      selected: _categoryId == c.id && !c.locked,
                      onSelected: c.locked
                          ? null
                          : (_) => setState(() => _categoryId = c.id),
                      selectedColor: AppColors.primaryContainer,
                      backgroundColor: AppColors.surfaceContainerLow,
                      labelStyle: AppTypography.labelMd.copyWith(
                          color: _categoryId == c.id
                              ? Colors.white
                              : AppColors.onSurfaceVariant),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                      side: BorderSide.none,
                    ),
                  if (showCategorySuggestion)
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 16),
                      label: Text(suggestedCategoryName!),
                      onPressed: detail?.isOwner != true || familyId == null
                          ? null
                          : () => promptCreateCategory(
                                context,
                                familyId,
                                initialName: suggestedCategoryName,
                                onCreated: (categoryId) {
                                  if (mounted) {
                                    setState(() => _categoryId = categoryId);
                                  }
                                },
                              ),
                      backgroundColor: AppColors.surfaceContainerLow,
                      labelStyle: AppTypography.labelMd
                          .copyWith(color: AppColors.onSurfaceVariant),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                      side: BorderSide.none,
                    ),
                ],
              ),
              if (showCategorySuggestion && detail?.isOwner != true)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Hãy nhờ Chủ hộ tạo danh mục này.',
                    style: AppTypography.bodySm
                        .copyWith(color: AppColors.onSurfaceVariant),
                  ),
                ),
              const SizedBox(height: 24),
              AppButton(
                label: _saving ? 'Đang lưu...' : 'Lưu giao dịch',
                trailingIcon: _saving ? null : Icons.check,
                backgroundColor: AppColors.primaryContainer,
                onPressed: _handleSubmit,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text,
          style:
              AppTypography.bodyMd.copyWith(color: AppColors.onSurfaceVariant)),
    );
  }
}

class _TypeToggle extends StatelessWidget {
  const _TypeToggle(
      {required this.label,
      required this.icon,
      required this.selected,
      required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primaryContainer
              : AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 16,
                color: selected ? Colors.white : AppColors.onSurfaceVariant),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label,
                  style: AppTypography.titleSm.copyWith(
                      color: selected
                          ? Colors.white
                          : AppColors.onSurfaceVariant)),
            ),
          ],
        ),
      ),
    );
  }
}

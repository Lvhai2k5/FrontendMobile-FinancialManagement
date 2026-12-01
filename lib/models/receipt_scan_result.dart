import '../utils/api_error.dart';

/// OCR chỉ là gợi ý điền form; người dùng phải kiểm tra trước khi lưu.
class ReceiptScanResult {
  const ReceiptScanResult({
    this.amount,
    this.content,
    this.categoryId,
    this.categoryName,
    this.suggestedCategoryName,
    required this.rawData,
  });

  final double? amount;
  final String? content;
  final int? categoryId;
  final String? categoryName;
  final String? suggestedCategoryName;
  final String rawData;

  factory ReceiptScanResult.fromJson(Map<String, dynamic> json) =>
      ReceiptScanResult(
        amount: json['amount'] == null ? null : asDouble(json['amount']),
        content: json['content'] as String?,
        categoryId: json['financialCategoryId'] == null
            ? null
            : asInt(json['financialCategoryId']),
        categoryName: json['categoryName'] as String?,
        suggestedCategoryName: json['suggestedCategoryName'] as String?,
        rawData: json['rawData'] as String? ?? '',
      );
}

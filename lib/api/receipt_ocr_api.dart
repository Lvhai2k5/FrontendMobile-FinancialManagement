import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';

import '../models/receipt_scan_result.dart';
import 'api_client.dart';

class ReceiptOcrApi {
  Future<ReceiptScanResult> scan({
    required int familyId,
    required List<int> bytes,
    required String fileName,
    required String mimeType,
  }) async {
    final form = FormData.fromMap({
      'familyId': familyId,
      'receipt': MultipartFile.fromBytes(
        bytes,
        filename: fileName,
        contentType: MediaType.parse(mimeType),
      ),
    });
    final response = await apiClient.post(
      '/vision/scan-receipt',
      data: form,
      options: Options(
        contentType: Headers.multipartFormDataContentType,
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    return ReceiptScanResult.fromJson(response.data as Map<String, dynamic>);
  }
}

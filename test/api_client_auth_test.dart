import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:finance_management/api/api_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream,
      Future<void>? cancelFuture) async {
    return ResponseBody.fromString('{}', 200,
        headers: {Headers.contentTypeHeader: ['application/json']});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('đăng nhập không đọc token từ bộ nhớ bảo mật', () async {
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    var reads = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'read') {
        reads++;
        throw PlatformException(code: 'storage_error');
      }
      return null;
    });
    final previous = apiClient.httpClientAdapter;
    apiClient.httpClientAdapter = _Adapter();
    addTearDown(() {
      apiClient.httpClientAdapter = previous;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final response = await apiClient.post('/auth/login', data: {});
    expect(response.statusCode, 200);
    expect(reads, 0);
  });
}

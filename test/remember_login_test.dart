import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:finance_management/providers/auth_provider.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('lưu, khôi phục và xóa thông tin đăng nhập đã ghi nhớ', () async {
    final auth = AuthProvider();
    expect(await auth.rememberedCredentials(), isNull);
    await auth.saveRememberedCredentials('username', 'password',
        remember: true);
    final restored = await AuthProvider().rememberedCredentials();
    expect(restored?.username, 'username');
    expect(restored?.password, 'password');
    await auth.saveRememberedCredentials('', '', remember: false);
    expect(await auth.rememberedCredentials(), isNull);
  });
}

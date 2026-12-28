import 'dart:async';

import 'package:finance_management/models/notification_model.dart';
import 'package:finance_management/api/notification_api.dart';
import 'package:finance_management/providers/notification_provider.dart';
import 'package:finance_management/screens/notifications/notifications_screen.dart';
import 'package:finance_management/routes/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Notifications extends NotificationProvider {
  @override
  List<NotificationModel> get notifications => const [
        NotificationModel(
          id: 1,
          kind: NotificationKind.thresholdWarning,
          title: 'Cảnh báo hạn mức hũ',
          message: 'Hũ đã chạm ngưỡng cảnh báo.',
          timeLabel: 'Hiện tại',
          familyId: 42,
        ),
      ];

  @override
  Future<void> load() async {}

  @override
  Future<bool> markRead(int id) async => true;
}

class _ManyNotifications extends _Notifications {
  @override
  List<NotificationModel> get notifications => List.generate(
        12,
        (i) => NotificationModel(
          id: i,
          kind: NotificationKind.transactionActivity,
          title: 'Item $i',
          message: 'Message $i',
          timeLabel: '',
        ),
      );
}

class _ReadApi extends NotificationApi {
  int? markedId;
  bool shouldFail = false;
  @override
  Future<List<NotificationModel>> list() async => const [
        NotificationModel(id: 5, kind: NotificationKind.transactionActivity,
            title: 'Giao dịch', message: 'Mua thịt', timeLabel: 'Vừa xong'),
      ];

  @override
  Future<void> markRead(int id) async {
    if (shouldFail) throw Exception('offline');
    markedId = id;
  }
}

class _TransactionNotifications extends _Notifications {
  @override
  List<NotificationModel> get notifications => const [
        NotificationModel(
          id: 2000000000017,
          kind: NotificationKind.transactionActivity,
          title: 'Giao dịch mới',
          message: 'Mua thịt',
          timeLabel: 'Vừa xong',
          familyId: 42,
          transactionId: 17,
        ),
      ];
}

class _SlowReadNotifications extends _TransactionNotifications {
  final Completer<bool> readCompleter = Completer<bool>();

  @override
  Future<bool> markRead(int id) => readCompleter.future;
}

void main() {
  testWidgets('notification pages contain at most ten items', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<NotificationProvider>(
      create: (_) => _ManyNotifications(),
      child: const MaterialApp(home: NotificationsScreen()),
    ));
    expect(find.text('Trang 1/2'), findsOneWidget);
    expect(find.text('Item 0'), findsOneWidget);
    expect(find.text('Item 10'), findsNothing);
    await tester.tap(find.text('Ti\u1ebfp'));
    await tester.pumpAndSettle();
    expect(find.text('Trang 2/2'), findsOneWidget);
    expect(find.text('Item 10'), findsOneWidget);
    expect(find.text('Item 0'), findsNothing);
  });
  test('chỉ đánh dấu đã xem khi backend xác nhận', () async {
    final api = _ReadApi();
    final provider = NotificationProvider(api: api);
    await provider.load();
    expect(provider.notifications.single.read, isFalse);
    api.shouldFail = true;
    expect(await provider.markRead(5), isFalse);
    expect(provider.notifications.single.read, isFalse);
    api.shouldFail = false;
    expect(await provider.markRead(5), isTrue);
    expect(api.markedId, 5);
    expect(provider.notifications.single.read, isTrue);
    provider.dispose();
  });
  test('Đọc thông báo hoạt động gia đình từ backend', () {
    final notification = NotificationModel.fromJson({
      'id': -3,
      'kind': 'FAMILY_ACTIVITY',
      'title': 'Thành viên mới',
      'message': 'Một thành viên đã tham gia gia đình.',
      'timeLabel': 'Vừa xong',
      'familyId': 42,
      'transactionId': 17,
    });
    expect(notification.kind, NotificationKind.familyActivity);
    expect(notification.actionable, isFalse);
    expect(notification.familyId, 42);
    expect(notification.transactionId, 17);
  });

  testWidgets('cảnh báo hạn mức mở đúng chi tiết gia đình', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<NotificationProvider>(
      create: (_) => _Notifications(),
      child: MaterialApp(
        home: const NotificationsScreen(),
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: Text('${settings.name}: ${settings.arguments}'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Cảnh báo hạn mức danh mục'));
    await tester.pumpAndSettle();
    expect(find.text('${AppRoutes.familyDetail}: 42'), findsOneWidget);
  });

  testWidgets('thông báo giao dịch mở đúng giao dịch', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<NotificationProvider>(
      create: (_) => _TransactionNotifications(),
      child: MaterialApp(
        home: const NotificationsScreen(),
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: Text('${settings.name}: ${settings.arguments}'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Giao dịch mới'));
    await tester.pumpAndSettle();
    expect(find.text('${AppRoutes.transactionDetail}: 17'), findsOneWidget);
  });

  testWidgets('mở chi tiết ngay cả khi đánh dấu đã xem còn đang chờ',
      (tester) async {
    final provider = _SlowReadNotifications();
    await tester.pumpWidget(ChangeNotifierProvider<NotificationProvider>.value(
      value: provider,
      child: MaterialApp(
        home: const NotificationsScreen(),
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          builder: (_) => Scaffold(body: Text('${settings.name}: ${settings.arguments}')),
        ),
      ),
    ));
    expect(find.text('Chưa xem'), findsNothing);
    await tester.tap(find.text('Giao dịch mới'));
    await tester.pumpAndSettle();
    expect(provider.readCompleter.isCompleted, isFalse);
    expect(find.text('${AppRoutes.transactionDetail}: 17'), findsOneWidget);
    provider.readCompleter.complete(true);
    await tester.pump();
    provider.dispose();
  });

  testWidgets('Có thể đổi bộ lọc thông báo khi mục Giao dịch rỗng',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<NotificationProvider>(
        create: (_) => _Notifications(),
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );

    final all = find.widgetWithText(ChoiceChip, 'Tất cả (1)');
    final transactions = find.widgetWithText(ChoiceChip, 'Giao dịch (0)');
    final thresholds = find.widgetWithText(ChoiceChip, 'Hạn mức (1)');
    final warning = find.text('Cảnh báo hạn mức danh mục');
    final empty = find.text('Không có thông báo mới.');
    expect(warning, findsOneWidget);

    await tester.tap(transactions);
    await tester.pumpAndSettle();

    expect(all, findsOneWidget);
    expect(tester.widget<ChoiceChip>(transactions).selected, isTrue);
    expect(thresholds, findsOneWidget);
    expect(empty, findsOneWidget);
    expect(warning, findsNothing);

    await tester.tap(thresholds);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(thresholds).selected, isTrue);
    expect(warning, findsOneWidget);
    expect(empty, findsNothing);

    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(all).selected, isTrue);
    expect(warning, findsOneWidget);
  });
}

import 'package:flutter/foundation.dart';

import '../api/notification_api.dart';
import '../api/transaction_api.dart';
import '../models/notification_model.dart';
import '../utils/api_error.dart';

/// Thông báo (giao dịch cần duyệt, cảnh báo hạn mức) lấy từ Backend.
class NotificationProvider with ChangeNotifier {
  NotificationProvider({NotificationApi? api, TransactionApi? transactionApi})
      : _api = api ?? NotificationApi(),
        _transactionApi = transactionApi ?? TransactionApi();

  final NotificationApi _api;
  final TransactionApi _transactionApi;
  final List<NotificationModel> _notifications = [];
  final Set<int> _confirmedRead = {};

  int _loadVersion = 0;
  int _sessionVersion = 0;
  bool loading = false;
  String? error;

  List<NotificationModel> get notifications =>
      List.unmodifiable(_notifications);

  Future<bool> markRead(int id) async {
    final version = _sessionVersion;
    try {
      await _api.markRead(id);
      if (version != _sessionVersion) return true;
      _confirmedRead.add(id);
      final index = _notifications.indexWhere((n) => n.id == id);
      if (index >= 0) {
        _notifications[index] = _notifications[index].asRead();
        notifyListeners();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> load() async {
    final version = ++_loadVersion;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final items = await _api.list();
      if (version != _loadVersion) return;
      _notifications
        ..clear()
        ..addAll(items.map((n) => _confirmedRead.contains(n.id) ? n.asRead() : n));
    } catch (e) {
      if (version == _loadVersion) error = apiErrorMessage(e);
    } finally {
      if (version == _loadVersion) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Chủ hộ duyệt/từ chối giao dịch từ thông báo (`id` = transactionId).
  /// Trả `null` nếu thành công, ngược lại là message lỗi.
  Future<String?> respondToApproval(int id, {required bool approved}) async {
    try {
      if (approved) {
        await _transactionApi.approve(id);
      } else {
        await _transactionApi.reject(id);
      }
      await load();
      return null;
    } catch (e) {
      return apiErrorMessage(e);
    }
  }

  void clear() {
    _loadVersion++;
    _sessionVersion++;
    loading = false;
    error = null;
    _notifications.clear();
    _confirmedRead.clear();
    notifyListeners();
  }
}

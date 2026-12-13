import 'package:flutter/material.dart';

import '../utils/api_error.dart';

/// Loại thông báo hiển thị trên màn "Thông báo" — quyết định icon/màu, không
/// phải enum nghiệp vụ trên diagram.
enum NotificationKind { approvalRequest, transactionActivity, thresholdWarning, familyActivity, syncSuccess }

extension NotificationKindVisual on NotificationKind {
  IconData get icon => switch (this) {
        NotificationKind.approvalRequest => Icons.hourglass_top,
        NotificationKind.transactionActivity => Icons.receipt_long_outlined,
        NotificationKind.thresholdWarning => Icons.pie_chart_outline,
        NotificationKind.familyActivity => Icons.group_outlined,
        NotificationKind.syncSuccess => Icons.sync_alt,
      };
}

/// 1 thông báo trong danh sách — có thể yêu cầu hành động duyệt/từ chối
/// (dành cho Chủ hộ khi giao dịch vượt `Threshold(Approve)`).
class NotificationModel {
  const NotificationModel({
    required this.id,
    required this.kind,
    required this.title,
    required this.message,
    required this.timeLabel,
    this.actionable = false,
    this.familyId,
    this.transactionId,
    this.read = false,
  });

  final int id;
  final NotificationKind kind;
  final String title;
  final String message;
  final String timeLabel;
  final bool actionable;
  final int? familyId;
  final int? transactionId;
  final bool read;

  NotificationModel asRead() => NotificationModel(
        id: id, kind: kind, title: title, message: message,
        timeLabel: timeLabel, actionable: actionable, familyId: familyId,
        transactionId: transactionId, read: true,
      );

  factory NotificationModel.fromJson(Map<String, dynamic> json) =>
      NotificationModel(
        id: asInt(json['id']),
        kind: switch (json['kind']) {
          'APPROVAL_REQUEST' => NotificationKind.approvalRequest,
          'TRANSACTION_ACTIVITY' => NotificationKind.transactionActivity,
          'THRESHOLD_WARNING' => NotificationKind.thresholdWarning,
          'FAMILY_ACTIVITY' => NotificationKind.familyActivity,
          _ => NotificationKind.syncSuccess,
        },
        title: json['title'] as String? ?? '',
        message: json['message'] as String? ?? '',
        timeLabel: json['timeLabel'] as String? ?? '',
        actionable: json['actionable'] == true,
        familyId: json['familyId'] == null ? null : asInt(json['familyId']),
        transactionId:
            json['transactionId'] == null ? null : asInt(json['transactionId']),
        read: json['read'] == true,
      );
}

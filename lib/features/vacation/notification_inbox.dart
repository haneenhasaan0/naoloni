import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';

/// إشعار واحد محفوظ في صندوق الإشعارات (يوم واحد من آخر يومين (9 و10) في الإجازة).
class InboxItem {
  InboxItem({
    required this.id,
    required this.day,
    required this.vacationStart,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
    this.kind = kindVacation,
  });

  static const kindVacation = 'vacation';
  static const kindRfr = 'rfr'; // بلاغ عربية اتقفل No Problem
  static const kindHr = 'hr'; // إعلان من شؤون العاملين

  final String kind;
  final String id; // بداية الإجازة + رقم اليوم: مفيش تكرار لنفس اليوم
  final int day; // رقم اليوم في الإجازة (8 أو 9 أو 10)
  final DateTime vacationStart;
  final String title;
  final String body;
  final DateTime createdAt;
  bool read;

  Map<String, dynamic> toJson() => {
        'id': id,
        'day': day,
        'vacationStart': vacationStart.toIso8601String(),
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        'read': read,
        'kind': kind,
      };

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
        id: j['id'] as String,
        day: j['day'] as int,
        vacationStart: DateTime.parse(j['vacationStart'] as String),
        title: j['title'] as String,
        body: j['body'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        read: j['read'] as bool? ?? false,
        kind: j['kind'] as String? ?? kindVacation,
      );
}

/// صندوق الإشعارات المحفوظ على الموبايل (لكل سواق صندوقه حسب رقم الموظف).
class NotificationInbox {
  static const _maxItems = 30;

  /// مدة بقاء الإشعار عند السواق: بعد شهر (30 يوم) بيتمسح لوحده.
  static const retention = Duration(days: 30);

  /// عدد الإشعارات غير المقروءة (للبادچ على زرار الجرس).
  static final ValueNotifier<int> unread = ValueNotifier(0);

  static String _key(String employeeNo) => 'kInbox_${employeeNo.trim()}';

  static List<InboxItem> load(String employeeNo) {
    final raw = SharedPref.getString(_key(employeeNo));
    if (raw == null || raw.isEmpty) return [];
    try {
      final all = (jsonDecode(raw) as List)
          .map((e) => InboxItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      // الإشعارات الأقدم من شهر بتتمسح من عند السواق (وبتتشال من المخزّن كمان)
      final cutoff = DateTime.now().subtract(retention);
      final items = all.where((e) => e.createdAt.isAfter(cutoff)).toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt)); // الأحدث الأول
      if (items.length != all.length) unawaited(_save(employeeNo, items));
      return items;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(String employeeNo, List<InboxItem> items) async {
    final trimmed = items.take(_maxItems).toList();
    await SharedPref.setString(
      _key(employeeNo),
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
    unread.value = trimmed.where((e) => !e.read).length;
  }

  /// بتحدّث عدّاد غير المقروء من المخزّن.
  static void refresh(String employeeNo) {
    unread.value = load(employeeNo).where((e) => !e.read).length;
  }

  /// بتضيف الإشعار لو مضافش قبل كده (بنفس الـ id).
  static Future<void> addIfAbsent(String employeeNo, InboxItem item) async {
    final items = load(employeeNo);
    if (items.any((e) => e.id == item.id)) return;
    await _save(employeeNo, [item, ...items]);
  }

  static Future<void> markAllRead(String employeeNo) async {
    final items = load(employeeNo);
    if (items.every((e) => e.read)) return;
    for (final e in items) {
      e.read = true;
    }
    await _save(employeeNo, items);
  }
}

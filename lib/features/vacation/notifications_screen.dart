import 'package:flutter/material.dart';
import 'package:qr_code/core/app_colors/app_colors.dart';
import 'package:qr_code/core/app_styles/app_styles.dart';
import 'package:qr_code/features/notofication_service/push_service.dart' show RfrState;
import 'package:qr_code/features/vacation/notification_inbox.dart';
import 'package:qr_code/features/vacation/vacation_reminder_service.dart';

/// شاشة الإشعارات: تفاصيل تذكيرات الإجازة (آخر يومين: اليوم 9 و10).
/// الألوان من الـ Theme الحالي (فاتح/داكن) من غير ألوان ثابتة للخلفية والنص.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.employeeNo});

  final String employeeNo;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final List<InboxItem> items;
  late final Set<String> newIds;

  /// فلتر العرض: 0 الكل، 1 الإجازة، 2 البلاغات
  int _filter = 0;

  static const _total = VacationReminderService.vacationDays;

  @override
  void initState() {
    super.initState();
    items = NotificationInbox.load(widget.employeeNo);
    newIds = {for (final e in items) if (!e.read) e.id};
    // فتح الشاشة = قراءة الإشعارات، فالبادچ على الجرس يختفي
    NotificationInbox.markAllRead(widget.employeeNo);
  }

  // اليوم 9 برتقالي، 10 أحمر: نفس ألوان الإشعار اللي بينزل من فوق
  static Color _dayColor(int day) => VacationReminderService.dayColor(day);

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static bool _isToday(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  /// الإجازة خلصت (عدّى اليوم الأخير منها).
  static bool _ended(InboxItem item) =>
      VacationReminderService.dayNumber(item.vacationStart, DateTime.now()) > _total;

  /// نص الإشعار: لو الإجازة خلصت منكتبش "النهارده آخر يوم" (النص المحفوظ قديم).
  static String _bodyText(InboxItem item) {
    if (!_ended(item)) return item.body;
    final s = item.vacationStart;
    final back = DateTime(s.year, s.month, s.day + _total);
    return 'إجازتك خلصت، ورجعت الشغل يوم ${_date(back)}';
  }

  static String _remainingText(InboxItem item) {
    // الإجازة خلصت (عدّى اليوم الأخير): مفيش "باقي يوم"
    if (_ended(item)) return 'إجازتك خلصت';
    final left = _total - item.day;
    if (left <= 0) return 'إجازتك خلصت';
    return left == 1 ? 'فاضلك يوم واحد' : 'قدامك يومين';
  }

  /// ظهور تدريجي: كل عنصر يطلع بعد اللي قبله (زي كروت الشاشة الرئيسية).
  Widget _animated(int i, Widget child) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 350 + i * 120),
        curve: Curves.easeOutCubic,
        builder: (_, v, c) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: c),
        ),
        child: child,
      );

  // ───────────── البانر العلوي: حالة الإجازة النهارده ─────────────
  Widget _banner(InboxItem latest) {
    final color = _dayColor(latest.day);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.purpleColor, const Color(0xFF4C1D95)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleColor.withValues(alpha: 0.4),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.beach_access_rounded, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('إجازتك قربت تخلص', style: AppStyles.bold),
                    const SizedBox(height: 2),
                    Text(
                      'النهارده اليوم ${latest.day} من $_total',
                      style: AppStyles.semiBold.copyWith(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _remainingText(latest),
                  style: AppStyles.semiBold.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // شريط التقدّم: 10 خانات، آخر يومين (9 و10) بيتلوّنوا
          Row(
            children: [
              for (var i = 1; i <= _total; i++)
                Expanded(
                  child: Container(
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: i > latest.day
                          ? Colors.white.withValues(alpha: 0.22)
                          : (i >= VacationReminderService.firstReminderDay ? _dayColor(i) : Colors.white),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('1', style: AppStyles.semiBold.copyWith(color: Colors.white60, fontSize: 11)),
              Text('$_total', style: AppStyles.semiBold.copyWith(color: Colors.white60, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  // ───────────── كارت إشعار يوم واحد ─────────────
  Widget _infoTile(BuildContext context, IconData icon, String label, String value, Color color) {
    final textColor = Theme.of(context).textTheme.bodyMedium?.color;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 11, color: AppColors.borderColor)),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textColor),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────── كارت بلاغ عربية اتقفل No Problem ─────────────
  Widget _rfrCard(BuildContext context, InboxItem item) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.bodyMedium?.color;
    // إشعارات حالة الـ RFR (Opened / Active / Closed) بتاخد لون وأيقونة الحالة
    final isHr = item.kind == InboxItem.kindHr;
    final state = isHr ? null : RfrState.find(item.body);
    final accent = isHr
        ? const Color(0xFFF97316)
        : state?.color ?? AppColors.greennColor;
    final icon = isHr ? Icons.campaign_rounded : switch (state?.key) {
      'opened' => Icons.report_problem_outlined,
      'active' => Icons.build_circle_outlined,
      'closed' => Icons.check_circle_outline,
      _ => Icons.build_circle_outlined,
    };
    final isNew = newIds.contains(item.id);
    final d = item.createdAt;
    final when = '${_date(d)}  ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

    return Material(
      color: theme.focusColor,
      elevation: 4,
      shadowColor: accent.withValues(alpha: 0.35),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: accent.withValues(alpha: 0.5), width: 1.2),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                        border: Border.all(color: accent, width: 1.5),
                      ),
                      child: Icon(icon, color: accent),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: textColor),
                          ),
                          const SizedBox(height: 6),
                          Text(item.body, style: TextStyle(color: textColor, height: 1.5)),
                          const SizedBox(height: 6),
                          Text(when, style: TextStyle(fontSize: 11, color: AppColors.borderColor)),
                        ],
                      ),
                    ),
                    if (isNew)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'جديد',
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, InboxItem item) {
    if (item.kind == InboxItem.kindRfr || item.kind == InboxItem.kindHr) {
      return _rfrCard(context, item);
    }
    final theme = Theme.of(context);
    final textColor = theme.textTheme.bodyMedium?.color;
    final accent = _dayColor(item.day);
    final start = item.vacationStart;
    final last = DateTime(start.year, start.month, start.day + _total - 1);
    final back = DateTime(start.year, start.month, start.day + _total);
    final isNew = newIds.contains(item.id);

    return Material(
      color: theme.focusColor,
      elevation: 4,
      shadowColor: accent.withValues(alpha: 0.35),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: accent.withValues(alpha: 0.5), width: 1.2),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: accent), // شريط اللون على الجنب
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                            border: Border.all(color: accent, width: 1.5),
                          ),
                          child: Text(
                            '${item.day}',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: accent),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'اليوم ${item.day} من $_total',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: textColor),
                              ),
                              Text(
                                _remainingText(item),
                                style: TextStyle(fontSize: 12, color: accent, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        if (isNew)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'جديد',
                              style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(_bodyText(item), style: TextStyle(color: textColor, height: 1.5)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _infoTile(context, Icons.flight_takeoff_rounded, 'البداية', _date(start), AppColors.greennColor),
                        const SizedBox(width: 8),
                        _infoTile(context, Icons.event_available_rounded, 'آخر يوم', _date(last), accent),
                        const SizedBox(width: 8),
                        _infoTile(context, Icons.work_outline_rounded, 'الرجوع', _date(back), AppColors.purpleColor),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.purpleColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.notifications_off_outlined, size: 56, color: AppColors.purpleColor),
              ),
              const SizedBox(height: 16),
              Text('مفيش إشعارات', style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 6),
              Text(
                'هيظهر لك هنا تذكير الإجازة (آخر يومين) وتحديثات بلاغات عربيتك',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.borderColor),
              ),
            ],
          ),
        ),
      );

  // ───────────── ملخّص + فلاتر + تجميع بالأيام ─────────────
  String _dayLabel(DateTime d) {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'أمس';
    return _date(d);
  }

  Widget _summary(BuildContext context, int vacations, int rfrs) {
    return Row(
      children: [
        _infoTile(context, Icons.beach_access_rounded, 'الإجازة', '$vacations', AppColors.purpleColor),
        const SizedBox(width: 8),
        _infoTile(context, Icons.build_circle_outlined, 'البلاغات', '$rfrs', AppColors.greennColor),
        const SizedBox(width: 8),
        _infoTile(context, Icons.mark_email_unread_outlined, 'جديد', '${newIds.length}', const Color(0xFFEF4444)),
      ],
    );
  }

  Widget _filters(int all, int vacations, int rfrs, int hrs) {
    Widget chip(int value, String label, int count) => ChoiceChip(
          label: Text('$label ($count)'),
          selected: _filter == value,
          selectedColor: AppColors.purpleColor.withValues(alpha: 0.25),
          onSelected: (_) => setState(() => _filter = value),
        );
    return Wrap(
      spacing: 8,
      children: [
        chip(0, 'الكل', all),
        chip(1, 'الإجازة', vacations),
        chip(2, 'البلاغات', rfrs),
        chip(3, 'شؤون العاملين', hrs),
      ],
    );
  }

  Widget _groupHeader(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 10),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final vacationItems =
        items.where((e) => e.kind == InboxItem.kindVacation).toList();
    final rfrItems = items.where((e) => e.kind == InboxItem.kindRfr).toList();
    final hrItems = items.where((e) => e.kind == InboxItem.kindHr).toList();
    final latest = vacationItems.isEmpty ? null : vacationItems.first;
    final showBanner =
        latest != null && _isToday(latest.createdAt) && _filter != 2;
    final shown = _filter == 1
        ? vacationItems
        : _filter == 2
            ? rfrItems
            : _filter == 3
                ? hrItems
                : items;

    // الإشعارات مجمّعة بالأيام (الأحدث أولًا)
    final body = <Widget>[];
    String? lastLabel;
    var i = 1;
    for (final item in shown) {
      final label = _dayLabel(item.createdAt);
      if (label != lastLabel) {
        body.add(_groupHeader(context, label));
        lastLabel = label;
      }
      body
        ..add(_animated(i++, _card(context, item)))
        ..add(const SizedBox(height: 12));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: items.isEmpty
          ? _empty()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (showBanner) _animated(0, _banner(latest)),
                if (showBanner) const SizedBox(height: 18),
                _summary(context, vacationItems.length, rfrItems.length),
                const SizedBox(height: 14),
                _filters(items.length, vacationItems.length, rfrItems.length, hrItems.length),
                const SizedBox(height: 14),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text('مفيش إشعارات في القسم ده',
                          style: TextStyle(color: AppColors.borderColor)),
                    ),
                  )
                else
                  ...body,
              ],
            ),
    );
  }
}

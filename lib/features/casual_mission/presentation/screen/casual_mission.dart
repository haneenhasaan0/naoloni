import 'dart:async';
import 'dart:developer' show log;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:qr_code/features/casual_mission/data/model/casual_mission_request.dart';
import '../../../../core/app_styles/app_styles.dart';
import '../../../../core/widget/egp_icon.dart';
import '../../../../core/widget/snack_bar.dart';
import '../../data/repo/casual_mission_repo.dart';
import '../../data/model/mission.dart';
import '../../data/model/open_mission.dart';
import '../../data/model/vehicle_list_reponse.dart' show CasualMissionType;
import '../../data/repo/get_vehicle_list_repo.dart';
import '../../data/repo/vehicle_plates_repo.dart';
import '../cubit/casual_mission/casual_mission_cubit.dart';
import '../widget/mission_card.dart';
import '../widget/missions_bottom_bar.dart';

class MissionsScreen extends StatefulWidget {
  const MissionsScreen({super.key,required this.code});
  final String code;
  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> with WidgetsBindingObserver {
  /// كل قد إيه نشيّك إن المأمورية المفتوحة لسه موجودة في الـ FMS.
  static const _syncEvery = Duration(seconds: 30);
  Timer? _syncTimer;
  bool _syncing = false;

  var missions = [Mission()];
  var _details = TextEditingController();
  CasualMissionItem? _item;

  /// المأمورية المفتوحة (اتسجلت بدايتها ولسه ماخلصتش) - محفوظة على الموبايل.
  late OpenMission? _open = OpenMission.load(widget.code);

  VehicleLists _lists = (tipper: <VehicleOption>[], flatbed: <VehicleOption>[]);

  /// عربيات قطاع المأمورية المفتوحة (القطاع 1 tipper، غيره flatbed، زي الـ FMS).
  List<VehicleOption> get _plates =>
      VehiclePlatesRepo.forSector(_lists, _open?.sectorId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPlates();
    _syncWithFms();
    _syncTimer = Timer.periodic(_syncEvery, (_) => _syncWithFms());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // رجعت للتطبيق (مثلًا بعد ما مسحتها من الـ FMS): نشيّك تاني
    if (state == AppLifecycleState.resumed) _syncWithFms();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  List<CasualMissionType> _types = []; // أنواع المهام (لعرضها وتعديلها)

  Future<void> _loadPlates() async {
    final list = await VehiclePlatesRepo.getLists();
    if (mounted) setState(() => _lists = list);
    final res = await GetVehicleListRepo.getVehicleList();
    final types = res?.data.firstOrNull?.casualMissionType ?? [];
    if (mounted) setState(() => _types = types);
  }

  CasualMissionType? _typeOf(int? id) =>
      _types.where((t) => t.id == id).firstOrNull;

  String? _plateOf(int? vehicleId) =>
      _plates.where((v) => v.id == vehicleId).firstOrNull?.plate;

  bool _deleting = false;

  /// لو المأمورية المفتوحة اتمسحت من الـ FMS، نمسحها من الموبايل كمان.
  /// لو معرفناش نتأكد (مفيش نت مثلًا) بنسيبها زي ما هي.
  /// الـ FMS هو المرجع: بنجيب مأموريات السواق منه ونقارن بيوم بداية المأمورية.
  ///  - المأمورية اللي على الموبايل مش موجودة في يوم بدايتها في الـ FMS -> اتمسحت.
  ///  - موجودة وأيامها اتسجلت (Days > 1) -> اتقفلت من الـ FMS.
  ///  - موجودة ولسه مفتوحة -> بنحفظ الـ Id بتاعها لو مكانش محفوظ.
  ///  - مفيش مأمورية على الموبايل وفي الـ FMS مأمورية مفتوحة (Days = 0) للسواق
  ///    -> بنعرضها في التطبيق.
  /// لو الطلب فشل (مفيش نت مثلًا) مابنغيّرش حاجة.
  Future<void> _syncWithFms() async {
    if (_syncing || _deleting) return;
    final open = _open;
    _syncing = true;
    List<Map>? rows;
    try {
      rows = await CasualMissionRepo.driverMissions(widget.code, open?.driverId);
    } finally {
      _syncing = false;
    }
    if (rows == null || !mounted || !identical(_open, open)) return;

    if (open == null) {
      final openRows = rows
          .where((r) =>
              CasualMissionRepo.rowDays(r) <= CasualMissionRepo.openDays &&
              CasualMissionRepo.rowDate(r) != null &&
              CasualMissionRepo.rowId(r) != null)
          .toList()
        ..sort((a, b) => CasualMissionRepo.rowDate(b)!.compareTo(CasualMissionRepo.rowDate(a)!));
      final r = openRows.firstOrNull;
      if (r == null) return;
      final restored = OpenMission(
        missionId: CasualMissionRepo.rowId(r),
        driverId: CasualMissionRepo.rowDriverId(r),
        sectorId: CasualMissionRepo.rowSectorId(r),
        vehicleId: CasualMissionRepo.rowVehicleId(r),
        typeId: CasualMissionRepo.rowTypeId(r),
        notes: '${r['notes'] ?? ''}'.trim(),
        wage: CasualMissionRepo.rowValue(r),
        start: CasualMissionRepo.rowDate(r)!,
      );
      await restored.save(widget.code);
      if (!mounted || _open != null) return;
      setState(() => _open = restored);
      showToast(context, 'السواق عنده مأمورية مفتوحة على النظام، اتعرضت هنا', StateType.success);
      return;
    }

    final startDay = DateTime(open.start.year, open.start.month, open.start.day);
    final id = open.missionId;
    final match = rows.where((r) {
      if (id != null) return CasualMissionRepo.rowId(r) == id;
      // مأمورية قديمة من غير Id: نفس يوم البداية ونفس العربية
      return CasualMissionRepo.rowDate(r) == startDay &&
          (open.vehicleId == null || CasualMissionRepo.rowVehicleId(r) == open.vehicleId);
    }).firstOrNull;
    log('SYNC open=$id start=$startDay rows=${rows.length} match=${match == null ? null : CasualMissionRepo.rowId(match)} days=${match == null ? null : CasualMissionRepo.rowDays(match)}');

    if (match == null) {
      await _onEnded(); // اتمسحت من النظام: بنمسحها من التطبيق بهدوء
      return;
    }
    if (CasualMissionRepo.rowDays(match) > 1) {
      await _onEnded();
      if (mounted) {
        showToast(context, 'المأمورية اتقفلت من النظام، فاتقفلت في التطبيق كمان', StateType.success);
      }
      return;
    }
    if (id == null) {
      final withId = OpenMission(
        missionId: CasualMissionRepo.rowId(match),
        driverId: open.driverId,
        sectorId: open.sectorId ?? CasualMissionRepo.rowSectorId(match),
        vehicleId: open.vehicleId,
        typeId: open.typeId,
        notes: open.notes,
        wage: open.wage,
        start: open.start,
      );
      await withId.save(widget.code);
      if (mounted && identical(_open, open)) setState(() => _open = withId);
    }
  }

  /// مسح المأمورية المفتوحة من الـ FMS (Driver/DeleteCasualMission) ومن الموبايل.
  Future<void> _discard() async {
    final open = _open;
    if (open == null || _deleting) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مسح المأمورية'),
        content: Text(open.missionId == null
            ? 'متأكد إنك عايز تمسح المأمورية المفتوحة؟\n'
                'مالهاش رقم على النظام، فهتتمسح من الموبايل بس.'
            : 'متأكد إنك عايز تمسح المأمورية المفتوحة؟\n'
                'هتتمسح من النظام ومن الموبايل.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('مسح', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final id = open.missionId;
    if (id != null) {
      setState(() => _deleting = true);
      final deleted = await CasualMissionRepo.deleteCasualMission(id);
      if (!mounted) return;
      setState(() => _deleting = false);
      if (deleted != true) {
        // ممكن تكون اتمسحت من الـ FMS قبل كده: نتأكد قبل ما نقول إنها فشلت
        final exists = await CasualMissionRepo.missionExists(id, open.start, open.sectorId ?? 1);
        if (!mounted) return;
        if (exists != false) {
          showToast(context, 'المأمورية ماتمسحتش من النظام، جرّب تاني', StateType.error);
          return;
        }
      }
    }
    await _onEnded();
    if (mounted) showToast(context, 'تم مسح المأمورية', StateType.success);
  }

  /// تعديل العربية والتفاصيل للمأمورية المفتوحة (بتتبعت مع الإنهاء).
  Future<void> _edit(OpenMission open) async {
    int? vehicleId = open.vehicleId;
    int? typeId = open.typeId;
    num wage = open.wage;
    DateTime start = open.start;
    final notes = TextEditingController(text: open.notes);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Text('تعديل المأمورية',
                  style: AppStyles.bold.copyWith(
                      fontSize: 16, color: const Color(0xFF2563EB))),
              DropdownButtonFormField<int>(
                initialValue: _plates.any((v) => v.id == vehicleId) ? vehicleId : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'رقم العربية',
                  prefixIcon: Icon(Icons.directions_car),
                  border: OutlineInputBorder(),
                ),
                items: _plates
                    .map((v) => DropdownMenuItem(value: v.id, child: Text(v.plate)))
                    .toList(),
                onChanged: (v) => setSheet(() => vehicleId = v),
              ),
              DropdownButtonFormField<int>(
                initialValue: _types.any((t) => t.id == typeId) ? typeId : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'نوع المهمة',
                  prefixIcon: Icon(Icons.build_outlined),
                  border: OutlineInputBorder(),
                ),
                items: _types
                    .map((t) => DropdownMenuItem(
                        value: t.id, child: Text(t.casualMissionTypeNameAr)))
                    .toList(),
                onChanged: (v) => setSheet(() {
                  typeId = v;
                  // القيمة بتتغيّر حسب النوع الجديد
                  wage = _typeOf(v)?.defaultValue ?? wage;
                }),
              ),
              InkWell(
                onTap: () async {
                  final today = DateTime.now();
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: start.isAfter(today) ? today : start,
                    firstDate: DateTime(2020),
                    lastDate: today, // البداية ماتبقاش بعد النهاردة
                  );
                  if (d != null) setSheet(() => start = d);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'تاريخ بداية المأمورية',
                    prefixIcon: Icon(Icons.calendar_month_outlined),
                    border: OutlineInputBorder(),
                  ),
                  child: Text(DateFormat('d/M/yyyy').format(start)),
                ),
              ),
              TextField(
                controller: notes,
                decoration: const InputDecoration(
                  labelText: 'التفاصيل',
                  prefixIcon: Icon(Icons.notes_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('حفظ التعديل'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final newNotes = notes.text;
    notes.dispose();
    if (saved != true) return;
    final updated = open.copyWith(
      vehicleId: vehicleId,
      notes: newNotes,
      typeId: typeId,
      wage: wage,
      start: start,
    );
    await updated.save(widget.code);
    if (mounted) setState(() => _open = updated);
  }

  Future<void> _onSaved(int? missionId) async {
    final item = _item;
    if (item == null) return;
    final open = OpenMission(
      missionId: missionId,
      driverId: item.driverId,
      sectorId: item.businessSectorId,
      vehicleId: item.vehicleId,
      typeId: item.casualMissionTypeId,
      notes: item.notes,
      wage: item.value,
      start: item.casualMissionDate,
    );
    await open.save(widget.code);
    if (mounted) setState(() => _open = open);
  }

  /// إنهاء المأمورية: النهاية = النهاردة، بنحسب عدد الأيام والقيمة من البداية
  /// لحد النهاردة ونعرضهم، من غير ما نبعت حاجة للسيرفر أو نستنى رده.
  Future<void> _finish(OpenMission open) async {
    final end = DateTime.now();
    final days = open.daysUntil(end);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تم إنهاء المأمورية'),
        content: Text('عدد الأيام: $days'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام')),
        ],
      ),
    );
    await _onEnded();
  }

  Future<void> _onEnded() async {
    await OpenMission.clear(widget.code);
    if (!mounted) return;
    setState(() {
      _open = null;
      _item = null;
      missions = [Mission()];
      _details = TextEditingController();
    });
  }

  Widget _openMissionPanel(OpenMission open) {
    final today = DateTime.now();
    final fmt = DateFormat('d/M/yyyy');
    Widget row(IconData? icon, String label, String value) => Row(
          children: [
            icon == null
                ? const EgpIcon(size: 20, color: Color(0xFF2563EB))
                : Icon(icon, size: 20, color: const Color(0xFF2563EB)),
            const SizedBox(width: 8),
            Text(label),
            const Spacer(),
            Text(value, style: AppStyles.bold.copyWith(
                fontSize: 14, color: Theme.of(context).textTheme.bodyLarge?.color)),
          ],
        );
    return Card(
      elevation: 2,
      color: Theme.of(context).focusColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.local_shipping_outlined, color: Color(0xFF2563EB)),
              const SizedBox(width: 8),
              Text('مأمورية مفتوحة',
                  style: AppStyles.bold.copyWith(
                      fontSize: 16, color: const Color(0xFF2563EB))),
              const Spacer(),
              IconButton(
                tooltip: 'تعديل',
                icon: const Icon(Icons.edit_outlined, color: Color(0xFF2563EB)),
                onPressed: () => _edit(open),
              ),
              IconButton(
                tooltip: 'مسح',
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                onPressed: _discard,
              ),
            ]),
            row(Icons.directions_car, 'رقم العربية', _plateOf(open.vehicleId) ?? '-'),
            row(Icons.build_outlined, 'نوع المهمة',
                _typeOf(open.typeId)?.casualMissionTypeNameAr ?? '-'),
            if (open.notes.trim().isNotEmpty)
              row(Icons.notes_outlined, 'التفاصيل', open.notes),
            row(Icons.play_arrow_rounded, 'تاريخ البداية', fmt.format(open.start)),
            row(Icons.today_outlined, 'عدد الأيام لحد دلوقتي',
                '${open.daysUntil(today)}'),
            const Text('تاريخ النهاية هيتسجل بيوم ما تدوس "إنهاء المأمورية".'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    return
      BlocProvider(
          create: (context){
            return CasualMissionCubit();
          },child:
      Scaffold(
        appBar: AppBar(
          title: const Text('المأموريات'),
        ),
        // الشاشة كلها بتعمل scroll: البانر والكروت مع بعض
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // بانر مختصر (سطر واحد)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF38BDF8), Color(0xFF2563EB)]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.edit_calendar_rounded, color: Colors.white),
                  const SizedBox(width: 10),
                  Text(open == null ? 'سجّل مأموريتك' : 'مأموريتك شغالة',
                      style: AppStyles.bold.copyWith(fontSize: 16)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (open != null)
              _openMissionPanel(open)
            else
              for (var i = 0; i < missions.length; i++)
                MissionCard(
                  date: DateTime.now(),
                  id: widget.code,
                  selectedVehicle: null,
                  code: widget.code,
                  key: ObjectKey(missions[i]),
                  number: i + 1,
                  onChanged: () => setState(() {}),
                  onItemChanged: (item) => setState(() => _item = item),
                  onDelete: () => setState(() => missions.removeAt(i)), selectedMissionType: '', details: _details,
                ),
          ],
        ),

        bottomNavigationBar: open != null
            ? MissionsBottomBar(
                isEnd: true,
                request: open.endRequest(DateTime.now()),
                // بعد ما الـ FMS يستلم المأمورية: نعرض الأيام والقيمة ونقفلها
                onEndPressed: () => _finish(open),
              )
            : MissionsBottomBar(
                onSaved: _onSaved,
                request: CasualMissionRequest(
                  fromDate: _item?.casualMissionDate ?? DateTime.now(),
                  toDate: _item?.casualMissionDate ?? DateTime.now(),
                  businessSectorId: _item?.businessSectorId ?? 1,
                  casualMissionJson: _item == null ? [] : [_item!],
                ),
              ),
      ) );
  }
}

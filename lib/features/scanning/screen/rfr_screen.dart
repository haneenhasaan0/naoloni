import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_code/core/widget/snack_bar.dart';
import 'package:qr_code/features/home/data/repo/driver_vehicle_repo.dart';
import 'package:shimmer/shimmer.dart';
import 'package:qr_code/features/vehicle_with_rfr_details/presentation/cubit/vehicle_details_cubit/vehicle_details_cubit.dart';
import 'package:qr_code/features/vehicle_with_rfr_details/presentation/cubit/vehicle_details_cubit/vehicle_details_state.dart';
import 'package:qr_code/features/vehicles/presentation/screen/vehicles_screen.dart';

/// صفحة الـ RFR والرحلة (نفس الصفحة بتشتغل على الاتنين): بتفتح على طول على تفاصيل عربية السواق المربوطة بيه
/// (نفس الصفحة اللي كانت بتفتح بعد إدخال رقم اللوحة): لو العربية ليها بلاغ
/// بتظهر صفحة البلاغ، ولو شغالة بتظهر صفحة العربية العادية.
class RfrScreen extends StatefulWidget {
  const RfrScreen({super.key, this.employeeNo});

  final String? employeeNo;

  @override
  State<RfrScreen> createState() => _RfrScreenState();
}

class _RfrScreenState extends State<RfrScreen> {
  late Future<String?> _plate = _loadPlate();

  Future<String?> _loadPlate() async {
    final no = widget.employeeNo?.trim() ?? '';
    if (no.isEmpty) return null;
    return DriverVehicleRepo.getPlate(no);
  }

  Widget _message(String text, {VoidCallback? onRetry}) => Scaffold(
        appBar: AppBar(title: const Text('بلاغ / رحلة')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(text, textAlign: TextAlign.center),
                if (onRetry != null)
                  TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
              ],
            ),
          ),
        ),
      );

  /// هيكل تحميل بنفس شكل الشاشة: كارت العربية، كروت التفاصيل، كارتين حالة
  /// العربية والمقطورة، التبويبات، وحقول الفورم.
  Widget _loading() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? Colors.grey.shade800 : Colors.grey.shade300;
    final highlight = dark ? Colors.grey.shade700 : Colors.grey.shade100;
    Widget box(double h, {double? w, double r = 16}) => Container(
          height: h,
          width: w,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(r),
          ),
        );
    Widget pair() => Row(
          children: [
            Expanded(child: box(84)),
            const SizedBox(width: 12),
            Expanded(child: box(84)),
          ],
        );
    return Scaffold(
      appBar: AppBar(title: const Text('بلاغ / رحلة')),
      body: Shimmer.fromColors(
        baseColor: base,
        highlightColor: highlight,
        period: const Duration(milliseconds: 1100),
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              box(112, r: 20), // كارت العربية
              const SizedBox(height: 20),
              box(18, w: 110, r: 8), // عنوان التفاصيل
              const SizedBox(height: 12),
              pair(),
              const SizedBox(height: 12),
              pair(),
              const SizedBox(height: 20),
              box(64, r: 14), // العربية
              const SizedBox(height: 10),
              box(64, r: 14), // المقطورة
              const SizedBox(height: 16),
              box(64, r: 16), // التبويبات
              const SizedBox(height: 16),
              box(52, r: 12), // حقل
              const SizedBox(height: 16),
              box(52, r: 12), // حقل
            ],
          ),
        ),
      ),
    );
  }

  /// عشان السناك بار ما يتكررش مع كل rebuild.
  bool _notFoundShown = false;

  void _retry() => setState(() {
        _notFoundShown = false;
        _plate = _loadPlate();
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _plate,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return _loading();
        final plate = snap.data;
        if (plate == null || plate.isEmpty) {
          if (!_notFoundShown) {
            _notFoundShown = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                showToast(context, 'لم يتم العثور على العربية', StateType.error);
              }
            });
          }
          return _message('غير مربوط بعربية', onRetry: _retry);
        }
        return BlocProvider(
          create: (_) => VehicleDetailsCubit()..getVehicleDetails(plate),
          child: BlocConsumer<VehicleDetailsCubit, VehicleDetailState>(
            listener: (context, state) {
              if (state is VehicleDetailFailState) {
                showToast(context, state.errorMsg, StateType.error);
              }
            },
            builder: (context, state) {
              // العربية والمقطورة (وبلاغ كل واحد فيهم) بيظهروا في شاشة واحدة.
              if (state is VehicleDetailSuccessState) {
                return VehiclesScreen(vehicle: state.data.first, showBack: false);
              }
              if (state is VehicleDetailFailState) {
                return _message(state.errorMsg, onRetry: _retry);
              }
              return _loading();
            },
          ),
        );
      },
    );
  }
}

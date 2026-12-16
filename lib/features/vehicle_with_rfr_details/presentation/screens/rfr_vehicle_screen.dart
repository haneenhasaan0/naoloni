import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_code/core/app_colors/app_colors.dart';
import 'package:qr_code/core/provider/app_theme_provider.dart';
import 'package:qr_code/features/details/widgets/specifications_grid.dart';
import '../widget/vehicle_header_card.dart';

class RfrVehicleScreen extends StatefulWidget {
  const RfrVehicleScreen({super.key,required this.plateNumber, this.showBack = true});
  final String plateNumber;
  final bool showBack;

  @override
  State<RfrVehicleScreen> createState() => _RfrVehicleScreenState();
}

class _RfrVehicleScreenState extends State<RfrVehicleScreen> {
  @override
  Widget build(BuildContext context) {
    Provider.of<AppThemeProvider>(context); // rebuild on theme change
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        automaticallyImplyLeading: widget.showBack,
        leading: widget.showBack
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.maybePop(context),
              )
            : null,
        title: const Text('تفاصيل العربية'),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VehicleHeaderCard(colorCont:  AppColors.redColor.withValues(
                    alpha: 0.08,
                  ), text: "ليها بلاغ", colorText: AppColors.redColor),
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child:
                    SpecificationsGrid(plateNumber: widget.plateNumber,),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../widget/all_table.dart';

class SummarySalaryScreen extends StatelessWidget {
  /// بداية فترة الراتب (يوم 21) للشهر اللي اتدار عليه من قايمة الشهور.
  /// لو null بنعرض الفترة الحالية.
  const SummarySalaryScreen({super.key, this.start});

  final DateTime? start;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        title: const Text('ملخص المؤثرات'),
      ),
      backgroundColor: Theme.of(context).focusColor,
      body: SingleChildScrollView(
        child: AllTable(start: start),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

class LaborLawScreen extends StatefulWidget {
  const LaborLawScreen({super.key});

  @override
  State<LaborLawScreen> createState() => _LaborLawScreenState();
}

class _LaborLawScreenState extends State<LaborLawScreen> {
  // 1) بنعرّف المتغير هنا (فاضي لسه)
  late final PdfControllerPinch controller;

  // 2) أول ما الشاشة تفتح: نفتح الملف
  @override
  void initState() {
    super.initState();
    controller = PdfControllerPinch(
      document: PdfDocument.openAsset('assets/docs/SKYPorts-Handbook-Print.pdf'),
    );
  }

  // 3) لما الشاشة تتقفل: نطفي اللمبة
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  // 4) نعرض الملف على الشاشة
  @override
  Widget build(BuildContext context) {
    return PdfViewPinch(controller: controller);
  }
}
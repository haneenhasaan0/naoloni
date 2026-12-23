import 'package:flutter/material.dart';
import 'package:qr_code/features/login/presentation/widget/signin_view.dart';

/// لون خلفية اللوجو بالظبط، عشان اللوجو يندمج مع الخلفية.
const kLogoNavy = Color(0xFF000080);

/// البرتقالي بتاع الشمس في اللوجو.
const kLogoOrange = Color(0xFFE96108);

class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return ColoredBox(
      color: kLogoNavy,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Image.asset(
                    "assets/images/logo.png",
                    width: width * 0.68,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 8),
                const SignInView(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_code/features/login/presentation/widget/sign_in_screen.dart';
import '../cubit/login/login_cubit/login_cubit.dart';

const _soft = Color(0xB3FFFFFF); // أبيض 70%
const _hint = Color(0x80FFFFFF); // أبيض 50%
const _fill = Color(0x1AFFFFFF); // أبيض 10%
const _line = Color(0x33FFFFFF); // أبيض 20%
const _error = Color(0xFFFFB4A9);

/// فورم تسجيل الدخول على الخلفية الكحلي.
class SignInView extends StatelessWidget {
  const SignInView({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LoginCubit>();
    return Form(
      key: cubit.formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'تسجيل الدخول',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          const SizedBox(height: 6),
          const Text(
            'ادخل الكود وكلمة السر بتوعك',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: _soft),
          ),
          const SizedBox(height: 28),
          TextFormField(
            controller: cubit.id,
            textInputAction: TextInputAction.next,
            cursorColor: kLogoOrange,
            style: const TextStyle(color: Colors.white, fontSize: 15),
            decoration: _decoration(hint: 'الكود', icon: Icons.badge_outlined),
            validator: (value) => (value == null || value.isEmpty) ? 'من فضلك ادخل الكود' : null,
          ),
          const SizedBox(height: 16),
          _PasswordField(controller: cubit.password),
          const SizedBox(height: 28),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: kLogoOrange,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              onPressed: () {
                FocusScope.of(context).unfocus();
                if (cubit.formKey.currentState!.validate()) {
                  cubit.login();
                }
              },
              child: const Text('دخول'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({required this.controller});
  final TextEditingController controller;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _hidden,
      cursorColor: kLogoOrange,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: _decoration(hint: 'كلمة السر', icon: Icons.lock_outline_rounded).copyWith(
        suffixIcon: IconButton(
          onPressed: () => setState(() => _hidden = !_hidden),
          icon: Icon(_hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: _soft),
        ),
      ),
      validator: (value) => (value == null || value.isEmpty) ? 'من فضلك ادخل كلمة المرور' : null,
    );
  }
}

InputDecoration _decoration({required String hint, required IconData icon}) {
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: _hint, fontSize: 14),
    errorStyle: const TextStyle(color: _error),
    filled: true,
    fillColor: _fill,
    prefixIcon: Icon(icon, color: _soft),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: border(_line),
    enabledBorder: border(_line),
    focusedBorder: border(kLogoOrange, 1.5),
    errorBorder: border(_error),
    focusedErrorBorder: border(_error, 1.5),
  );
}

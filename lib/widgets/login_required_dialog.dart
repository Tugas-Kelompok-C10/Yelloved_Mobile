import 'package:flutter/material.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';

class LoginRequiredDialog extends StatelessWidget {
  const LoginRequiredDialog({super.key, required this.action});

  final String action;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.lightYellow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Login required'),
      content: Text('Kamu harus login dulu untuk $action.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Nanti'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Login'),
        ),
      ],
    );
  }
}

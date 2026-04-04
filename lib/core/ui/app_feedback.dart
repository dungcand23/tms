import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app_colors.dart';
import '../errors/app_error.dart';

String presentError(Object error) => AppErrorMapper.toDisplayMessage(error);

void showSuccessSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      _buildSnackBar(
        icon: Icons.check_circle_rounded,
        message: message,
        color: AppColors.green,
      ),
    );
}

void showErrorSnackBar(BuildContext context, Object error) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      _buildSnackBar(
        icon: Icons.error_outline_rounded,
        message: presentError(error),
        color: AppColors.red,
        duration: const Duration(seconds: 5),
      ),
    );
}

void showInfoSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      _buildSnackBar(
        icon: Icons.info_outline_rounded,
        message: message,
        color: AppColors.blue,
      ),
    );
}

SnackBar _buildSnackBar({
  required IconData icon,
  required String message,
  required Color color,
  Duration duration = const Duration(seconds: 3),
}) {
  return SnackBar(
    duration: duration,
    behavior: SnackBarBehavior.floating,
    margin: const EdgeInsets.all(16),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    backgroundColor: AppColors.textPrimary,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    content: Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message,
            style: GoogleFonts.dmSans(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

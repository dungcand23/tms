import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/app_colors.dart';

/// Premium metric card with accent left-border.
class KpiCard extends StatefulWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color? color;
  final String? subtitle;
  final VoidCallback? onTap;

  const KpiCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    this.color,
    this.subtitle,
    this.onTap,
  });

  @override
  State<KpiCard> createState() => _KpiCardState();
}

class _KpiCardState extends State<KpiCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? AppColors.blue;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border(
              left:   BorderSide(color: c, width: 3),
              top:    BorderSide(color: _hovered ? AppColors.borderHover : AppColors.border),
              right:  BorderSide(color: _hovered ? AppColors.borderHover : AppColors.border),
              bottom: BorderSide(color: _hovered ? AppColors.borderHover : AppColors.border),
            ),
            boxShadow: [
              BoxShadow(
                color: _hovered ? c.withOpacity(0.08) : Colors.black.withOpacity(0.04),
                blurRadius: _hovered ? 16 : 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                // Icon container
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    color: c.withOpacity(_hovered ? 0.13 : 0.07),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(widget.icon, color: c, size: 22),
                ),
                const SizedBox(width: 14),
                // Metric
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.value,
                        style: GoogleFonts.dmSans(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -1,
                          height: 1.0,
                        ),
                      ),
                      if (widget.subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          widget.subtitle!,
                          style: GoogleFonts.dmSans(fontSize: 11, color: AppColors.textMuted),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.onTap != null)
                  AnimatedOpacity(
                    opacity: _hovered ? 1.0 : 0.35,
                    duration: const Duration(milliseconds: 150),
                    child: Icon(Icons.arrow_forward_rounded, color: c, size: 16),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

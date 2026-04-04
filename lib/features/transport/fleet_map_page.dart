import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/app_colors.dart';
import '../../fleet/fleet_scope.dart';
import '../../fleet/ui/screens/home_screen.dart';

/// Fleet TMS map page — mounts Fleet App's HomeScreen inside WMS Pro's shell.
///
/// Fleet's Provider-based state is provided by [FleetScope], which is
/// initialised fresh each time this page is entered and disposed on exit.
class FleetMapPage extends StatelessWidget {
  const FleetMapPage({super.key});

  @override
  Widget build(BuildContext context) {
    return FleetScope(
      child: const _FleetMapScaffold(),
    );
  }
}

class _FleetMapScaffold extends StatelessWidget {
  const _FleetMapScaffold();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── Sub-header bar ──────────────────────────────────────────────
        Container(
          height: 44,
          color: AppColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Container(
                width: 6, height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.amber,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Fleet TMS · Lập tuyến HERE Maps',
                style: GoogleFonts.dmSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                'HERE API key required · cấu hình qua --dart-define-from-file=env.json',
                style: GoogleFonts.dmSans(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        // ── Fleet HomeScreen ─────────────────────────────────────────────
        const Expanded(child: HomeScreen()),
      ],
    );
  }
}

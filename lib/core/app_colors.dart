import 'package:flutter/material.dart';

/// Central design token registry for WMS Pro.
/// All colors must be referenced from here — never use raw Color() in widgets.
class AppColors {
  AppColors._();

  // ── Sidebar ──────────────────────────────────────────────────────────────
  static const Color sidebarBg      = Color(0xFF0D1B2A);
  static const Color sidebarSurface = Color(0xFF142334);
  static const Color sidebarBorder  = Color(0xFF1D3047);

  // ── Brand accent ─────────────────────────────────────────────────────────
  static const Color amber     = Color(0xFFF59E0B);
  static const Color amberDark = Color(0xFFD97706);

  // ── Semantic ─────────────────────────────────────────────────────────────
  static const Color blue   = Color(0xFF3B82F6);
  static const Color green  = Color(0xFF10B981);
  static const Color red    = Color(0xFFEF4444);
  static const Color orange = Color(0xFFF97316);
  static const Color indigo = Color(0xFF6366F1);

  // ── Content surface ──────────────────────────────────────────────────────
  static const Color contentBg  = Color(0xFFF1F5F9);
  static const Color surface    = Color(0xFFFFFFFF);
  static const Color border     = Color(0xFFE2E8F0);
  static const Color borderHover = Color(0xFFCBD5E1);

  // ── Text ─────────────────────────────────────────────────────────────────
  static const Color textPrimary   = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textMuted     = Color(0xFF94A3B8);

  // ── Sidebar text ─────────────────────────────────────────────────────────
  static const Color sidebarText       = Color(0xFF64748B);
  static const Color sidebarTextHover  = Color(0xFFCBD5E1);
  static const Color sidebarTextActive = Color(0xFFFFFFFF);

  // ── Document status ───────────────────────────────────────────────────────
  static const Color statusDraft     = Color(0xFF64748B);
  static const Color statusSubmitted = Color(0xFF3B82F6);
  static const Color statusApproved  = Color(0xFF10B981);
  static const Color statusPosted    = Color(0xFF6366F1);

  static Color statusColor(String status) => switch (status.toUpperCase()) {
    'DRAFT'     => statusDraft,
    'SUBMITTED' => statusSubmitted,
    'APPROVED'  => statusApproved,
    'POSTED'    => statusPosted,
    _           => textMuted,
  };
}

# WMS Pro Next (Online-first)

## Quick start
> Recommended: start from a **fresh** Flutter project (`flutter create wms_pro_next`) then replace
> `pubspec.yaml` and the entire `lib/` folder with this repo's versions.

1) `flutter pub get`
2) Create a Supabase project, run:
   - `supabase_schema_phase9_final.sql` (Phase 9)
   - `phase10_wms_posting_rpc.sql` (included in this repo under `/supabase/`)
3) Enable Google provider in Supabase Auth (if using OAuth).
4) In `lib/core/config.dart` set your Supabase URL + anonKey (or use --dart-define).
5) Run:
   - `flutter run -d chrome` (web)
   - or `flutter run -d windows` (Windows)

## If you see Firebase-related errors
This project uses **Supabase Auth only**. If your workspace still has old files like:
- `lib/firebase_options.dart`
- `lib/core/auth/firebase_auth_service.dart`
- any `firebase_*` imports in your code

Delete them (or start from a fresh project as suggested above). Also delete or update the default
`test/widget_test.dart` if it imports a different package name.

## Flutter version note
Flutter 3.32+ normalized component themes. `ThemeData.cardTheme` expects `CardThemeData` (not `CardTheme`).

## Production notes
- Client is **read-only** for balances/ledger by RLS.
- Posting is done by RPC `wms_post_document(doc_id)` (SECURITY DEFINER).
- Offline mode: read-only cache (Hive).

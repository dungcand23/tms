import 'package:flutter/material.dart';

/// Keyboard-wedge friendly scan input.
///
/// Typical workflow: a barcode scanner types the code and sends an Enter key.
/// This widget keeps focus and clears the input after each scan.
class ScanInput extends StatefulWidget {
  final String label;
  final ValueChanged<String> onScan;
  final bool enabled;
  final String? hint;

  const ScanInput({
    super.key,
    required this.label,
    required this.onScan,
    this.enabled = true,
    this.hint,
  });

  @override
  State<ScanInput> createState() => _ScanInputState();
}

class _ScanInputState extends State<ScanInput> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _handleSubmit(String v) {
    if (!widget.enabled) return;
    final s = v.trim();
    if (s.isEmpty) return;
    widget.onScan(s);
    _ctrl.clear();
    // Keep focus for continuous scanning.
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      focusNode: _focus,
      autofocus: true,
      enabled: widget.enabled,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        prefixIcon: const Icon(Icons.qr_code_scanner),
        border: const OutlineInputBorder(),
      ),
      textInputAction: TextInputAction.done,
      onSubmitted: _handleSubmit,
    );
  }
}

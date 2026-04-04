import 'package:flutter/material.dart';

/// Lightweight placeholder dialog.
/// The full Global Search UX is provided via the top-bar search in later phases.
class GlobalSearchDialog extends StatelessWidget {
  const GlobalSearchDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Global Search'),
      content: const Text('Search dialog placeholder. Use the top search box.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
      ],
    );
  }
}

Future<void> showGlobalSearchDialog(BuildContext context) async {
  return showDialog(context: context, builder: (ctx) => const GlobalSearchDialog());
}

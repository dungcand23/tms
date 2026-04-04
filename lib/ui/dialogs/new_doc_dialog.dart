import 'package:flutter/material.dart';

/// Placeholder. In production this should prompt doc type + defaults.
class NewDocDialog extends StatelessWidget {
  const NewDocDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New Document'),
      content: const Text('New document dialog placeholder.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
      ],
    );
  }
}

Future<void> showNewDocDialog(BuildContext context) async {
  return showDialog(context: context, builder: (ctx) => const NewDocDialog());
}

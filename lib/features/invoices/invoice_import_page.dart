import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';

class InvoiceImportPage extends ConsumerStatefulWidget {
  const InvoiceImportPage({super.key});

  @override
  ConsumerState<InvoiceImportPage> createState() => _InvoiceImportPageState();
}

class _InvoiceImportPageState extends ConsumerState<InvoiceImportPage> {
  PlatformFile? _file;
  bool _loading = false;
  String? _error;

  Future<void> _pick() async {
    final result = await FilePicker.platform.pickFiles(withData: true);
    if (result == null || result.files.isEmpty) return;
    setState(() {
      _file = result.files.first;
      _error = null;
    });
  }

  Future<void> _runAi() async {
    final wh = ref.read(selectedWarehouseProvider);
    final session = ref.read(sessionProvider);
    final file = _file;
    if (session == null || wh == null || file == null) return;
    final bytes = file.bytes;
    if (bytes == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = ref.read(wmsApiProvider);
      final invoiceId = const Uuid().v4();
      final mime = lookupMimeType(file.name, headerBytes: bytes) ?? 'application/octet-stream';

      // Upload invoice file as attachment so we can audit later.
      final attachId = await api.uploadAttachment(
        warehouseCode: wh,
        entityType: 'INVOICE',
        entityId: invoiceId,
        fileName: file.name,
        bytes: bytes,
        mime: mime,
        note: 'AI invoice source',
      );

      // Invoke Gemini extraction (Edge Function)
      await api.aiExtractInvoiceGemini(
        warehouseCode: wh,
        invoiceId: invoiceId,
        attachmentId: attachId,
      );

      if (!mounted) return;
      context.go('/invoices/$invoiceId');
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wh = ref.watch(selectedWarehouseProvider);
    final session = ref.watch(sessionProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: _loading ? null : () => context.go('/invoices'),
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back',
            ),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Thêm hoá đơn (AI)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Chọn ảnh/PDF hoá đơn. AI sẽ đọc và tạo Invoice + lines. Sau đó bạn map SKU rồi tạo chứng từ OUT.',
          style: TextStyle(color: Colors.black54),
        ),
        const SizedBox(height: 12),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: (session == null || wh == null || _loading) ? null : _pick,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(_file == null ? 'Chọn file hoá đơn' : 'Đổi file khác'),
                ),
                const SizedBox(height: 10),
                if (_file != null)
                  Text(
                    'File: ${_file!.name} (${(_file!.size / 1024).toStringAsFixed(1)} KB)',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  )
                else
                  const Text('Chưa chọn file.', style: TextStyle(color: Colors.black54)),

                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: (_file == null || session == null || wh == null || _loading) ? null : _runAi,
                  icon: _loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
                  label: const Text('AI đọc hoá đơn (Gemini)'),
                ),

                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

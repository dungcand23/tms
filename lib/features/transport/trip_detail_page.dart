import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';

import '../../core/providers.dart';
import 'transport_models.dart';
import 'transport_providers.dart';
import 'transport_repo.dart';
import 'transport_page.dart';

class TripDetailPage extends ConsumerStatefulWidget {
  final String tripId;
  const TripDetailPage({super.key, required this.tripId});

  @override
  ConsumerState<TripDetailPage> createState() => _TripDetailPageState();
}

class _TripDetailPageState extends ConsumerState<TripDetailPage> {
  bool _saving = false;
  String? _error;

  List<Map<String, dynamic>> _attachments = const [];
  bool _loadingAttachments = false;

  Future<void> _loadAttachments({required String warehouseCode}) async {
    setState(() => _loadingAttachments = true);
    try {
      final api = ref.read(wmsApiProvider);
      final rows = await api.listAttachmentsForEntity(
        warehouseCode: warehouseCode,
        entityType: 'TRIP',
        entityId: widget.tripId,
        limit: 200,
      );
      _attachments = rows;
    } catch (_) {
      // ignore attachment load errors
    } finally {
      if (mounted) setState(() => _loadingAttachments = false);
    }
  }

  Future<void> _addAttachment({required String warehouseCode}) async {
    final result = await FilePicker.platform.pickFiles(withData: true);
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final api = ref.read(wmsApiProvider);
      final mime = lookupMimeType(file.name, headerBytes: bytes);

      await api.uploadAttachment(
        warehouseCode: warehouseCode,
        entityType: 'TRIP',
        entityId: widget.tripId,
        fileName: file.name,
        bytes: bytes,
        mime: mime,
        note: 'TRIP_ATTACHMENT',
      );

      await _loadAttachments(warehouseCode: warehouseCode);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attachment uploaded')));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _linkDocDialog({required String warehouseCode}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => LinkDocDialog(warehouseCode: warehouseCode, tripId: widget.tripId),
    );

    if (ok == true) {
      ref.invalidate(transportTripDocsProvider(widget.tripId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final wh = ref.watch(selectedWarehouseProvider);
    if (wh == null) {
      return const Center(child: Text('Chưa chọn kho.', style: TextStyle(color: Colors.black54)));
    }

    final tripAsync = ref.watch(transportTripProvider(widget.tripId));
    final docsAsync = ref.watch(transportTripDocsProvider(widget.tripId));

    return tripAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: Colors.red))),
      data: (trip) {
        // Load attachments once, when trip loaded.
        if (_attachments.isEmpty && !_loadingAttachments) {
          // fire-and-forget; no await inside build
          Future.microtask(() => _loadAttachments(warehouseCode: trip.warehouseCode));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('${trip.tripNo} • ${trip.tripDateIso}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(width: 10),
                _statusPill(trip.status),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: _saving
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (_) => TripEditDialog(warehouseCode: trip.warehouseCode, existing: trip),
                          );
                          if (ok == true) {
                            ref.invalidate(transportTripProvider(trip.id));
                            ref.invalidate(transportTripsProvider(trip.warehouseCode));
                          }
                        },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _addAttachment(warehouseCode: trip.warehouseCode),
                  icon: const Icon(Icons.attachment),
                  label: Text('Attachment (${_attachments.length})'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _saving ? null : () => _linkDocDialog(warehouseCode: trip.warehouseCode),
                  icon: const Icon(Icons.link),
                  label: const Text('Link OUT doc'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _kv('Status', trip.status),
                    _kv('Route', trip.route.isEmpty ? '-' : trip.route),
                    _kv('Vehicle', (trip.vehiclePlate ?? '').isEmpty ? '-' : trip.vehiclePlate!),
                    _kv('Driver', (trip.driverName ?? '').isEmpty ? '-' : trip.driverName!),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _attachmentsPanel(warehouseCode: trip.warehouseCode),
            const SizedBox(height: 10),
            Expanded(
              child: docsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: Colors.red))),
                data: (items) {
                  if (items.isEmpty) {
                    return const Center(child: Text('Chưa link chứng từ nào vào trip.', style: TextStyle(color: Colors.black54)));
                  }
                  return ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final it = items[i];
                      final sub = [
                        if ((it.stopName).trim().isNotEmpty) 'Stop: ${it.stopName}',
                        if ((it.docType ?? '').trim().isNotEmpty) 'Type: ${it.docType}',
                        if ((it.docStatus ?? '').trim().isNotEmpty) 'Status: ${it.docStatus}',
                      ].join(' • ');

                      return ListTile(
                        leading: CircleAvatar(
                          radius: 14,
                          child: Text('${it.stopSeq}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                        title: Text(it.docNo),
                        subtitle: Text(sub.isEmpty ? '(no details)' : sub),
                        trailing: IconButton(
                          tooltip: 'Unlink',
                          onPressed: _saving
                              ? null
                              : () async {
                                  setState(() {
                                    _saving = true;
                                    _error = null;
                                  });
                                  try {
                                    final repo = ref.read(transportRepoProvider);
                                    await repo.unlinkTripDoc(it.id);
                                    ref.invalidate(transportTripDocsProvider(widget.tripId));
                                  } catch (e) {
                                    setState(() => _error = e.toString());
                                  } finally {
                                    if (mounted) setState(() => _saving = false);
                                  }
                                },
                          icon: const Icon(Icons.link_off_outlined),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        );
      },
    );
  }

  Widget _kv(String k, String v) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$k: ', style: const TextStyle(fontWeight: FontWeight.w800)),
        Text(v, style: const TextStyle(color: Colors.black54)),
      ],
    );
  }

  Widget _attachmentsPanel({required String warehouseCode}) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Trip Attachments (POD, hình ảnh, chứng từ)', style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(width: 8),
                if (_loadingAttachments) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _saving ? null : () => _loadAttachments(warehouseCode: warehouseCode),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (_attachments.isEmpty)
              const Text('Chưa có attachment.', style: TextStyle(color: Colors.black54))
            else
              ..._attachments.take(10).map((a) => _attachmentRow(a)),
          ],
        ),
      ),
    );
  }

  Widget _attachmentRow(Map<String, dynamic> a) {
    final filePath = (a['file_path'] ?? '').toString();
    final id = (a['id'] ?? '').toString();
    final mime = (a['mime'] ?? '').toString();

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.insert_drive_file, size: 20),
      title: Text(filePath, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(mime.isEmpty ? id : '$mime · $id', maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: 'Copy signed URL',
        onPressed: _saving
            ? null
            : () async {
                try {
                  final api = ref.read(wmsApiProvider);
                  final url = await api.createAttachmentSignedUrl(filePath, expiresInSeconds: 3600);
                  await Clipboard.setData(ClipboardData(text: url));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied signed URL (1h)')));
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cannot create signed URL: $e')));
                }
              },
        icon: const Icon(Icons.link),
      ),
    );
  }

  Widget _statusPill(String s) {
    Color c;
    switch (s) {
      case 'PLANNED':
        c = Colors.grey;
        break;
      case 'DISPATCHED':
        c = Colors.orange;
        break;
      case 'IN_TRANSIT':
        c = Colors.blue;
        break;
      case 'DELIVERED':
        c = Colors.green;
        break;
      case 'CANCELLED':
        c = Colors.red;
        break;
      default:
        c = Colors.blueGrey;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withOpacity(0.1),
        border: Border.all(color: c.withOpacity(0.4)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(s, style: TextStyle(color: c, fontWeight: FontWeight.w800)),
    );
  }
}

class LinkDocDialog extends ConsumerStatefulWidget {
  final String warehouseCode;
  final String tripId;
  const LinkDocDialog({super.key, required this.warehouseCode, required this.tripId});

  @override
  ConsumerState<LinkDocDialog> createState() => _LinkDocDialogState();
}

class _LinkDocDialogState extends ConsumerState<LinkDocDialog> {
  final _docNo = TextEditingController();
  final _stopSeq = TextEditingController(text: '1');
  final _stopName = TextEditingController();

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _docNo.dispose();
    _stopSeq.dispose();
    _stopName.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final repo = ref.read(transportRepoProvider);
      final docNo = _docNo.text.trim();
      if (docNo.isEmpty) throw Exception('Doc No không được rỗng');

      final found = await repo.findDocumentByNo(warehouseCode: widget.warehouseCode, docNo: docNo);
      if (found == null) throw Exception('Không tìm thấy doc_no=$docNo trong kho ${widget.warehouseCode}');

      final docId = found['id'] as String;
      final stopSeq = int.tryParse(_stopSeq.text.trim()) ?? 0;

      await repo.linkDocumentToTrip(
        warehouseCode: widget.warehouseCode,
        tripId: widget.tripId,
        docId: docId,
        docNo: docNo,
        stopSeq: stopSeq,
        stopName: _stopName.text.trim(),
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Link chứng từ vào Trip'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _docNo, decoration: const InputDecoration(labelText: 'Doc No (ví dụ: OUT-...)'), enabled: !_saving),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: _stopSeq, decoration: const InputDecoration(labelText: 'Stop Seq'), enabled: !_saving)),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _stopName, decoration: const InputDecoration(labelText: 'Stop Name (optional)'), enabled: !_saving)),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _link, child: const Text('Link')),
      ],
    );
  }
}

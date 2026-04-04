import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';
import 'package:pluto_grid/pluto_grid.dart';
import 'package:uuid/uuid.dart';

import '../../core/config.dart';
import '../../core/models/document.dart';
import '../../core/providers.dart';
import '../../core/ui/app_feedback.dart';
import '../../core/validation/document_validator.dart';
import 'document_provider.dart';

class DocumentEditorPage extends ConsumerStatefulWidget {
  final String? docId;
  final String? newDocType;

  const DocumentEditorPage({super.key, required String docId})
      : docId = docId,
        newDocType = null;

  const DocumentEditorPage.newDoc({super.key, required String docType})
      : docId = null,
        newDocType = docType;

  @override
  ConsumerState<DocumentEditorPage> createState() => _DocumentEditorPageState();
}

class _DocumentEditorPageState extends ConsumerState<DocumentEditorPage> {
  Document? _doc;
  bool _saving = false;
  String? _error;

  final _noteCtrl = TextEditingController();

  List<Map<String, dynamic>> _attachments = const [];
  bool _loadingAttachments = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.docId == null) {
      final wh = ref.read(selectedWarehouseProvider);
      if (wh == null || wh.trim().isEmpty) {
        _error = 'Chưa chọn warehouse. Hãy quay lại và chọn warehouse trước khi tạo chứng từ.';
        return;
      }
      final now = DateTime.now().toIso8601String();
      final id = const Uuid().v4();
      final docType = widget.newDocType ?? 'IN';
      final docNo = '$docType-${DateTime.now().millisecondsSinceEpoch}';

      _doc = Document(
        id: id,
        docType: docType,
        docNo: docNo,
        status: 'DRAFT',
        warehouseCode: wh,
        createdAtIso: now,
        updatedAtIso: now,
        createdBy: ref.read(supabaseProvider).auth.currentUser?.email ?? 'unknown',
        lines: const [],
        note: '',
      );
      _noteCtrl.text = '';
    }
  }

  Future<void> _loadIfNeeded() async {
    if (_doc != null) {
      // attachments might still be empty
      if (_attachments.isEmpty) await _loadAttachments();
      return;
    }
    final docId = widget.docId;
    if (docId == null) return;

    final async = await ref.read(documentProvider(docId).future);
    _doc = async;
    _noteCtrl.text = async.note ?? '';
    await _loadAttachments();
    if (mounted) setState(() {});
  }

  Future<void> _reload() async {
    final doc = _doc;
    if (doc == null) return;
    final api = ref.read(wmsApiProvider);
    final row = await api.getDocument(doc.id);
    final fresh = Document.fromJson((row['payload'] as Map).cast<String, dynamic>());
    _doc = fresh;
    _noteCtrl.text = fresh.note ?? '';
    await _loadAttachments();
    if (mounted) setState(() {});
  }

  Future<void> _loadAttachments() async {
    final doc = _doc;
    if (doc == null) return;

    setState(() => _loadingAttachments = true);
    try {
      final api = ref.read(wmsApiProvider);
      final rows = await api.listAttachmentsForEntity(
        warehouseCode: doc.warehouseCode,
        entityType: 'DOC',
        entityId: doc.id,
        limit: 200,
      );
      _attachments = rows;
    } catch (_) {
      // ignore attachment load errors to avoid blocking editor
    } finally {
      if (mounted) setState(() => _loadingAttachments = false);
    }
  }

  bool get _hasAttachments => _attachments.isNotEmpty || ((_doc?.attachmentIds.length ?? 0) > 0);

  Document _documentWithLatestNote(Document doc) {
    return doc.copyWith(
      updatedAtIso: DateTime.now().toIso8601String(),
      note: _noteCtrl.text.trim(),
      lines: doc.lines,
    );
  }

  bool _applyValidationErrors(List<String> errors) {
    if (errors.isEmpty) return false;
    setState(() => _error = errors.join('\n'));
    return true;
  }

  Future<void> _savePayload() async {
    final doc = _doc;
    if (doc == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final updated = _documentWithLatestNote(doc);
      if (_applyValidationErrors(DocumentValidator.validateDraft(updated))) return;

      final api = ref.read(wmsApiProvider);

      _doc = updated;

      await api.upsertDocument({
        'id': updated.id,
        'warehouse_code': updated.warehouseCode,
        'doc_no': updated.docNo,
        'doc_type': updated.docType,
        'status': updated.status,
        'updated_at_iso': updated.updatedAtIso,
        'payload': updated.toJson(),
      });

      if (!mounted) return;
      showSuccessSnackBar(context, 'Đã lưu chứng từ.');
      setState(() {});
    } catch (e) {
      setState(() => _error = presentError(e));
    } finally {
      setState(() => _saving = false);
    }
  }

  Future<void> _submit() async {
    final doc = _doc;
    if (doc == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final updated = _documentWithLatestNote(doc);
      if (_applyValidationErrors(DocumentValidator.validateForSubmit(updated))) return;

      // Ensure payload is persisted first (especially for new docs)
      await _savePayload();
      final api = ref.read(wmsApiProvider);
      await api.submitDocument(doc.id);
      await _reload();
      if (!mounted) return;
      showSuccessSnackBar(context, 'Đã gửi duyệt chứng từ.');
    } catch (e) {
      setState(() => _error = presentError(e));
    } finally {
      setState(() => _saving = false);
    }
  }

  Future<void> _approve() async {
    final doc = _doc;
    if (doc == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = ref.read(wmsApiProvider);
      await api.approveDocument(doc.id);
      await _reload();
      if (!mounted) return;
      showSuccessSnackBar(context, 'Đã duyệt chứng từ.');
    } catch (e) {
      setState(() => _error = presentError(e));
    } finally {
      setState(() => _saving = false);
    }
  }

  Future<void> _reject() async {
    final doc = _doc;
    if (doc == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = ref.read(wmsApiProvider);
      final reason = _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
      await api.rejectDocument(doc.id, reason: reason);
      await _reload();
      if (!mounted) return;
      showSuccessSnackBar(context, 'Đã từ chối chứng từ.');
    } catch (e) {
      setState(() => _error = presentError(e));
    } finally {
      setState(() => _saving = false);
    }
  }

  Future<void> _post() async {
    final doc = _doc;
    if (doc == null) return;

    final updated = _documentWithLatestNote(doc);
    if (_applyValidationErrors(DocumentValidator.validateForPost(updated, hasAttachments: _hasAttachments))) {
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final api = ref.read(wmsApiProvider);
      await api.postDocument(doc.id);
      await _reload();
      if (!mounted) return;
      showSuccessSnackBar(context, 'Đã POST chứng từ.');
    } catch (e) {
      setState(() => _error = presentError(e));
    } finally {
      setState(() => _saving = false);
    }
  }

  void _addLine() {
    final doc = _doc;
    if (doc == null) return;
    final line = DocumentLine(
      id: const Uuid().v4(),
      skuId: '',
      uom: 'BASE',
      qtyInput: 1,
      qtyBase: 1,
      status: 'AVAILABLE',
      fromLocationId: doc.docType == 'IN' ? 'RCV' : null,
      toLocationId: null,
      lotId: null,
    );
    setState(() {
      _doc = doc.copyWith(lines: [...doc.lines, line]);
    });
  }


  Future<void> _createTasksFromLines() async {
    final doc = _doc;
    if (doc == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final validationErrors = DocumentValidator.validateForTaskCreation(doc);
      if (validationErrors.isNotEmpty) {
        throw Exception(validationErrors.first);
      }

      final api = ref.read(wmsApiProvider);
      final res = await api.createTasksFromDocument(doc.id);

      final pick = (res['pick_created'] ?? res['pick'] ?? 0).toString();
      final putaway = (res['putaway_created'] ?? res['putaway'] ?? 0).toString();

      if (!mounted) return;
      showSuccessSnackBar(context, 'Đã tạo $pick PICK + $putaway PUTAWAY task(s).');
    } catch (e) {
      setState(() => _error = presentError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  Future<void> _addAttachment() async {
    final doc = _doc;
    if (doc == null) return;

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
      final attachId = await api.uploadAttachment(
        warehouseCode: doc.warehouseCode,
        entityType: 'DOC',
        entityId: doc.id,
        fileName: file.name,
        bytes: bytes,
        mime: mime,
      );

      // Keep a mirror of attachment IDs in payload for offline sync
      final updated = doc.copyWith(attachmentIds: [...doc.attachmentIds, attachId]);
      _doc = updated;

      await api.upsertDocument({
        'id': updated.id,
        'warehouse_code': updated.warehouseCode,
        'doc_no': updated.docNo,
        'doc_type': updated.docType,
        'status': updated.status,
        'updated_at_iso': DateTime.now().toIso8601String(),
        'payload': updated.toJson(),
      });

      await _loadAttachments();

      if (!mounted) return;
      showSuccessSnackBar(context, 'Đã tải attachment lên.');
      setState(() {});
    } catch (e) {
      setState(() => _error = presentError(e));
    } finally {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleAsync = ref.watch(currentRoleProvider);
    final role = roleAsync.value ?? 'viewer';

    return FutureBuilder<void>(
      future: _loadIfNeeded(),
      builder: (context, snap) {
        final doc = _doc;
        if (doc == null) return const Center(child: CircularProgressIndicator());

        final canEdit = (doc.status == 'DRAFT' || doc.status == 'REJECTED') && (role == 'admin' || role == 'supervisor' || role == 'poster' || role == 'staff');
        final canCreateTasks = canEdit && (doc.docType == 'IN' || doc.docType == 'OUT' || doc.docType == 'TRF');
        final canSubmit = canEdit && (doc.status == 'DRAFT' || doc.status == 'REJECTED');
        final canApprove = doc.status == 'SUBMITTED' && (role == 'admin' || role == 'supervisor');
        final canReject = doc.status == 'SUBMITTED' && (role == 'admin' || role == 'supervisor');
        final canPost = doc.status == 'APPROVED' && (role == 'admin' || role == 'supervisor' || role == 'poster');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('${doc.docType} · ${doc.docNo}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(width: 10),
                _statusPill(doc.status),
                const SizedBox(width: 10),
                _rolePill(role, loading: roleAsync.isLoading),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: !canEdit || _saving ? null : _addLine,
                  icon: const Icon(Icons.add),
                  label: const Text('Add line'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: !canCreateTasks || _saving ? null : _createTasksFromLines,
                  icon: const Icon(Icons.playlist_add_check),
                  label: const Text('Create tasks'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: !canEdit || _saving ? null : _addAttachment,
                  icon: const Icon(Icons.attachment),
                  label: Text('Attachment (${_attachments.length})'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: !canEdit || _saving ? null : _savePayload,
                  icon: const Icon(Icons.save),
                  label: const Text('Save'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _noteCtrl,
                        decoration: const InputDecoration(labelText: 'Note / Reject reason (optional)'),
                        minLines: 1,
                        maxLines: 2,
                        enabled: !_saving,
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: !canSubmit || _saving ? null : _submit,
                      child: const Text('Submit'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: !canApprove || _saving ? null : _approve,
                      child: const Text('Approve'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: !canReject || _saving ? null : _reject,
                      child: const Text('Reject'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: !canPost || _saving ? null : _post,
                      child: const Text('POST'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _attachmentsPanel(doc),
            const SizedBox(height: 10),
            Expanded(child: _linesGrid(doc, canEdit)),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        );
      },
    );
  }

  Widget _rolePill(String role, {required bool loading}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withOpacity(0.08),
        border: Border.all(color: Colors.blueGrey.withOpacity(0.25)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(loading ? 'role: ...' : 'role: $role', style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }

  Widget _statusPill(String s) {
    Color c;
    switch (s) {
      case 'DRAFT':
        c = Colors.grey;
        break;
      case 'SUBMITTED':
        c = Colors.orange;
        break;
      case 'REJECTED':
        c = Colors.red;
        break;
      case 'APPROVED':
        c = Colors.blue;
        break;
      case 'POSTED':
        c = Colors.green;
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

  Widget _attachmentsPanel(Document doc) {
    final needsAttach = (doc.docType == 'ADJ' || doc.docType == 'REV');
    final hasAttach = _attachments.isNotEmpty || doc.attachmentIds.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Attachments', style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(width: 8),
                if (_loadingAttachments) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _saving ? null : _loadAttachments,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (needsAttach && !hasAttach)
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text('ADJ/REV bắt buộc có ít nhất 1 attachment trước khi POST.', style: TextStyle(color: Colors.red)),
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
                  final url = await api.createAttachmentSignedUrl(
                    filePath,
                    expiresInSeconds: AppConfig.attachmentSignedUrlTtlSeconds,
                  );
                  await Clipboard.setData(ClipboardData(text: url));
                  if (!mounted) return;
                  showSuccessSnackBar(context, 'Đã copy signed URL tạm thời.');
                } catch (e) {
                  if (!mounted) return;
                  showErrorSnackBar(context, e);
                }
              },
        icon: const Icon(Icons.link),
      ),
    );
  }

  Widget _linesGrid(Document doc, bool canEdit) {
    final columns = <PlutoColumn>[
      PlutoColumn(title: 'SKU', field: 'skuId', type: PlutoColumnType.text()),
      PlutoColumn(title: 'LOT', field: 'lotId', type: PlutoColumnType.text(), width: 120),
      PlutoColumn(title: 'From', field: 'fromLoc', type: PlutoColumnType.text(), width: 120),
      PlutoColumn(title: 'To', field: 'toLoc', type: PlutoColumnType.text(), width: 120),
      PlutoColumn(title: 'Status', field: 'status', type: PlutoColumnType.text(), width: 110),
      PlutoColumn(title: 'Qty', field: 'qty', type: PlutoColumnType.number()),
      PlutoColumn(title: 'Line ID', field: 'lineId', type: PlutoColumnType.text(), width: 240),
    ];

    final rows = doc.lines.map((l) {
      return PlutoRow(
        cells: {
          'skuId': PlutoCell(value: l.skuId),
          'lotId': PlutoCell(value: l.lotId ?? ''),
          'fromLoc': PlutoCell(value: l.fromLocationId ?? ''),
          'toLoc': PlutoCell(value: l.toLocationId ?? ''),
          'status': PlutoCell(value: l.status),
          'qty': PlutoCell(value: l.qtyBase),
          'lineId': PlutoCell(value: l.id),
        },
      );
    }).toList();

    return PlutoGrid(
      columns: columns,
      rows: rows,
      mode: canEdit ? PlutoGridMode.normal : PlutoGridMode.readOnly,
      onChanged: (event) {
        if (!canEdit) return;
        final doc0 = _doc;
        if (doc0 == null) return;

        final rowIdx = event.rowIdx;
        final field = event.column.field;
        final newVal = event.value;

        final lines = [...doc0.lines];
        if (rowIdx < 0 || rowIdx >= lines.length) return;
        final l = lines[rowIdx];

        DocumentLine updated;
        switch (field) {
          case 'skuId':
            updated = l.copyWith(skuId: newVal.toString());
            break;
          case 'lotId':
            updated = l.copyWith(lotId: newVal.toString().trim().isEmpty ? null : newVal.toString());
            break;
          case 'fromLoc':
            updated = l.copyWith(fromLocationId: newVal.toString().trim().isEmpty ? null : newVal.toString());
            break;
          case 'toLoc':
            updated = l.copyWith(toLocationId: newVal.toString().trim().isEmpty ? null : newVal.toString());
            break;
          case 'status':
            updated = l.copyWith(status: newVal.toString());
            break;
          case 'qty':
            final qty = (newVal as num).toDouble();
            updated = l.copyWith(qtyInput: qty, qtyBase: qty);
            break;
          default:
            return;
        }

        lines[rowIdx] = updated;
        setState(() => _doc = doc0.copyWith(lines: lines));
      },
      configuration: const PlutoGridConfiguration(),
    );
  }
}

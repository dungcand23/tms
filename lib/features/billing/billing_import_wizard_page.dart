import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/excel/excel_workbook.dart';
import '../../core/providers.dart';
import '../../core/utils/platform_file_bytes.dart';
import 'billing_models.dart';
import 'billing_providers.dart';

class BillingImportWizardPage extends ConsumerStatefulWidget {
  const BillingImportWizardPage({super.key});

  @override
  ConsumerState<BillingImportWizardPage> createState() => _BillingImportWizardPageState();
}

class _BillingImportWizardPageState extends ConsumerState<BillingImportWizardPage> {
  bool _loading = false;
  String? _error;

  String? _fileName;
  Uint8List? _fileBytes;
  ExcelWorkbook? _wb;
  String? _sheetName;

  // Mapping
  BillingColumnMapping _mapping = const BillingColumnMapping();

  // Month
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final wh = ref.watch(selectedWarehouseProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhập Billing (Monthly)'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _step1PickFile(),
            const SizedBox(height: 10),
            if (_wb != null) _step2ChooseSheetAndMapping(),
            const SizedBox(height: 10),
            if (_wb != null) _step3MonthAndSave(session: session, warehouseCode: wh),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _step1PickFile() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.upload_file),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _fileName == null ? 'Bước 1: Chọn file Excel/CSV Billing' : 'File: $_fileName',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton.icon(
              onPressed: _loading ? null : _pickFile,
              icon: const Icon(Icons.folder_open),
              label: Text(_fileName == null ? 'Chọn file' : 'Đổi file'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _step2ChooseSheetAndMapping() {
    final wb = _wb!;
    final sheets = wb.sheetNames;
    final sheet = _sheetName == null ? null : wb.sheets[_sheetName!];
    final cols = sheet?.columns ?? const <String>[];

    return Expanded(
      child: Row(
        children: [
          Expanded(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Bước 2: Chọn sheet', style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: _sheetName,
                      items: [
                        for (final s in sheets)
                          DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _sheetName = v;
                          _mapping = _suggestMapping();
                        });
                      },
                      decoration: const InputDecoration(
                        labelText: 'Sheet',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (sheet != null)
                      Text(
                        'Phát hiện header row: dòng ${sheet.headerRowIndex + 1} • ${sheet.rows.length} dòng dữ liệu',
                        style: const TextStyle(color: Colors.black54),
                      ),
                    const SizedBox(height: 10),
                    const Divider(),
                    const Text('Bước 2.1: Map cột', style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    _mapDropdown('Route/Tuyến', _mapping.route, cols, (v) => setState(() => _mapping = _mappingCopy(route: v))),
                    const SizedBox(height: 8),
                    _mapDropdown('Plate/Biển số', _mapping.plate, cols, (v) => setState(() => _mapping = _mappingCopy(plate: v))),
                    const SizedBox(height: 8),
                    _mapDropdown('Total fee/Tổng phí (BẮT BUỘC)', _mapping.totalFee, cols, (v) => setState(() => _mapping = _mappingCopy(totalFee: v))),
                    const SizedBox(height: 8),
                    _mapDropdown('From (optional)', _mapping.from, cols, (v) => setState(() => _mapping = _mappingCopy(from: v))),
                    const SizedBox(height: 8),
                    _mapDropdown('To (optional)', _mapping.to, cols, (v) => setState(() => _mapping = _mappingCopy(to: v))),
                    const SizedBox(height: 8),
                    _mapDropdown('Departure date (optional)', _mapping.departureDate, cols, (v) => setState(() => _mapping = _mappingCopy(departureDate: v))),
                    const SizedBox(height: 8),
                    _mapDropdown('Arrival date (optional)', _mapping.arrivalDate, cols, (v) => setState(() => _mapping = _mappingCopy(arrivalDate: v))),
                    const SizedBox(height: 8),
                    const Text(
                      'Mẹo: Nếu file chuẩn Monthly Billing, app sẽ tự gợi ý mapping. Bạn vẫn có thể chỉnh tay nếu cột khác tên.',
                      style: TextStyle(color: Colors.black45, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 420,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Preview nhanh', style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    if (sheet == null)
                      const Text('Chọn sheet để xem preview.', style: TextStyle(color: Colors.black54))
                    else
                      _previewSummary(sheet),
                    const SizedBox(height: 10),
                    const Divider(),
                    const Text('Gợi ý kiểm tra', style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    const Text(
                      '1) Total fee map đúng chưa?\n2) Route/Plate map đúng chưa?\n3) Nếu header row nhận sai: đổi tên cột ở file hoặc đưa header lên cao.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _step3MonthAndSave({required Object? session, required String? warehouseCode}) {
    final wb = _wb;
    final sheet = (wb == null || _sheetName == null) ? null : wb.sheets[_sheetName!];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.save_outlined),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Bước 3: Chọn tháng & Lưu vào Supabase', style: TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: 220,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Tháng',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          child: Row(
                            children: [
                              Expanded(child: Text('${_month.year}-${_month.month.toString().padLeft(2, '0')}-01')),
                              IconButton(
                                onPressed: _pickMonth,
                                icon: const Icon(Icons.calendar_month_outlined),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 220,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Warehouse',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          child: Text(warehouseCode ?? '—'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: (_loading || session == null || warehouseCode == null || sheet == null) ? null : () => _saveImport(warehouseCode, sheet),
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(_loading ? 'Đang lưu…' : 'Lưu Billing'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mapDropdown(String label, String? value, List<String> columns, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      value: value,
      items: [
        const DropdownMenuItem<String>(value: null, child: Text('—')),
        for (final c in columns) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    );
  }

  BillingColumnMapping _mappingCopy({
    String? route,
    String? plate,
    String? totalFee,
    String? from,
    String? to,
    String? departureDate,
    String? arrivalDate,
  }) {
    return BillingColumnMapping(
      route: route ?? _mapping.route,
      plate: plate ?? _mapping.plate,
      totalFee: totalFee ?? _mapping.totalFee,
      from: from ?? _mapping.from,
      to: to ?? _mapping.to,
      departureDate: departureDate ?? _mapping.departureDate,
      arrivalDate: arrivalDate ?? _mapping.arrivalDate,
    );
  }

  BillingColumnMapping _suggestMapping() {
    final wb = _wb;
    if (wb == null || _sheetName == null) return const BillingColumnMapping();
    final sheet = wb.sheets[_sheetName!];
    if (sheet == null) return const BillingColumnMapping();
    final s = suggestMonthlyBillingMapping(sheet.columns);
    return BillingColumnMapping(
      route: s['route'],
      plate: s['plate'],
      totalFee: s['total_fee'],
      from: s['from'],
      to: s['to'],
      departureDate: s['departure_date'],
      arrivalDate: s['arrival_date'],
    );
  }

  Widget _previewSummary(ExcelSheet sheet) {
    final totalCol = _mapping.totalFee;
    num sum = 0;
    int rows = sheet.rows.length;
    if (totalCol != null && totalCol.isNotEmpty) {
      for (final r in sheet.rows) {
        final v = r[totalCol];
        final n = _toNum(v);
        if (n != null) sum += n;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Cột: ${sheet.columns.length}'),
        Text('Dòng dữ liệu: $rows'),
        const SizedBox(height: 6),
        Text('Total fee (sum): $sum', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if ((_mapping.totalFee == null || _mapping.totalFee!.isEmpty))
          const Text('⚠️ Chưa map Total fee', style: TextStyle(color: Colors.red)),
        if ((_mapping.route == null || _mapping.route!.isEmpty) && (_mapping.plate == null || _mapping.plate!.isEmpty))
          const Text('⚠️ Nên map Route hoặc Plate để report dễ hơn', style: TextStyle(color: Colors.orange)),
      ],
    );
  }

  num? _toNum(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    final s = v.toString().replaceAll(',', '').trim();
    if (s.isEmpty) return null;
    return num.tryParse(s);
  }

  Future<void> _pickFile() async {
    setState(() {
      _loading = true;
      _error = null;
      _fileName = null;
      _fileBytes = null;
      _wb = null;
      _sheetName = null;
      _mapping = const BillingColumnMapping();
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: true,
        type: FileType.custom,
        allowedExtensions: const ['xlsx', 'xls', 'csv'],
      );
      if (result == null || result.files.isEmpty) {
        setState(() => _loading = false);
        return;
      }

      final file = result.files.single;
      final bytes = await readPlatformFileBytes(file);
      final wb = parseWorkbookFromBytes(bytes: bytes, fileName: file.name);

      setState(() {
        _fileName = file.name;
        _fileBytes = bytes;
        _wb = wb;
        _sheetName = wb.sheetNames.isEmpty ? null : wb.sheetNames.first;
        _mapping = _suggestMapping();
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickMonth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _month,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Chọn ngày bất kỳ trong tháng',
    );
    if (picked == null) return;
    setState(() {
      _month = DateTime(picked.year, picked.month, 1);
    });
  }

  Future<void> _saveImport(String warehouseCode, ExcelSheet sheet) async {
    if (_fileName == null) return;
    if (_mapping.totalFee == null || _mapping.totalFee!.isEmpty) {
      setState(() => _error = 'Bạn cần map cột Total fee trước khi lưu.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(billingRepoProvider);
      final monthIso = '${_month.year}-${_month.month.toString().padLeft(2, '0')}-01';
      final meta = BillingImportMeta(
        headerRowIndex: sheet.headerRowIndex,
        mapping: _mapping,
        columns: sheet.columns,
      );
      final id = await repo.createImport(
        warehouseCode: warehouseCode,
        monthIso: monthIso,
        sourceFileName: _fileName!,
        sheet: sheet,
        meta: meta,
      );

      if (!mounted) return;
      // Refresh list
      ref.invalidate(billingImportsProvider(warehouseCode));
      // Go to detail
      context.go('/billing/$id');
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

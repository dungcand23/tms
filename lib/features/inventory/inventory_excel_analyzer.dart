import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pluto_grid/pluto_grid.dart';

import '../../core/excel/excel_workbook.dart';
import '../../core/utils/platform_file_bytes.dart';

/// Inventory Excel Analyzer
/// - Upload any Excel/CSV
/// - View as a table
/// - Filter/sort
/// - Quick summaries (SUM for numeric columns)
/// - Group-by report (SUM/COUNT)
///
/// NOTE: This is intentionally “generic” so it can also be reused
/// for Monthly Billing style files.
class InventoryExcelAnalyzer extends StatefulWidget {
  const InventoryExcelAnalyzer({super.key});

  @override
  State<InventoryExcelAnalyzer> createState() => _InventoryExcelAnalyzerState();
}

class _InventoryExcelAnalyzerState extends State<InventoryExcelAnalyzer> {
  bool _loading = false;
  String? _error;

  ExcelWorkbook? _wb;
  String? _activeSheet;

  PlutoGridStateManager? _sheetGrid;
  PlutoGridStateManager? _groupGrid;

  bool _showFilter = true;

  // Group by UI
  String? _groupByCol;
  String? _measureCol;
  bool _measureSum = true; // else count rows

  // Summary cache
  _Summary? _summary;
  List<MapEntry<String, num>>? _groupGridData;

  @override
  void dispose() {
    _sheetGrid?.removeListener(_onGridChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _loading ? null : _pickExcel,
              icon: const Icon(Icons.upload_file),
              label: Text(_wb == null ? 'Tải Excel/CSV' : 'Đổi file'),
            ),
            if (_wb != null) ...[
              _sheetPicker(),
              OutlinedButton.icon(
                onPressed: _sheetGrid == null ? null : () => setState(() => _showFilter = !_showFilter),
                icon: const Icon(Icons.filter_alt_outlined),
                label: Text(_showFilter ? 'Ẩn Filter' : 'Hiện Filter'),
              ),
              OutlinedButton.icon(
                onPressed: _sheetGrid == null
                    ? null
                    : () {
                        _sheetGrid!.setFilter(null);
                        _sheetGrid!.resetCurrentState();
                        setState(() {
                          _summary = null;
                          _groupGridData = null;
                          _groupGrid = null;
                        });
                      },
                icon: const Icon(Icons.refresh),
                label: const Text('Reset'),
              ),
              OutlinedButton.icon(
                onPressed: _sheetGrid == null ? null : _recalcSummaryFromVisible,
                icon: const Icon(Icons.analytics_outlined),
                label: const Text('Cập nhật báo cáo'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) ...[
          const SizedBox(height: 8),
          _errorBox(_error!),
        ],
        if (_wb == null) ...[
          const SizedBox(height: 14),
          const Text(
            'Mục tiêu: bạn tải bất kỳ Excel/CSV nào lên → xem như bảng dữ liệu → lọc/sắp xếp → app tự báo cáo (sum/count/group).',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 10),
          const Text(
            'Gợi ý: Với sheet “Monthly Billing”, bạn có thể filter theo Route/Plate number và xem tổng phí (Total fee).',
            style: TextStyle(color: Colors.black54),
          ),
        ] else ...[
          const SizedBox(height: 8),
          _summaryPanel(),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _sheetTable()),
                const SizedBox(width: 10),
                SizedBox(width: 420, child: _groupByPanel()),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _errorBox(String msg) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.06),
        border: Border.all(color: Colors.red.withOpacity(0.3)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red),
          const SizedBox(width: 10),
          Expanded(child: Text(msg)),
        ],
      ),
    );
  }

  Widget _sheetPicker() {
    final sheets = _wb!.sheetNames;
    return SizedBox(
      width: 260,
      child: DropdownButtonFormField<String>(
        value: _activeSheet,
        items: [
          for (final s in sheets)
            DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) {
          setState(() {
            _activeSheet = v;
            _sheetGrid?.removeListener(_onGridChanged);
            _sheetGrid = null;
            _groupGrid = null;
            _summary = null;
            _groupGridData = null;
            _groupByCol = null;
            _measureCol = null;
          });
        },
        decoration: const InputDecoration(
          labelText: 'Sheet',
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _summaryPanel() {
    if (_summary == null) return const SizedBox.shrink();
    final s = _summary!;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tổng quan: ${s.visibleRows}/${s.totalRows} dòng (sau filter)',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          if (s.numericSums.isNotEmpty) ...[
            const Text('Tổng các cột số (sau filter):', style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final e in s.numericSums.entries.take(10)) _chip('${e.key}: ${_fmtNum(e.value)}'),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.05),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12)),
    );
  }

  String _fmtNum(num v) {
    if (v.abs() >= 1000000000) return '${(v / 1000000000).toStringAsFixed(2)}B';
    if (v.abs() >= 1000000) return '${(v / 1000000).toStringAsFixed(2)}M';
    if (v.abs() >= 1000) return '${(v / 1000).toStringAsFixed(2)}K';
    return v.toStringAsFixed(2);
  }

  Widget _sheetTable() {
    final sheet = _wb!.sheets[_activeSheet]!;
    return _buildPlutoGridForSheet(sheet);
  }

  Widget _groupByPanel() {
    final sheet = _wb!.sheets[_activeSheet]!;
    final columns = sheet.columns;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Báo cáo nhóm (Group by)', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _groupByCol,
            items: [for (final c in columns) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() => _groupByCol = v),
            decoration: const InputDecoration(
              labelText: 'Nhóm theo cột',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _measureCol,
            items: [
              const DropdownMenuItem<String>(value: null, child: Text('—')),
              for (final c in columns) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _measureCol = v),
            decoration: const InputDecoration(
              labelText: 'Cột số để cộng (optional)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            value: _measureSum,
            onChanged: (v) => setState(() => _measureSum = v),
            title: Text(_measureSum ? 'Cộng tổng (SUM)' : 'Đếm dòng (COUNT)'),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: (_groupByCol == null || _sheetGrid == null) ? null : _buildGroupReport,
            icon: const Icon(Icons.table_view_outlined),
            label: const Text('Tạo báo cáo'),
          ),
          const SizedBox(height: 10),
          const Divider(),
          const SizedBox(height: 10),
          Expanded(
            child: _groupGridData == null
                ? const Text(
                    'Chọn Group by và bấm “Tạo báo cáo”.\n\nMẹo nhanh cho Monthly Billing:\n- Group by: Tuyến / Route\n- Measure: Tổng phí/ Total fee\n',
                    style: TextStyle(color: Colors.black54),
                  )
                : _groupTable(),
          ),
        ],
      ),
    );
  }

  Widget _groupTable() {
    final columns = <PlutoColumn>[
      PlutoColumn(title: _groupByCol!, field: 'k', type: PlutoColumnType.text()),
      PlutoColumn(title: _measureSum ? 'SUM' : 'COUNT', field: 'v', type: PlutoColumnType.number()),
    ];
    final rows = (_groupGridData ?? const [])
        .map((e) => PlutoRow(cells: {
              'k': PlutoCell(value: e.key),
              'v': PlutoCell(value: e.value),
            }))
        .toList();

    return PlutoGrid(
      columns: columns,
      rows: rows,
      onLoaded: (e) {
        _groupGrid = e.stateManager;
        e.stateManager.setShowColumnFilter(false);
        e.stateManager.setSelectingMode(PlutoGridSelectingMode.row);
      },
      configuration: const PlutoGridConfiguration(),
    );
  }

  Widget _buildPlutoGridForSheet(ExcelSheet sheet) {
    final cols = <PlutoColumn>[];
    for (final c in sheet.columns) {
      final type = sheet.numericColumns.contains(c) ? PlutoColumnType.number() : PlutoColumnType.text();
      cols.add(PlutoColumn(title: c, field: c, type: type, enableFilterMenuItem: true));
    }

    final rows = <PlutoRow>[];
    for (final r in sheet.rows) {
      final cells = <String, PlutoCell>{};
      for (final c in sheet.columns) {
        cells[c] = PlutoCell(value: r[c] ?? '');
      }
      rows.add(PlutoRow(cells: cells));
    }

    return PlutoGrid(
      columns: cols,
      rows: rows,
      onLoaded: (e) {
        _sheetGrid?.removeListener(_onGridChanged);
        _sheetGrid = e.stateManager;
        e.stateManager.setSelectingMode(PlutoGridSelectingMode.row);
        e.stateManager.setShowColumnFilter(_showFilter);
        e.stateManager.addListener(_onGridChanged);
        // Defer first summary calculation until the grid has internal refRows.
        Future<void>.delayed(const Duration(milliseconds: 120), _recalcSummaryFromVisible);
      },
      onChanged: (_) => _onGridChanged(),
      configuration: const PlutoGridConfiguration(),
    );
  }

  void _onGridChanged() {
    if (_sheetGrid == null) return;
    _sheetGrid!.setShowColumnFilter(_showFilter);
  }

  Future<void> _pickExcel() async {
    setState(() {
      _loading = true;
      _error = null;
      _summary = null;
      _groupGridData = null;
      _groupGrid = null;
      _sheetGrid?.removeListener(_onGridChanged);
      _sheetGrid = null;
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
        _wb = wb;
        _activeSheet = wb.sheetNames.isNotEmpty ? wb.sheetNames.first : null;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _recalcSummaryFromVisible() {
    final sheet = _wb?.sheets[_activeSheet];
    final sm = _sheetGrid;
    if (sheet == null || sm == null) return;

    final visibleRows = sm.refRows.filteredList;
    final numericSums = <String, num>{};

    for (final col in sheet.numericColumns) {
      num sum = 0;
      for (final row in visibleRows) {
        final v = row.cells[col]?.value;
        final n = _toNum(v);
        if (n != null) sum += n;
      }
      // Keep only meaningful sums.
      if (sum != 0) numericSums[col] = sum;
    }

    setState(() {
      _summary = _Summary(
        totalRows: sheet.rows.length,
        visibleRows: visibleRows.length,
        numericSums: numericSums,
      );
    });
  }

  num? _toNum(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    final s = v.toString().replaceAll(',', '').trim();
    if (s.isEmpty) return null;
    return num.tryParse(s);
  }

  void _buildGroupReport() {
    final sheet = _wb!.sheets[_activeSheet]!;
    final sm = _sheetGrid!;
    final groupCol = _groupByCol!;
    final measureCol = _measureCol;

    final visibleRows = sm.refRows.filteredList;
    final map = <String, num>{};

    for (final row in visibleRows) {
      final key = (row.cells[groupCol]?.value ?? '').toString().trim();
      if (key.isEmpty) continue;

      if (_measureSum) {
        final mv = measureCol == null ? 1 : row.cells[measureCol]?.value;
        final n = measureCol == null ? 1 : (_toNum(mv) ?? 0);
        map[key] = (map[key] ?? 0) + n;
      } else {
        map[key] = (map[key] ?? 0) + 1;
      }
    }

    final entries = map.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    setState(() {
      _groupGridData = entries.take(200).map((e) => MapEntry(e.key, e.value)).toList();
    });
  }
}

class _Summary {
  final int totalRows;
  final int visibleRows;
  final Map<String, num> numericSums;
  _Summary({required this.totalRows, required this.visibleRows, required this.numericSums});
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import 'transport_providers.dart';
import 'transport_repo.dart';
import 'transport_models.dart';

class TransportPage extends ConsumerWidget {
  const TransportPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final wh = ref.watch(selectedWarehouseProvider);

    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Transport (TMS cơ bản)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
              ),
              FilledButton.icon(
                onPressed: (session == null || wh == null)
                    ? null
                    : () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (_) => TripEditDialog(warehouseCode: wh),
                        );
                        if (ok == true && wh != null) {
                          ref.invalidate(transportTripsProvider(wh));
                        }
                      },
                icon: const Icon(Icons.add_road_outlined),
                label: const Text('Tạo Trip'),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 420,
                child: TabBar(
                  tabs: const [
                    Tab(text: 'Trips'),
                    Tab(text: 'Vehicles'),
                    Tab(text: 'Drivers'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (session == null)
            _hintCard(
              icon: Icons.info_outline,
              text: 'Bạn đang ở chế độ Demo/Chưa đăng nhập. Module Transport cần đăng nhập để lưu dữ liệu lên Supabase.',
              action: TextButton.icon(
                onPressed: () => context.go('/settings?autoLogin=google'),
                icon: const Icon(Icons.login),
                label: const Text('Đăng nhập'),
              ),
            )
          else if (wh == null)
            _hintCard(
              icon: Icons.warehouse_outlined,
              text: 'Chưa chọn kho. Vào Settings để chọn kho trước khi dùng Transport.',
              action: TextButton(
                onPressed: () => context.go('/settings'),
                child: const Text('Mở Settings'),
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: TabBarView(
              children: [
                _TripsTab(),
                _VehiclesTab(),
                _DriversTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TripsTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wh = ref.watch(selectedWarehouseProvider);
    if (wh == null) {
      return const Center(child: Text('Chọn kho để xem Trips.', style: TextStyle(color: Colors.black54)));
    }

    final async = ref.watch(transportTripsProvider(wh));
    return async.when(
      data: (items) {
        if (items.isEmpty) {
          return const Center(child: Text('Chưa có Trip nào.', style: TextStyle(color: Colors.black54)));
        }
        return ListView.separated(
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final t = items[i];
            final subtitle = [
              if ((t.route).trim().isNotEmpty) 'Route: ${t.route}',
              if ((t.vehiclePlate ?? '').trim().isNotEmpty) 'Xe: ${t.vehiclePlate}',
              if ((t.driverName ?? '').trim().isNotEmpty) 'Tài xế: ${t.driverName}',
            ].join(' • ');

            return ListTile(
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text('${t.tripNo} • ${t.tripDateIso} • ${t.status}'),
              subtitle: Text(subtitle.isEmpty ? '(no details)' : subtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/transport/trip/${t.id}'),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: Colors.red))),
    );
  }
}

class _VehiclesTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final wh = ref.watch(selectedWarehouseProvider);
    if (session == null || wh == null) {
      return const Center(child: Text('Đăng nhập + chọn kho để quản lý Vehicles.', style: TextStyle(color: Colors.black54)));
    }

    final async = ref.watch(transportVehiclesProvider(wh));
    return async.when(
      data: (items) {
        return Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final ok = await showDialog<bool>(context: context, builder: (_) => VehicleEditDialog(warehouseCode: wh));
                  if (ok == true) ref.invalidate(transportVehiclesProvider(wh));
                },
                icon: const Icon(Icons.add),
                label: const Text('Thêm Vehicle'),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('Chưa có Vehicle nào.', style: TextStyle(color: Colors.black54)))
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final v = items[i];
                        return ListTile(
                          leading: const Icon(Icons.directions_car_outlined),
                          title: Text(v.plateNo),
                          subtitle: Text('Type: ${v.vehicleType} • kg: ${v.capacityKg} • m3: ${v.capacityM3} • ${v.active ? 'ACTIVE' : 'INACTIVE'}'),
                          trailing: IconButton(
                            tooltip: 'Edit',
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (_) => VehicleEditDialog(warehouseCode: wh, existing: v),
                              );
                              if (ok == true) ref.invalidate(transportVehiclesProvider(wh));
                            },
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: Colors.red))),
    );
  }
}

class _DriversTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final wh = ref.watch(selectedWarehouseProvider);
    if (session == null || wh == null) {
      return const Center(child: Text('Đăng nhập + chọn kho để quản lý Drivers.', style: TextStyle(color: Colors.black54)));
    }

    final async = ref.watch(transportDriversProvider(wh));
    return async.when(
      data: (items) {
        return Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final ok = await showDialog<bool>(context: context, builder: (_) => DriverEditDialog(warehouseCode: wh));
                  if (ok == true) ref.invalidate(transportDriversProvider(wh));
                },
                icon: const Icon(Icons.add),
                label: const Text('Thêm Driver'),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('Chưa có Driver nào.', style: TextStyle(color: Colors.black54)))
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final d = items[i];
                        return ListTile(
                          leading: const Icon(Icons.badge_outlined),
                          title: Text(d.name),
                          subtitle: Text('Phone: ${d.phone} • License: ${d.licenseNo} • ${d.active ? 'ACTIVE' : 'INACTIVE'}'),
                          trailing: IconButton(
                            tooltip: 'Edit',
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (_) => DriverEditDialog(warehouseCode: wh, existing: d),
                              );
                              if (ok == true) ref.invalidate(transportDriversProvider(wh));
                            },
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: Colors.red))),
    );
  }
}

Widget _hintCard({required IconData icon, required String text, Widget? action}) {
  return Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(icon, color: Colors.black54),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.black54))),
          if (action != null) action,
        ],
      ),
    ),
  );
}

class TripEditDialog extends ConsumerStatefulWidget {
  final String warehouseCode;
  final TransportTrip? existing;
  const TripEditDialog({super.key, required this.warehouseCode, this.existing});

  @override
  ConsumerState<TripEditDialog> createState() => _TripEditDialogState();
}

class _TripEditDialogState extends ConsumerState<TripEditDialog> {
  late final TextEditingController _tripNo;
  late final TextEditingController _tripDate;
  late final TextEditingController _route;
  late final TextEditingController _notes;

  String _status = 'PLANNED';
  String? _vehicleId;
  String? _driverId;

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final defaultTripNo = 'TRIP-${now.toIso8601String().replaceAll(':', '').replaceAll('-', '').split('.').first}';
    _tripNo = TextEditingController(text: widget.existing?.tripNo ?? defaultTripNo);
    _tripDate = TextEditingController(text: widget.existing?.tripDateIso ?? now.toIso8601String().split('T').first);
    _route = TextEditingController(text: widget.existing?.route ?? '');
    _notes = TextEditingController(text: widget.existing?.notes ?? '');
    _status = widget.existing?.status ?? 'PLANNED';
    _vehicleId = widget.existing?.vehicleId;
    _driverId = widget.existing?.driverId;
  }

  @override
  void dispose() {
    _tripNo.dispose();
    _tripDate.dispose();
    _route.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final repo = ref.read(transportRepoProvider);
      final tripNo = _tripNo.text.trim();
      final tripDate = _tripDate.text.trim();
      if (tripNo.isEmpty) throw Exception('Trip No không được rỗng');
      if (tripDate.isEmpty) throw Exception('Trip Date không được rỗng (YYYY-MM-DD)');

      await repo.upsertTrip(
        warehouseCode: widget.warehouseCode,
        id: widget.existing?.id,
        tripNo: tripNo,
        tripDateIso: tripDate,
        status: _status,
        route: _route.text.trim(),
        vehicleId: _vehicleId,
        driverId: _driverId,
        notes: _notes.text.trim(),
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
    final wh = widget.warehouseCode;
    final vehiclesAsync = ref.watch(transportVehiclesProvider(wh));
    final driversAsync = ref.watch(transportDriversProvider(wh));

    return AlertDialog(
      title: Text(widget.existing == null ? 'Tạo Trip' : 'Sửa Trip'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _tripNo,
                decoration: const InputDecoration(labelText: 'Trip No'),
                enabled: !_saving,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _tripDate,
                decoration: const InputDecoration(labelText: 'Trip Date (YYYY-MM-DD)'),
                enabled: !_saving,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'PLANNED', child: Text('PLANNED')),
                  DropdownMenuItem(value: 'DISPATCHED', child: Text('DISPATCHED')),
                  DropdownMenuItem(value: 'IN_TRANSIT', child: Text('IN_TRANSIT')),
                  DropdownMenuItem(value: 'DELIVERED', child: Text('DELIVERED')),
                  DropdownMenuItem(value: 'CANCELLED', child: Text('CANCELLED')),
                ],
                onChanged: _saving ? null : (v) => setState(() => _status = v ?? 'PLANNED'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _route,
                decoration: const InputDecoration(labelText: 'Route (optional)'),
                enabled: !_saving,
              ),
              const SizedBox(height: 10),
              vehiclesAsync.when(
                data: (vehicles) {
                  return DropdownButtonFormField<String?>(
                    value: _vehicleId,
                    decoration: const InputDecoration(labelText: 'Vehicle (optional)'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('(none)')),
                      ...vehicles.map((v) => DropdownMenuItem(value: v.id, child: Text(v.plateNo))),
                    ],
                    onChanged: _saving ? null : (v) => setState(() => _vehicleId = v),
                  );
                },
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Lỗi vehicles: $e', style: const TextStyle(color: Colors.red)),
              ),
              const SizedBox(height: 10),
              driversAsync.when(
                data: (drivers) {
                  return DropdownButtonFormField<String?>(
                    value: _driverId,
                    decoration: const InputDecoration(labelText: 'Driver (optional)'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('(none)')),
                      ...drivers.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))),
                    ],
                    onChanged: _saving ? null : (v) => setState(() => _driverId = v),
                  );
                },
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Lỗi drivers: $e', style: const TextStyle(color: Colors.red)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
                enabled: !_saving,
                minLines: 1,
                maxLines: 3,
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

class VehicleEditDialog extends ConsumerStatefulWidget {
  final String warehouseCode;
  final TransportVehicle? existing;
  const VehicleEditDialog({super.key, required this.warehouseCode, this.existing});

  @override
  ConsumerState<VehicleEditDialog> createState() => _VehicleEditDialogState();
}

class _VehicleEditDialogState extends ConsumerState<VehicleEditDialog> {
  late final TextEditingController _plate;
  late final TextEditingController _type;
  late final TextEditingController _kg;
  late final TextEditingController _m3;
  bool _active = true;

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _plate = TextEditingController(text: widget.existing?.plateNo ?? '');
    _type = TextEditingController(text: widget.existing?.vehicleType ?? '');
    _kg = TextEditingController(text: (widget.existing?.capacityKg ?? 0).toString());
    _m3 = TextEditingController(text: (widget.existing?.capacityM3 ?? 0).toString());
    _active = widget.existing?.active ?? true;
  }

  @override
  void dispose() {
    _plate.dispose();
    _type.dispose();
    _kg.dispose();
    _m3.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final plate = _plate.text.trim();
      if (plate.isEmpty) throw Exception('Plate No không được rỗng');
      final kg = num.tryParse(_kg.text.trim()) ?? 0;
      final m3 = num.tryParse(_m3.text.trim()) ?? 0;

      final repo = ref.read(transportRepoProvider);
      await repo.upsertVehicle(
        warehouseCode: widget.warehouseCode,
        id: widget.existing?.id,
        plateNo: plate,
        vehicleType: _type.text.trim(),
        capacityKg: kg,
        capacityM3: m3,
        active: _active,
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
      title: Text(widget.existing == null ? 'Thêm Vehicle' : 'Sửa Vehicle'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _plate, decoration: const InputDecoration(labelText: 'Plate No'), enabled: !_saving),
            const SizedBox(height: 10),
            TextField(controller: _type, decoration: const InputDecoration(labelText: 'Vehicle Type'), enabled: !_saving),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: _kg, decoration: const InputDecoration(labelText: 'Capacity KG'), enabled: !_saving)),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _m3, decoration: const InputDecoration(labelText: 'Capacity M3'), enabled: !_saving)),
              ],
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              value: _active,
              onChanged: _saving ? null : (v) => setState(() => _active = v),
              title: const Text('Active'),
              dense: true,
              contentPadding: EdgeInsets.zero,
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
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

class DriverEditDialog extends ConsumerStatefulWidget {
  final String warehouseCode;
  final TransportDriver? existing;
  const DriverEditDialog({super.key, required this.warehouseCode, this.existing});

  @override
  ConsumerState<DriverEditDialog> createState() => _DriverEditDialogState();
}

class _DriverEditDialogState extends ConsumerState<DriverEditDialog> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _license;
  bool _active = true;

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.existing?.name ?? '');
    _phone = TextEditingController(text: widget.existing?.phone ?? '');
    _license = TextEditingController(text: widget.existing?.licenseNo ?? '');
    _active = widget.existing?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _license.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final name = _name.text.trim();
      if (name.isEmpty) throw Exception('Name không được rỗng');

      final repo = ref.read(transportRepoProvider);
      await repo.upsertDriver(
        warehouseCode: widget.warehouseCode,
        id: widget.existing?.id,
        name: name,
        phone: _phone.text.trim(),
        licenseNo: _license.text.trim(),
        active: _active,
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
      title: Text(widget.existing == null ? 'Thêm Driver' : 'Sửa Driver'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name'), enabled: !_saving),
            const SizedBox(height: 10),
            TextField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone'), enabled: !_saving),
            const SizedBox(height: 10),
            TextField(controller: _license, decoration: const InputDecoration(labelText: 'License No'), enabled: !_saving),
            const SizedBox(height: 10),
            SwitchListTile(
              value: _active,
              onChanged: _saving ? null : (v) => setState(() => _active = v),
              title: const Text('Active'),
              dense: true,
              contentPadding: EdgeInsets.zero,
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
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

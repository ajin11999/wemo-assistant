import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/widgets/ui_kit.dart';
import '../../sync/sync_controller.dart';
import '../data/customer_repository.dart';
import '../data/vehicle_repository.dart';
import 'customer_search_screen.dart';
import 'machine_search_screen.dart';

/// Screen for creating or editing a customer vehicle.
class VehicleEditScreen extends StatefulWidget {
  const VehicleEditScreen({super.key, this.vehicleId, this.customerId});

  final String? vehicleId;
  final String? customerId;

  @override
  State<VehicleEditScreen> createState() => _VehicleEditScreenState();
}

class _VehicleEditScreenState extends State<VehicleEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _licensePlateController = TextEditingController();
  final _frameNumberController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _yearController = TextEditingController();
  final _notesController = TextEditingController();

  String? _selectedCustomerId;
  String? _selectedCustomerName;
  String? _selectedMachineId;
  String? _selectedMachineName;
  String? _selectedColorId;
  List<({String id, String code, String name})> _colors = const [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedCustomerId = widget.customerId;
    if (widget.vehicleId != null) {
      _loadVehicle();
    } else if (widget.customerId != null) {
      _loadPresetCustomer(widget.customerId!);
    }
  }

  @override
  void dispose() {
    _licensePlateController.dispose();
    _frameNumberController.dispose();
    _nicknameController.dispose();
    _yearController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String? _opt(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _loadPresetCustomer(String customerId) async {
    final db = context.read<AppDatabase>();
    final customer = await CustomerRepository(db).getCustomer(customerId);
    if (mounted && customer != null) {
      setState(() => _selectedCustomerName = customer.name);
    }
  }

  Future<void> _loadColorsForMachine(String machineId, {String? keepColorId}) async {
    final db = context.read<AppDatabase>();
    final list = await VehicleRepository(db).getColorsForMachine(machineId);
    if (!mounted) return;
    setState(() {
      _colors = list;
      _selectedColorId = (keepColorId != null && list.any((c) => c.id == keepColorId)) ? keepColorId : null;
    });
  }

  Future<void> _loadVehicle() async {
    final db = context.read<AppDatabase>();
    final repo = VehicleRepository(db);
    final vehicle = await repo.getVehicle(widget.vehicleId!);
    if (vehicle == null || !mounted) return;

    final customer = await CustomerRepository(db).getCustomer(vehicle.customerId);
    final machine = await (db.select(db.machines)..where((m) => m.id.equals(vehicle.machineId))).getSingleOrNull();
    final colors = await repo.getColorsForMachine(vehicle.machineId);

    if (!mounted) return;
    setState(() {
      _selectedCustomerId = vehicle.customerId;
      _selectedCustomerName = customer?.name;
      _selectedMachineId = vehicle.machineId;
      _selectedMachineName = machine == null ? null : '${machine.brand} ${machine.model}';
      _colors = colors;
      _selectedColorId = colors.any((c) => c.id == vehicle.colorId) ? vehicle.colorId : null;
      _licensePlateController.text = vehicle.licensePlate ?? '';
      _frameNumberController.text = vehicle.frameNumber ?? '';
      _nicknameController.text = vehicle.nickname ?? '';
      _yearController.text = vehicle.year?.toString() ?? '';
      _notesController.text = vehicle.notes ?? '';
    });
  }

  Future<void> _selectCustomer() async {
    final result = await Navigator.push<String?>(
      context,
      MaterialPageRoute(builder: (_) => const CustomerSearchScreen()),
    );
    if (result != null && mounted) {
      final db = context.read<AppDatabase>();
      final customer = await CustomerRepository(db).getCustomer(result);
      if (mounted) {
        setState(() {
          _selectedCustomerId = result;
          _selectedCustomerName = customer?.name;
        });
      }
    }
  }

  Future<void> _selectMachine() async {
    final result = await Navigator.push<String?>(
      context,
      MaterialPageRoute(builder: (_) => const MachineSearchScreen()),
    );
    if (result != null && mounted) {
      final db = context.read<AppDatabase>();
      final machine = await (db.select(db.machines)..where((m) => m.id.equals(result))).getSingleOrNull();
      if (mounted) {
        setState(() {
          _selectedMachineId = result;
          _selectedMachineName = machine == null ? null : '${machine.brand} ${machine.model}';
          _selectedColorId = null;
        });
        await _loadColorsForMachine(result);
      }
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    if (_selectedCustomerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose a customer first.')),
      );
      return;
    }
    if (_selectedMachineId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose a motorcycle model first.')),
      );
      return;
    }

    final yearText = _yearController.text.trim();
    final year = yearText.isEmpty ? null : int.tryParse(yearText);
    if (yearText.isNotEmpty && (year == null || year < 1970 || year > 2100)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid 4-digit year (e.g. 2023).')),
      );
      return;
    }

    setState(() => _saving = true);
    final db = context.read<AppDatabase>();
    final sync = context.read<SyncController>();
    final navigator = Navigator.of(context);
    final repo = VehicleRepository(db);

    try {
      final String? resultId;
      if (widget.vehicleId != null) {
        final ok = await repo.updateVehicle(
          id: widget.vehicleId!,
          customerId: _selectedCustomerId!,
          machineId: _selectedMachineId!,
          licensePlate: _opt(_licensePlateController),
          frameNumber: _opt(_frameNumberController),
          colorId: _selectedColorId,
          year: year,
          nickname: _opt(_nicknameController),
          notes: _opt(_notesController),
        );
        resultId = ok ? widget.vehicleId : null;
      } else {
        resultId = await repo.createVehicle(
          customerId: _selectedCustomerId!,
          machineId: _selectedMachineId!,
          licensePlate: _opt(_licensePlateController),
          frameNumber: _opt(_frameNumberController),
          colorId: _selectedColorId,
          year: year,
          nickname: _opt(_nicknameController),
          notes: _opt(_notesController),
        );
      }

      if (resultId != null) {
        sync.syncNow();
        navigator.pop(resultId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save vehicle: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDeleteDialog(
      context,
      title: 'Delete vehicle?',
      message: 'Delete this vehicle? Its past records will stay under the customer.',
    );
    if (!ok || !mounted) return;
    final db = context.read<AppDatabase>();
    final sync = context.read<SyncController>();
    final navigator = Navigator.of(context);
    await VehicleRepository(db).deleteVehicle(widget.vehicleId!);
    sync.syncNow();
    navigator.pop('deleted');
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.vehicleId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Vehicle' : 'Add Vehicle'),
        actions: [
          if (isEditing)
            IconButton(
              tooltip: 'Delete vehicle',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PickerCard(
                icon: Icons.person_outline,
                label: 'Customer *',
                value: _selectedCustomerName ?? (_selectedCustomerId != null ? 'Loading customer…' : null),
                placeholder: 'Tap to choose customer',
                onTap: _selectCustomer,
              ),
              const SizedBox(height: 12),
              _PickerCard(
                icon: Icons.two_wheeler_outlined,
                label: 'Motorcycle Model *',
                value: _selectedMachineName,
                placeholder: 'Tap to choose from catalog',
                onTap: _selectMachine,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _licensePlateController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'License Plate',
                  hintText: 'e.g. B 1234 XYZ',
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _frameNumberController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Frame / Serial Number',
                  helperText: 'Helps identify exact serial-split parts',
                ),
              ),
              const SizedBox(height: 14),
              if (_colors.isNotEmpty) ...[
                DropdownButtonFormField<String?>(
                  value: _selectedColorId,
                  decoration: const InputDecoration(labelText: 'Color (optional)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Not specified')),
                    for (final col in _colors)
                      DropdownMenuItem<String?>(value: col.id, child: Text('${col.code} · ${col.name}')),
                  ],
                  onChanged: (v) => setState(() => _selectedColorId = v),
                ),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _yearController,
                      decoration: const InputDecoration(
                        labelText: 'Year',
                        hintText: '2023',
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _nicknameController,
                      decoration: const InputDecoration(
                        labelText: 'Nickname (optional)',
                        hintText: 'e.g. Black PCX',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
                maxLines: 3,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check),
                label: Text(isEditing ? 'Save Vehicle' : 'Add Vehicle'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerCard extends StatelessWidget {
  const _PickerCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(icon, color: theme.colorScheme.primary),
        title: Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        subtitle: Text(
          value ?? placeholder,
          style: value != null
              ? theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)
              : theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/util/format.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../sync/sync_controller.dart';
import '../crm.dart';
import '../data/record_repository.dart';
import '../data/vehicle_repository.dart';

/// Screen for creating or editing a maintenance / purchase record.
class RecordEditScreen extends StatefulWidget {
  const RecordEditScreen({super.key, this.recordId, required this.customerId, this.vehicleId});

  final String? recordId;
  final String customerId;
  final String? vehicleId;

  @override
  State<RecordEditScreen> createState() => _RecordEditScreenState();
}

class _RecordEditScreenState extends State<RecordEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _invoiceNumberController = TextEditingController();
  final _totalAmountController = TextEditingController();
  final _notesController = TextEditingController();

  String _type = kMaintenanceRecordTypes.first;
  DateTime _date = DateTime.now();
  String? _selectedVehicleId;
  String? _selectedVehicleLabel;
  List<({String id, String label})> _customerVehicles = const [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedVehicleId = widget.vehicleId;
    _initData();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _invoiceNumberController.dispose();
    _totalAmountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String? _opt(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _initData() async {
    final db = context.read<AppDatabase>();
    final vehicleRepo = VehicleRepository(db);
    final vehicles = await vehicleRepo.getVehiclesForCustomer(widget.customerId);
    final options = <({String id, String label})>[];
    for (final v in vehicles) {
      options.add((id: v.id, label: await vehicleRepo.vehicleLabel(v)));
    }

    String? targetVehicleId = _selectedVehicleId;
    if (widget.recordId != null) {
      final record = await RecordRepository(db).getRecord(widget.recordId!);
      if (record != null && mounted) {
        targetVehicleId = record.customerVehicleId;
        _type = record.type;
        _date = DateTime.fromMillisecondsSinceEpoch(record.date);
        _descriptionController.text = record.description;
        _invoiceNumberController.text = record.invoiceNumber ?? '';
        _totalAmountController.text = record.totalAmount?.toString() ?? '';
        _notesController.text = record.notes ?? '';
      }
    }

    if (!mounted) return;
    String? label;
    if (targetVehicleId != null) {
      for (final opt in options) {
        if (opt.id == targetVehicleId) {
          label = opt.label;
          break;
        }
      }
    }

    setState(() {
      _customerVehicles = options;
      _selectedVehicleId = targetVehicleId;
      _selectedVehicleLabel = label;
    });
  }

  Future<void> _selectDate() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (pickedDate != null && mounted) {
      setState(() => _date = pickedDate);
    }
  }

  Future<void> _selectVehicle() async {
    if (_customerVehicles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No vehicles registered for this customer.')),
      );
      return;
    }

    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            const ListTile(
              title: Text('Select Vehicle', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            ListTile(
              leading: const Icon(Icons.block_outlined),
              title: const Text('None (counter purchase / no specific bike)'),
              selected: _selectedVehicleId == null,
              onTap: () => Navigator.pop(ctx, '__none__'),
            ),
            for (final v in _customerVehicles)
              ListTile(
                leading: const Icon(Icons.two_wheeler),
                title: Text(v.label),
                selected: _selectedVehicleId == v.id,
                trailing: _selectedVehicleId == v.id ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, v.id),
              ),
          ],
        ),
      ),
    );

    if (result == null || !mounted) return;
    if (result == '__none__') {
      setState(() {
        _selectedVehicleId = null;
        _selectedVehicleLabel = null;
      });
      return;
    }
    final chosen = _customerVehicles.firstWhere((v) => v.id == result);
    setState(() {
      _selectedVehicleId = chosen.id;
      _selectedVehicleLabel = chosen.label;
    });
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    final amountText = _totalAmountController.text.trim();
    final totalAmount = amountText.isEmpty ? null : int.tryParse(amountText);
    if (amountText.isNotEmpty && totalAmount == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Total amount must be a whole number (digits only).')),
      );
      return;
    }

    setState(() => _saving = true);
    final db = context.read<AppDatabase>();
    final sync = context.read<SyncController>();
    final navigator = Navigator.of(context);
    final repo = RecordRepository(db);

    try {
      final String? resultId;
      if (widget.recordId != null) {
        final ok = await repo.updateRecord(
          id: widget.recordId!,
          customerId: widget.customerId,
          customerVehicleId: _selectedVehicleId,
          type: _type,
          date: _date,
          description: _descriptionController.text.trim(),
          invoiceNumber: _opt(_invoiceNumberController),
          totalAmount: totalAmount,
          notes: _opt(_notesController),
        );
        resultId = ok ? widget.recordId : null;
      } else {
        resultId = await repo.createRecord(
          customerId: widget.customerId,
          customerVehicleId: _selectedVehicleId,
          type: _type,
          date: _date,
          description: _descriptionController.text.trim(),
          invoiceNumber: _opt(_invoiceNumberController),
          totalAmount: totalAmount,
          notes: _opt(_notesController),
        );
      }

      if (resultId != null) {
        sync.syncNow();
        navigator.pop(resultId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save record: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDeleteDialog(
      context,
      title: 'Delete record?',
      message: 'Delete this maintenance record? This cannot be undone from the app.',
    );
    if (!ok || !mounted) return;
    final db = context.read<AppDatabase>();
    final sync = context.read<SyncController>();
    final navigator = Navigator.of(context);
    await RecordRepository(db).deleteRecord(widget.recordId!);
    sync.syncNow();
    navigator.pop('deleted');
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.recordId != null;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Record' : 'New Record'),
        actions: [
          if (isEditing)
            IconButton(
              tooltip: 'Delete record',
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
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'service', label: Text('Service'), icon: Icon(Icons.build_outlined)),
                  ButtonSegment(value: 'purchase', label: Text('Purchase'), icon: Icon(Icons.shopping_bag_outlined)),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 14),

              // Date picker card
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(Icons.calendar_today_outlined, color: theme.colorScheme.primary),
                  title: Text('Date', style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  subtitle: Text(
                    formatDateShort(_date.millisecondsSinceEpoch),
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _selectDate,
                ),
              ),
              const SizedBox(height: 12),

              // Vehicle picker card
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(Icons.two_wheeler_outlined, color: theme.colorScheme.primary),
                  title: Text(
                    'Vehicle (optional)',
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  subtitle: Text(
                    _selectedVehicleLabel ??
                        (_customerVehicles.isEmpty ? 'No vehicles for this customer' : 'None — tap to select'),
                    style: _selectedVehicleLabel != null
                        ? theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)
                        : theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  trailing: _selectedVehicleId != null
                      ? IconButton(
                          tooltip: 'Clear vehicle',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            _selectedVehicleId = null;
                            _selectedVehicleLabel = null;
                          }),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _selectVehicle,
                ),
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Description *',
                  hintText: 'e.g. Oil change + front brake pad replacement',
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Description is required' : null,
                maxLines: 2,
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _invoiceNumberController,
                decoration: const InputDecoration(
                  labelText: 'Invoice Number (optional)',
                  hintText: 'e.g. INV-2026-001',
                ),
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _totalAmountController,
                decoration: const InputDecoration(
                  labelText: 'Total Amount (IDR, optional)',
                  prefixText: 'Rp ',
                  hintText: '150000',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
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
                label: Text(isEditing ? 'Save Changes' : 'Save Record'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

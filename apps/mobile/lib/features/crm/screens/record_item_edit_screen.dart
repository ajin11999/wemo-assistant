import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/util/format.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../search/data/lookup_repository.dart';
import '../../search/models.dart';
import '../../sync/sync_controller.dart';
import '../crm.dart';
import '../data/record_item_repository.dart';

/// Screen for creating or editing a maintenance record item, with an offline
/// catalog part picker and live warranty-expiry preview.
class RecordItemEditScreen extends StatefulWidget {
  const RecordItemEditScreen({super.key, this.itemId, required this.recordId});

  final String? itemId;
  final String recordId;

  @override
  State<RecordItemEditScreen> createState() => _RecordItemEditScreenState();
}

class _RecordItemEditScreenState extends State<RecordItemEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _brandController = TextEditingController();
  final _partNumberController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _unitPriceController = TextEditingController();
  final _notesController = TextEditingController();
  final _warrantyPeriodValueController = TextEditingController(text: '3');
  final _warrantyNotesController = TextEditingController();

  String _category = kMaintenanceItemCategories.first;
  String? _linkedPartId;
  String? _linkedPartNumberId;
  bool _hasWarranty = false;
  String _warrantyPeriodUnit = 'months';
  DateTime _warrantyStartDate = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.itemId != null) {
      _loadItem();
    }
  }

  @override
  void dispose() {
    _brandController.dispose();
    _partNumberController.dispose();
    _quantityController.dispose();
    _unitPriceController.dispose();
    _notesController.dispose();
    _warrantyPeriodValueController.dispose();
    _warrantyNotesController.dispose();
    super.dispose();
  }

  String? _opt(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _loadItem() async {
    final db = context.read<AppDatabase>();
    final item = await RecordItemRepository(db).getItem(widget.itemId!);
    if (item != null && mounted) {
      setState(() {
        _category = kMaintenanceItemCategories.contains(item.category)
            ? item.category
            : kMaintenanceItemCategories.last;
        _linkedPartId = item.partId;
        _linkedPartNumberId = item.partNumberId;
        _brandController.text = item.brand ?? '';
        _partNumberController.text = item.partNumber ?? '';
        _quantityController.text = item.quantity.toString();
        _unitPriceController.text = item.unitPrice?.toString() ?? '';
        _notesController.text = item.notes ?? '';
        _hasWarranty = item.hasWarranty;
        _warrantyPeriodValueController.text = (item.warrantyPeriodValue ?? 3).toString();
        _warrantyPeriodUnit = item.warrantyPeriodUnit ?? 'months';
        _warrantyStartDate = item.warrantyStartDate != null
            ? DateTime.fromMillisecondsSinceEpoch(item.warrantyStartDate!)
            : DateTime.now();
        _warrantyNotesController.text = item.warrantyNotes ?? '';
      });
    }
  }

  Future<void> _pickCatalogPart() async {
    final picked = await showModalBottomSheet<PartSearchResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CatalogPartPickerSheet(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _linkedPartId = picked.partId;
      if (picked.primaryNumber != null) {
        _partNumberController.text = picked.primaryNumber!;
      }
      if (_notesController.text.trim().isEmpty) {
        _notesController.text = picked.name;
      }
    });
  }

  Future<void> _selectWarrantyStartDate() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _warrantyStartDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (pickedDate != null && mounted) {
      setState(() => _warrantyStartDate = pickedDate);
    }
  }

  int? get _previewExpiryMs {
    if (!_hasWarranty) return null;
    final val = int.tryParse(_warrantyPeriodValueController.text.trim());
    if (val == null || val <= 0) return null;
    return calculateWarrantyExpiryMs(_warrantyStartDate.millisecondsSinceEpoch, val, _warrantyPeriodUnit);
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    final qty = int.tryParse(_quantityController.text.trim());
    if (qty == null || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quantity must be at least 1.')),
      );
      return;
    }

    final priceText = _unitPriceController.text.trim();
    final unitPrice = priceText.isEmpty ? null : int.tryParse(priceText);

    int? warrantyVal;
    if (_hasWarranty) {
      warrantyVal = int.tryParse(_warrantyPeriodValueController.text.trim());
      if (warrantyVal == null || warrantyVal <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid warranty duration (greater than 0).')),
        );
        return;
      }
    }

    setState(() => _saving = true);
    final db = context.read<AppDatabase>();
    final sync = context.read<SyncController>();
    final navigator = Navigator.of(context);
    final repo = RecordItemRepository(db);

    try {
      final String? resultId;
      if (widget.itemId != null) {
        final ok = await repo.updateItem(
          id: widget.itemId!,
          category: _category,
          partId: _linkedPartId,
          partNumberId: _linkedPartNumberId,
          partNumber: _opt(_partNumberController),
          brand: _opt(_brandController),
          quantity: qty,
          hasWarranty: _hasWarranty,
          warrantyPeriodValue: warrantyVal,
          warrantyPeriodUnit: _hasWarranty ? _warrantyPeriodUnit : null,
          warrantyStartDate: _hasWarranty ? _warrantyStartDate : null,
          warrantyNotes: _hasWarranty ? _opt(_warrantyNotesController) : null,
          unitPrice: unitPrice,
          notes: _opt(_notesController),
        );
        resultId = ok ? widget.itemId : null;
      } else {
        resultId = await repo.createItem(
          maintenanceRecordId: widget.recordId,
          category: _category,
          partId: _linkedPartId,
          partNumberId: _linkedPartNumberId,
          partNumber: _opt(_partNumberController),
          brand: _opt(_brandController),
          quantity: qty,
          hasWarranty: _hasWarranty,
          warrantyPeriodValue: warrantyVal,
          warrantyPeriodUnit: _hasWarranty ? _warrantyPeriodUnit : null,
          warrantyStartDate: _hasWarranty ? _warrantyStartDate : null,
          warrantyNotes: _hasWarranty ? _opt(_warrantyNotesController) : null,
          unitPrice: unitPrice,
          notes: _opt(_notesController),
        );
      }

      if (resultId != null) {
        sync.syncNow();
        navigator.pop(resultId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save item: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDeleteDialog(
      context,
      title: 'Delete item?',
      message: 'Remove this item from the maintenance record?',
    );
    if (!ok || !mounted) return;
    final db = context.read<AppDatabase>();
    final sync = context.read<SyncController>();
    final navigator = Navigator.of(context);
    await RecordItemRepository(db).deleteItem(widget.itemId!);
    sync.syncNow();
    navigator.pop('deleted');
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.itemId != null;
    final expiryPreview = _previewExpiryMs;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Item' : 'Add Item'),
        actions: [
          if (isEditing)
            IconButton(
              tooltip: 'Delete item',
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
              // Quick catalog lookup button
              OutlinedButton.icon(
                icon: const Icon(Icons.search),
                label: Text(_linkedPartId == null ? 'Pick part from offline catalog (optional)' : 'Change linked catalog part'),
                onPressed: _pickCatalogPart,
              ),
              const SizedBox(height: 14),

              DropdownButtonFormField<String>(
                value: _category,
                items: [
                  for (final c in kMaintenanceItemCategories)
                    DropdownMenuItem(value: c, child: Text(formatCategory(c))),
                ],
                onChanged: (v) => setState(() => _category = v ?? kMaintenanceItemCategories.first),
                decoration: const InputDecoration(labelText: 'Category *'),
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _partNumberController,
                decoration: const InputDecoration(
                  labelText: 'Part Number (optional)',
                  hintText: 'e.g. 6201 2RS or 12251-KVY-900',
                ),
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _brandController,
                decoration: const InputDecoration(
                  labelText: 'Brand (optional)',
                  hintText: 'e.g. Honda, NSK, Shell, Aspira',
                ),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _quantityController,
                      decoration: const InputDecoration(labelText: 'Qty *'),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      validator: (v) {
                        final qty = int.tryParse(v?.trim() ?? '');
                        if (qty == null || qty <= 0) return 'Min 1';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _unitPriceController,
                      decoration: const InputDecoration(
                        labelText: 'Unit Price (IDR)',
                        prefixText: 'Rp ',
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Warranty Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Includes Warranty', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Track expiry date for this part'),
                        value: _hasWarranty,
                        onChanged: (v) => setState(() => _hasWarranty = v),
                      ),
                      if (_hasWarranty) ...[
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _warrantyPeriodValueController,
                                decoration: const InputDecoration(labelText: 'Duration *'),
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                onChanged: (_) => setState(() {}),
                                validator: (v) {
                                  if (!_hasWarranty) return null;
                                  final n = int.tryParse(v?.trim() ?? '');
                                  if (n == null || n <= 0) return 'Required';
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                value: _warrantyPeriodUnit,
                                decoration: const InputDecoration(labelText: 'Unit'),
                                items: const [
                                  DropdownMenuItem(value: 'months', child: Text('Months')),
                                  DropdownMenuItem(value: 'days', child: Text('Days')),
                                ],
                                onChanged: (v) => setState(() => _warrantyPeriodUnit = v ?? 'months'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today_outlined, size: 18),
                          label: Text('Start date: ${formatDateShort(_warrantyStartDate.millisecondsSinceEpoch)}'),
                          onPressed: _selectWarrantyStartDate,
                        ),
                        if (expiryPreview != null) ...[
                          const SizedBox(height: 10),
                          InfoBanner(
                            icon: Icons.verified_user_outlined,
                            color: Colors.green.shade700,
                            title: 'Expires on ${formatDateShort(expiryPreview)}',
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _warrantyNotesController,
                          decoration: const InputDecoration(
                            labelText: 'Warranty Notes (optional)',
                            hintText: 'e.g. Covers defects only',
                          ),
                          maxLines: 2,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(labelText: 'Item Notes (optional)'),
                maxLines: 2,
              ),
              const SizedBox(height: 24),

              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check),
                label: Text(isEditing ? 'Save Item' : 'Add Item'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatalogPartPickerSheet extends StatefulWidget {
  const _CatalogPartPickerSheet();

  @override
  State<_CatalogPartPickerSheet> createState() => _CatalogPartPickerSheetState();
}

class _CatalogPartPickerSheetState extends State<_CatalogPartPickerSheet> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<PartSearchResult> _results = const [];
  bool _loading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () async {
      final q = v.trim();
      if (q.isEmpty) {
        if (mounted) setState(() => _results = const []);
        return;
      }
      setState(() => _loading = true);
      final res = await context.read<LookupRepository>().search(q);
      if (!mounted) return;
      setState(() {
        _results = res;
        _loading = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (context, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _controller,
                autofocus: true,
                onChanged: _onChanged,
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Search catalog part number, name, or alias…',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                      ? EmptyView(
                          icon: Icons.manage_search,
                          title: _controller.text.trim().isEmpty ? 'Search Offline Catalog' : 'No catalog matches',
                          subtitle: _controller.text.trim().isEmpty
                              ? 'Type a part number or name to link this record item to a catalog part.'
                              : 'You can close this sheet and enter the part number manually.',
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          itemCount: _results.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final r = _results[i];
                            return ListTile(
                              title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                              subtitle: Text(
                                [
                                  if (r.primaryNumber != null) r.primaryNumber!,
                                  if (r.machines != null) r.machines!,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => Navigator.pop(context, r),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

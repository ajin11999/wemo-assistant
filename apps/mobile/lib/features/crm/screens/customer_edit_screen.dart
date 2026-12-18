import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/widgets/ui_kit.dart';
import '../../sync/sync_controller.dart';
import '../data/customer_repository.dart';

/// Screen for creating or editing a customer.
class CustomerEditScreen extends StatefulWidget {
  const CustomerEditScreen({super.key, this.customerId});

  final String? customerId;

  @override
  State<CustomerEditScreen> createState() => _CustomerEditScreenState();
}

class _CustomerEditScreenState extends State<CustomerEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _phoneAltController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  final _notesController = TextEditingController();
  final _tagController = TextEditingController();

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.customerId != null) {
      _loadCustomer();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _phoneAltController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  String? _opt(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _loadCustomer() async {
    final db = context.read<AppDatabase>();
    final customer = await CustomerRepository(db).getCustomer(widget.customerId!);
    if (customer != null && mounted) {
      setState(() {
        _nameController.text = customer.name;
        _phoneController.text = customer.phone ?? '';
        _phoneAltController.text = customer.phoneAlt ?? '';
        _emailController.text = customer.email ?? '';
        _addressController.text = customer.address ?? '';
        _notesController.text = customer.notes ?? '';
        _tagController.text = customer.tag ?? '';
      });
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final db = context.read<AppDatabase>();
    final sync = context.read<SyncController>();
    final navigator = Navigator.of(context);
    final repo = CustomerRepository(db);

    try {
      final String? resultId;
      if (widget.customerId != null) {
        final ok = await repo.updateCustomer(
          id: widget.customerId!,
          name: _nameController.text.trim(),
          phone: _opt(_phoneController),
          phoneAlt: _opt(_phoneAltController),
          email: _opt(_emailController),
          address: _opt(_addressController),
          notes: _opt(_notesController),
          tag: _opt(_tagController),
        );
        resultId = ok ? widget.customerId : null;
      } else {
        resultId = await repo.createCustomer(
          name: _nameController.text.trim(),
          phone: _opt(_phoneController),
          phoneAlt: _opt(_phoneAltController),
          email: _opt(_emailController),
          address: _opt(_addressController),
          notes: _opt(_notesController),
          tag: _opt(_tagController),
        );
      }

      if (resultId != null) {
        sync.syncNow();
        navigator.pop(resultId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save customer: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDeleteDialog(
      context,
      title: 'Delete customer?',
      message: 'Delete "${_nameController.text.trim().isEmpty ? 'this customer' : _nameController.text.trim()}"? This cannot be undone from the app.',
    );
    if (!ok || !mounted) return;
    final db = context.read<AppDatabase>();
    final sync = context.read<SyncController>();
    final navigator = Navigator.of(context);
    await CustomerRepository(db).deleteCustomer(widget.customerId!);
    sync.syncNow();
    navigator.pop('deleted');
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.customerId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Customer' : 'New Customer'),
        actions: [
          if (isEditing)
            IconButton(
              tooltip: 'Delete customer',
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
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full Name *',
                  hintText: 'e.g. Budi Santoso',
                ),
                validator: (value) => value == null || value.trim().isEmpty ? 'Customer name is required' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(
                  labelText: 'Phone',
                  hintText: 'e.g. 0812-xxxx-xxxx',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phoneAltController,
                decoration: const InputDecoration(
                  labelText: 'Alternate Phone (optional)',
                  prefixIcon: Icon(Icons.phone_forwarded_outlined),
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: 'Email (optional)',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _tagController,
                decoration: const InputDecoration(
                  labelText: 'Tag (optional)',
                  hintText: 'e.g. Regular, Fleet, VIP',
                  prefixIcon: Icon(Icons.label_outline),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _addressController,
                decoration: const InputDecoration(labelText: 'Address (optional)'),
                maxLines: 2,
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
                label: Text(isEditing ? 'Save Changes' : 'Create Customer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

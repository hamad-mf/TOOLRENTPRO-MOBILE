import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/domain/session.dart';
import '../../data/customer_repository.dart';
import '../../domain/customer.dart';
import '../../domain/customer_logic.dart';
import '../providers/customer_provider.dart';

/// Add / edit customer (owner, manager, counter staff).
/// Name + mobile are the only required fields and the phone must
/// be unique in the shop. No ID proof (Hamad, 2026-12-22);
/// email/address/notes are optional.
class CustomerFormScreen extends ConsumerStatefulWidget {
  const CustomerFormScreen({super.key, required this.session, this.customer});

  final ShopSession session;

  /// Null = create.
  final Customer? customer;

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends ConsumerState<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _notes;

  late bool _active;
  bool _saving = false;

  bool get _isEdit => widget.customer != null;

  @override
  void initState() {
    super.initState();
    final customer = widget.customer;
    _name = TextEditingController(text: customer?.name ?? '');
    _phone = TextEditingController(text: customer?.phone ?? '');
    _email = TextEditingController(text: customer?.email ?? '');
    _address = TextEditingController(text: customer?.address ?? '');
    _notes = TextEditingController(text: customer?.notes ?? '');
    _active = customer?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final customer = Customer(
      id: widget.customer?.id ?? '',
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      phoneNormalized: normalizeIndianPhone(_phone.text) ?? '',
      email: _email.text.trim(),
      address: _address.text.trim(),
      notes: _notes.text.trim(),
      active: _active,
      totalRentals: widget.customer?.totalRentals ?? 0,
      outstandingAmount: widget.customer?.outstandingAmount ?? 0,
      createdBy: widget.customer?.createdBy ?? '',
      createdAt: widget.customer?.createdAt,
    );

    try {
      final repo = ref.read(customerRepositoryProvider);
      if (_isEdit) {
        await repo.updateCustomer(
          widget.session.shop.id,
          customer,
          updatedBy: widget.session.user.displayName,
        );
      } else {
        await repo.createCustomer(
          widget.session.shop.id,
          customer,
          createdBy: widget.session.user.displayName,
        );
      }
      if (mounted) {
        Navigator.pop(
          context,
          _isEdit ? 'Customer updated.' : 'Customer added.',
        );
      }
    } on CustomerException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Something went wrong. Try again.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Customer' : 'Add Customer')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Full name *',
                hintText: 'e.g. Ramesh Kumar',
              ),
              textCapitalization: TextCapitalization.words,
              validator: validateCustomerName,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _phone,
              decoration: const InputDecoration(
                labelText: 'Phone (mobile) *',
                hintText: 'e.g. 98765 43210',
                helperText: 'Must be unique in your shop',
              ),
              keyboardType: TextInputType.phone,
              validator: validateCustomerPhone,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email (optional)'),
              keyboardType: TextInputType.emailAddress,
              validator: validateCustomerEmail,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _address,
              decoration: const InputDecoration(
                labelText: 'Address (optional)',
              ),
              textCapitalization: TextCapitalization.words,
              maxLines: 2,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(
                labelText: 'Internal notes (optional)',
                hintText: 'Preferences, history, reminders',
                helperText: 'Not shown on invoices',
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active customer'),
              subtitle: const Text(
                'Inactive customers are hidden from new rentals',
              ),
              value: _active,
              onChanged: (value) => setState(() => _active = value),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save Customer'),
            ),
          ],
        ),
      ),
    );
  }
}

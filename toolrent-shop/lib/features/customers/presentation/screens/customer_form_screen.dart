import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/domain/session.dart';
import '../../data/customer_repository.dart';
import '../../domain/customer.dart';
import '../../domain/customer_logic.dart';
import '../providers/customer_provider.dart';

/// Add / edit customer (owner, manager, counter staff).
/// Phone is required and must be unique in the shop; the full ID
/// number is visible only here, masked everywhere else.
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
  late final TextEditingController _idNumber;
  late final TextEditingController _notes;

  late CustomerIdType _idType;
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
    _idNumber = TextEditingController(text: customer?.idNumber ?? '');
    _notes = TextEditingController(text: customer?.notes ?? '');
    _idType = customer?.idType ?? CustomerIdType.none;
    _active = customer?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _idNumber.dispose();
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
      idType: _idType,
      idNumber: _idType == CustomerIdType.none ? '' : _idNumber.text.trim(),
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
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              validator: validateCustomerEmail,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'Address'),
              textCapitalization: TextCapitalization.words,
              maxLines: 2,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<CustomerIdType>(
              initialValue: _idType,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'ID type'),
              items: [
                for (final type in CustomerIdType.values)
                  DropdownMenuItem(value: type, child: Text(type.label)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _idType = value);
              },
            ),
            if (_idType != CustomerIdType.none) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _idNumber,
                decoration: InputDecoration(
                  labelText: '${_idType.label} number',
                  helperText: 'Shown masked (last 4) outside this form',
                ),
                textCapitalization: TextCapitalization.characters,
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(
                labelText: 'Internal notes',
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

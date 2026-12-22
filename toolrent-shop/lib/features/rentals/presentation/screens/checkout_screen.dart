import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency.dart';
import '../../../auth/domain/session.dart';
import '../../../customers/data/customer_repository.dart';
import '../../../customers/domain/customer.dart';
import '../../../customers/domain/customer_logic.dart';
import '../../../customers/presentation/providers/customer_provider.dart';
import '../../../inventory/domain/inventory_logic.dart' show filterTools;
import '../../../inventory/domain/tool_item.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../inventory/presentation/widgets/tool_photo.dart';
import '../../data/rental_repository.dart';
import '../../domain/rental.dart';
import '../../domain/rental_logic.dart';
import '../providers/rental_provider.dart';

/// New rental checkout / booking.
///
/// Pick an available tool + a customer (existing, or the
/// name+mobile popup — which works even when the Customers feature
/// is OFF for the shop; the switch only hides the Customers tab /
/// register / history). A future start date creates a booking
/// (tool reserved); today/past starts billing (tool rented).
/// Backdated starts are allowed for forgotten entries and testing
/// overdue.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key, required this.session, this.initialTool});

  final ShopSession session;

  /// Pre-selected tool (from tool detail "Rent Out").
  final ToolItem? initialTool;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  final _rate = TextEditingController();
  final _deposit = TextEditingController();
  final _advance = TextEditingController();
  final _discount = TextEditingController();
  final _notes = TextEditingController();

  ToolItem? _tool;
  Customer? _customer;
  late DateTime _startAt;
  late DateTime _dueAt;
  bool _saving = false;
  String? _selectionError;

  bool get _isBooking {
    final today = DateTime.now();
    final startDay = DateTime(_startAt.year, _startAt.month, _startAt.day);
    return startDay.isAfter(DateTime(today.year, today.month, today.day));
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startAt = DateTime(now.year, now.month, now.day, now.hour, now.minute);
    _dueAt = DateTime(now.year, now.month, now.day + 1, 23, 59);
    _tool = widget.initialTool;
    if (_tool != null) _rate.text = _moneyText(_tool!.dailyRate);
    for (final controller in [_rate, _deposit, _advance, _discount]) {
      controller.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _rate.dispose();
    _deposit.dispose();
    _advance.dispose();
    _discount.dispose();
    _notes.dispose();
    super.dispose();
  }

  String _moneyText(double value) =>
      value == value.roundToDouble() ? '${value.toInt()}' : '$value';

  ChargeBreakdown? get _estimate {
    final rate = parseMoney(_rate.text);
    if (rate == null) return null;
    return calculateCharge(
      startAt: _startAt,
      endAt: _dueAt,
      dailyRate: rate,
      discount: parseMoney(_discount.text) ?? 0,
      amountPaid: parseMoney(_advance.text) ?? 0,
    );
  }

  Future<void> _save() async {
    setState(() => _selectionError = null);
    if (_tool == null || _customer == null) {
      setState(
        () => _selectionError =
            'Pick ${_tool == null ? 'a tool' : 'a customer'} to continue.',
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_dueAt.isBefore(
      DateTime(_startAt.year, _startAt.month, _startAt.day),
    )) {
      setState(() => _selectionError = 'Due date cannot be before start.');
      return;
    }
    setState(() => _saving = true);
    final tool = _tool!;
    final customer = _customer!;
    final draft = Rental(
      id: '',
      customerId: customer.id,
      customerName: customer.name,
      customerPhone: customer.phone,
      toolId: tool.id,
      toolName: tool.name,
      toolSerial: tool.serialNumber,
      toolPhotoUrl: tool.displayPhotoUrl,
      dailyRate: parseMoney(_rate.text) ?? tool.dailyRate,
      startAt: _startAt,
      dueAt: _dueAt,
      status: _isBooking ? RentalStatus.booked : RentalStatus.active,
      deposit: parseMoney(_deposit.text) ?? 0,
      discount: canGiveDiscount(widget.session.role)
          ? (parseMoney(_discount.text) ?? 0)
          : 0,
      advancePaid: parseMoney(_advance.text) ?? 0,
      notes: _notes.text.trim(),
    );
    try {
      final created = await ref
          .read(rentalRepositoryProvider)
          .createRental(
            widget.session.shop.id,
            draft,
            createdBy: widget.session.user.displayName,
          );
      if (mounted) {
        Navigator.pop(
          context,
          _isBooking
              ? 'Booking ${created.displayNumber} created — '
                    '"${tool.name}" reserved for ${customer.name}.'
              : 'Rental ${created.displayNumber} started — '
                    '"${tool.name}" rented to ${customer.name}.',
        );
      }
    } on RentalException catch (e) {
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
    final theme = Theme.of(context);
    final estimate = _estimate;
    final canDiscount = canGiveDiscount(widget.session.role);

    return Scaffold(
      appBar: AppBar(title: const Text('New Rental')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Tool *', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            _toolTile(context),
            const SizedBox(height: 20),
            Text('Customer *', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            _customerTile(context),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _dateField(
                    context,
                    label: 'Start date',
                    value: _startAt,
                    onPick: (picked) => setState(() {
                      _startAt = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        _startAt.hour,
                        _startAt.minute,
                      );
                      if (_dueAt.isBefore(_startAt)) {
                        _dueAt = DateTime(
                          picked.year,
                          picked.month,
                          picked.day + 1,
                          23,
                          59,
                        );
                      }
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _dateField(
                    context,
                    label: 'Due date',
                    value: _dueAt,
                    onPick: (picked) => setState(
                      () => _dueAt = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        23,
                        59,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_isBooking) ...[
              const SizedBox(height: 8),
              Text(
                'Future start = booking. The tool will be Reserved, '
                'billing starts when you check it out.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 20),
            TextFormField(
              controller: _rate,
              decoration: const InputDecoration(
                labelText: 'Daily rate (₹) *',
                prefixText: '₹ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final rate = parseMoney(value, emptyAsZero: false);
                if (rate == null) return 'Enter the daily rate';
                return null;
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _deposit,
                    decoration: const InputDecoration(
                      labelText: 'Deposit (₹)',
                      prefixText: '₹ ',
                      helperText: 'Refundable',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (v) => validateMoneyField(v, label: 'deposit'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _advance,
                    decoration: const InputDecoration(
                      labelText: 'Advance paid (₹)',
                      prefixText: '₹ ',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (v) => validateMoneyField(v, label: 'advance'),
                  ),
                ),
              ],
            ),
            if (canDiscount) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _discount,
                decoration: const InputDecoration(
                  labelText: 'Discount (₹)',
                  prefixText: '₹ ',
                  helperText: 'Owner/manager only',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (v) => validateMoneyField(v, label: 'discount'),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(
                labelText: 'Notes',
                hintText: 'Accessories given, condition, terms',
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 20),
            if (estimate != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Estimate',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _moneyRow(
                        context,
                        '${estimate.days} day(s) × '
                        '${formatRupees(parseMoney(_rate.text) ?? 0)}',
                        formatRupees(estimate.baseCharge),
                      ),
                      if (estimate.discount > 0)
                        _moneyRow(
                          context,
                          'Discount',
                          '−${formatRupees(estimate.discount)}',
                        ),
                      _moneyRow(
                        context,
                        'Estimated total',
                        formatRupees(estimate.totalCharge),
                        bold: true,
                      ),
                      if (estimate.amountPaid > 0)
                        _moneyRow(
                          context,
                          'Advance paid',
                          '−${formatRupees(estimate.amountPaid)}',
                        ),
                      _moneyRow(
                        context,
                        'Balance at return (est.)',
                        formatRupees(estimate.balanceDue),
                        bold: true,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Final charge is calculated on return by '
                        'actual days. Deposit is refundable and '
                        'held separately.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            if (_selectionError != null) ...[
              const SizedBox(height: 12),
              Text(
                _selectionError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _isBooking
                          ? Icons.event_outlined
                          : Icons.outbound_outlined,
                    ),
              label: Text(
                _saving
                    ? 'Saving…'
                    : _isBooking
                    ? 'Create Booking'
                    : 'Rent Out Tool',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _moneyRow(
    BuildContext context,
    String label,
    String value, {
    bool bold = false,
  }) {
    final style = bold
        ? Theme.of(
            context,
          ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold)
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }

  Widget _dateField(
    BuildContext context, {
    required String label,
    required DateTime value,
    required ValueChanged<DateTime> onPick,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(now.year - 1),
          lastDate: DateTime(now.year + 2),
        );
        if (picked != null) onPick(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_month_outlined),
        ),
        child: Text(
          formatRentalDate(value),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _toolTile(BuildContext context) {
    final tool = _tool;
    return Card(
      child: ListTile(
        leading: ToolPhoto(url: tool?.displayPhotoUrl, size: 48),
        title: Text(
          tool?.name ?? 'Select an available tool',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          tool == null
              ? 'Only Available tools can be rented'
              : '${tool.brandModel.isEmpty ? tool.serialNumber : tool.brandModel}'
                    ' • ${formatRupees(tool.dailyRate)}/day',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: TextButton(
          onPressed: _pickTool,
          child: Text(tool == null ? 'Select' : 'Change'),
        ),
      ),
    );
  }

  Widget _customerTile(BuildContext context) {
    final customer = _customer;
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text(customer?.initials ?? '?')),
        title: Text(
          customer?.name ?? 'Select a customer',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          customer == null
              ? 'Search existing or add name + mobile'
              : formatIndianPhone(customer.phone),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: TextButton(
          onPressed: _pickCustomer,
          child: Text(customer == null ? 'Select' : 'Change'),
        ),
      ),
    );
  }

  Future<void> _pickTool() async {
    final picked = await showModalBottomSheet<ToolItem>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ToolPickerSheet(),
    );
    if (picked != null && mounted) {
      setState(() {
        _tool = picked;
        _rate.text = _moneyText(picked.dailyRate);
        _selectionError = null;
      });
    }
  }

  Future<void> _pickCustomer() async {
    final picked = await showModalBottomSheet<Customer>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CustomerPickerSheet(session: widget.session),
    );
    if (picked != null && mounted) {
      setState(() {
        _customer = picked;
        _selectionError = null;
      });
    }
  }
}

/// Available-tools picker with search.
class _ToolPickerSheet extends ConsumerStatefulWidget {
  const _ToolPickerSheet();

  @override
  ConsumerState<_ToolPickerSheet> createState() => _ToolPickerSheetState();
}

class _ToolPickerSheetState extends ConsumerState<_ToolPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final toolsState = ref.watch(toolsProvider);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Select tool (Available only)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SearchBar(
                  hintText: 'Search name, serial, brand',
                  leading: const Icon(Icons.search),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: toolsState.when(
                  skipLoadingOnReload: true,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => const Center(
                    child: Text('Could not load tools. Try again.'),
                  ),
                  data: (tools) {
                    final available = filterTools(
                      tools,
                      query: _query,
                      status: ToolStatus.available,
                    );
                    if (available.isEmpty) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No available tools match. Add a tool or '
                            'free one up first.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }
                    return ListView.builder(
                      itemCount: available.length,
                      itemBuilder: (context, index) {
                        final tool = available[index];
                        return ListTile(
                          leading: ToolPhoto(
                            url: tool.displayPhotoUrl,
                            size: 48,
                          ),
                          title: Text(
                            tool.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              if (tool.brandModel.isNotEmpty) tool.brandModel,
                              if (tool.serialNumber.isNotEmpty)
                                tool.serialNumber,
                              '${formatRupees(tool.dailyRate)}/day',
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => Navigator.pop(context, tool),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Active-customer picker with search + add-customer popup.
/// Works regardless of the Customers feature switch.
class _CustomerPickerSheet extends ConsumerStatefulWidget {
  const _CustomerPickerSheet({required this.session});

  final ShopSession session;

  @override
  ConsumerState<_CustomerPickerSheet> createState() =>
      _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends ConsumerState<_CustomerPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final customersState = ref.watch(customersProvider);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Select customer',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SearchBar(
                  hintText: 'Search name or phone',
                  leading: const Icon(Icons.search),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: customersState.when(
                  skipLoadingOnReload: true,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => const Center(
                    child: Text('Could not load customers. Try again.'),
                  ),
                  data: (customers) {
                    final visible = filterCustomers(
                      customers,
                      query: _query,
                      status: CustomerStatusFilter.active,
                    );
                    if (visible.isEmpty) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No active customers match. Add the '
                            'customer below with name + mobile.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }
                    return ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final customer = visible[index];
                        return ListTile(
                          leading: CircleAvatar(child: Text(customer.initials)),
                          title: Text(
                            customer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(formatIndianPhone(customer.phone)),
                          onTap: () => Navigator.pop(context, customer),
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: _addCustomer,
                  icon: const Icon(Icons.person_add_outlined),
                  label: const Text('Add Customer (name + mobile)'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addCustomer() async {
    final created = await showDialog<Customer>(
      context: context,
      builder: (_) => AddCustomerDialog(session: widget.session),
    );
    if (created != null && mounted) Navigator.pop(context, created);
  }
}

/// Add-customer popup: name + mobile only, duplicate-phone checked,
/// auto-selected for the rental on save. Public for tests.
class AddCustomerDialog extends ConsumerStatefulWidget {
  const AddCustomerDialog({super.key, required this.session});

  final ShopSession session;

  @override
  ConsumerState<AddCustomerDialog> createState() => _AddCustomerDialogState();
}

class _AddCustomerDialogState extends ConsumerState<AddCustomerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final customer = Customer(
      id: '',
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      phoneNormalized: normalizeIndianPhone(_phone.text) ?? '',
    );
    try {
      final id = await ref
          .read(customerRepositoryProvider)
          .createCustomer(
            widget.session.shop.id,
            customer,
            createdBy: widget.session.user.displayName,
          );
      if (mounted) {
        Navigator.pop(
          context,
          Customer(
            id: id,
            name: customer.name,
            phone: customer.phone,
            phoneNormalized: customer.phoneNormalized,
          ),
        );
      }
    } on CustomerException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Something went wrong. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Customer'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                labelText: 'Mobile number *',
                hintText: 'e.g. 98765 43210',
              ),
              keyboardType: TextInputType.phone,
              validator: validateCustomerPhone,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Add & Select'),
        ),
      ],
    );
  }
}

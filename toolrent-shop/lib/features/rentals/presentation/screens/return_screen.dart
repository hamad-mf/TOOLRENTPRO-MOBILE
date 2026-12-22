import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency.dart';
import '../../../auth/domain/session.dart';
import '../../../inventory/domain/tool_item.dart';
import '../../../inventory/presentation/widgets/tool_photo.dart';
import '../../data/rental_repository.dart';
import '../../domain/rental.dart';
import '../../domain/rental_logic.dart';
import '../providers/rental_provider.dart';

/// Return flow: return date/time, other charges (damage etc.),
/// amount collected now, tool next status + condition, with a live
/// bill summary before confirming. Deposit is shown as held
/// separately (refundable, not auto-applied).
class ReturnScreen extends ConsumerStatefulWidget {
  const ReturnScreen({super.key, required this.session, required this.rental});

  final ShopSession session;
  final Rental rental;

  @override
  ConsumerState<ReturnScreen> createState() => _ReturnScreenState();
}

class _ReturnScreenState extends ConsumerState<ReturnScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otherCharges = TextEditingController();
  final _collected = TextEditingController();

  late DateTime _returnedAt;
  ToolStatus _nextStatus = ToolStatus.available;
  ToolCondition _condition = ToolCondition.good;
  bool _collectedEdited = false;
  bool _syncingCollected = false;
  bool _saving = false;

  Rental get _rental => widget.rental;

  ChargeBreakdown get _bill => calculateCharge(
    startAt: _rental.startAt,
    endAt: _returnedAt,
    dailyRate: _rental.dailyRate,
    discount: _rental.discount,
    otherCharges: parseMoney(_otherCharges.text) ?? 0,
    amountPaid: _rental.amountPaid,
  );

  @override
  void initState() {
    super.initState();
    _returnedAt = DateTime.now();
    _syncCollected();
    _otherCharges.addListener(() {
      setState(_syncCollected);
    });
    _collected.addListener(() {
      if (!_syncingCollected && mounted) setState(() {});
    });
  }

  /// Prefill "collect now" with the full balance until the user
  /// edits it (partial collection stays one edit away).
  void _syncCollected() {
    if (_collectedEdited) return;
    final balance = _bill.balanceDue;
    _syncingCollected = true;
    _collected.text = balance == balance.roundToDouble()
        ? '${balance.toInt()}'
        : '$balance';
    _syncingCollected = false;
  }

  @override
  void dispose() {
    _otherCharges.dispose();
    _collected.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final collected = parseMoney(_collected.text) ?? 0;
    if (collected > 0) {
      final error = validateCollection(collected, _bill.balanceDue);
      if (error != null) {
        _showError(error);
        return;
      }
    }
    setState(() => _saving = true);
    try {
      final settled = await ref
          .read(rentalRepositoryProvider)
          .returnRental(
            widget.session.shop.id,
            _rental,
            returnedAt: _returnedAt,
            otherCharges: parseMoney(_otherCharges.text) ?? 0,
            collectedNow: collected,
            toolNextStatus: _nextStatus,
            condition: _condition,
            returnedBy: widget.session.user.displayName,
          );
      if (mounted) {
        Navigator.pop(
          context,
          'Tool returned. Final charge '
          '${formatRupees(settled.totalCharge)}'
          '${settled.balanceDue > 0 ? ', balance ${formatRupees(settled.balanceDue)} to collect' : ', fully paid'}.',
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
    final bill = _bill;
    final collected = parseMoney(_collected.text) ?? 0;
    final balanceAfter = roundMoney(
      bill.balanceDue - collected < 0 ? 0 : bill.balanceDue - collected,
    );

    return Scaffold(
      appBar: AppBar(title: Text('Return ${_rental.displayNumber}')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: ToolPhoto(url: _rental.toolPhotoUrl, size: 48),
                title: Text(
                  _rental.toolName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${_rental.customerName} • out '
                  '${formatRentalDateTime(_rental.startAt)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(height: 20),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickReturnDateTime,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Return date & time',
                  suffixIcon: Icon(Icons.calendar_month_outlined),
                ),
                child: Text(formatRentalDateTime(_returnedAt)),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _otherCharges,
              decoration: const InputDecoration(
                labelText: 'Other charges (₹)',
                prefixText: '₹ ',
                helperText: 'Damage, missing accessories, etc.',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (v) => validateMoneyField(v, label: 'other charges'),
            ),
            const SizedBox(height: 20),
            Text('Tool after return', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Available'),
                  selected: _nextStatus == ToolStatus.available,
                  onSelected: (_) =>
                      setState(() => _nextStatus = ToolStatus.available),
                ),
                ChoiceChip(
                  label: const Text('Maintenance'),
                  selected: _nextStatus == ToolStatus.maintenance,
                  onSelected: (_) =>
                      setState(() => _nextStatus = ToolStatus.maintenance),
                ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<ToolCondition>(
              initialValue: _condition,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Condition now'),
              items: [
                for (final condition in ToolCondition.values)
                  DropdownMenuItem(
                    value: condition,
                    child: Text(condition.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _condition = value);
              },
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bill summary',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _row(
                      context,
                      '${bill.days} day(s) × '
                      '${formatRupees(_rental.dailyRate)}',
                      formatRupees(bill.baseCharge),
                    ),
                    if (bill.discount > 0)
                      _row(
                        context,
                        'Discount',
                        '−${formatRupees(bill.discount)}',
                      ),
                    if (bill.otherCharges > 0)
                      _row(
                        context,
                        'Other charges',
                        formatRupees(bill.otherCharges),
                      ),
                    _row(
                      context,
                      'Total charge',
                      formatRupees(bill.totalCharge),
                      bold: true,
                    ),
                    if (_rental.amountPaid > 0)
                      _row(
                        context,
                        'Already paid (advance/payments)',
                        '−${formatRupees(_rental.amountPaid)}',
                      ),
                    _row(
                      context,
                      'Balance to collect',
                      formatRupees(bill.balanceDue),
                      bold: true,
                    ),
                    if (bill.excessPaid > 0)
                      _row(
                        context,
                        'Excess paid — refund customer',
                        formatRupees(bill.excessPaid),
                      ),
                    if (_rental.deposit > 0) ...[
                      const Divider(),
                      _row(
                        context,
                        'Deposit held (refund separately)',
                        formatRupees(_rental.deposit),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _collected,
              decoration: const InputDecoration(
                labelText: 'Amount collected now (₹)',
                prefixText: '₹ ',
                helperText: 'Leave less for partial payment',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => _collectedEdited = true,
              validator: (v) => validateMoneyField(v, label: 'amount'),
            ),
            if (balanceAfter > 0) ...[
              const SizedBox(height: 8),
              Text(
                'Balance after this collection: '
                '${formatRupees(balanceAfter)} (stays on the rental)',
                style: theme.textTheme.bodySmall,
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
                  : const Icon(Icons.assignment_turned_in_outlined),
              label: Text(_saving ? 'Saving…' : 'Confirm Return'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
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

  Future<void> _pickReturnDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _returnedAt,
      firstDate: DateTime(
        _rental.startAt.year,
        _rental.startAt.month,
        _rental.startAt.day,
      ),
      lastDate: DateTime(now.year + 1),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_returnedAt),
    );
    if (!mounted) return;
    setState(() {
      _returnedAt = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _returnedAt.hour,
        time?.minute ?? _returnedAt.minute,
      );
      _syncCollected();
    });
  }
}

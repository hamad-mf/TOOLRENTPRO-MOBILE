import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../../customers/domain/customer_logic.dart'
    show formatIndianPhone, normalizeIndianPhone;
import '../../../inventory/presentation/widgets/tool_photo.dart';
import '../../../invoice/data/invoice_pdf.dart';
import '../../../invoice/domain/invoice_data.dart';
import '../../data/rental_repository.dart';
import '../../domain/rental.dart';
import '../../domain/rental_logic.dart';
import '../providers/rental_provider.dart';
import 'return_screen.dart';

/// Rental detail: snapshots, dates, money summary, payments, and
/// status/role actions — Return (active), Check Out (booked),
/// Cancel, Record Payment when a balance is open.
class RentalDetailScreen extends ConsumerWidget {
  const RentalDetailScreen({
    super.key,
    required this.session,
    required this.rentalId,
  });

  final ShopSession session;
  final String rentalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rentalsState = ref.watch(rentalsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Rental')),
      body: rentalsState.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load rental',
          message: 'Check your connection and try again.',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(rentalsProvider),
        ),
        data: (rentals) {
          final rental = rentals.where((r) => r.id == rentalId).firstOrNull;
          if (rental == null) {
            return const EmptyState(
              icon: Icons.assignment_outlined,
              title: 'Rental not found',
              message: 'This rental may have been deleted.',
            );
          }
          return _body(context, ref, rental);
        },
      ),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, Rental rental) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final role = session.role;
    final canProcess = canProcessRentals(role);
    final overdue = rental.isOverdueAt(now);
    final dueBadge = dueBadgeLabel(rental, now);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ToolPhoto(url: rental.toolPhotoUrl, size: 72),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rental.toolName.isEmpty ? '(tool)' : rental.toolName,
                    style: theme.textTheme.headlineSmall,
                  ),
                  Text(
                    'Rental ${rental.displayNumber}'
                    '${rental.toolSerial.isEmpty ? '' : ' • ${rental.toolSerial}'}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      ToolStatusChip(
                        label: rentalStatusLabel(rental, now),
                        color: rentalStatusColor(rental, dark: dark, now: now),
                      ),
                      if (dueBadge != null)
                        ToolStatusChip(
                          label: dueBadge,
                          color: overdue
                              ? (dark ? AppColors.errorDark : AppColors.error)
                              : (dark
                                    ? AppColors.warningDark
                                    : AppColors.warning),
                        ),
                      ToolStatusChip(
                        label: rental.paymentStatus.label,
                        color: rental.paymentStatus == PaymentStatus.paid
                            ? (dark ? AppColors.successDark : AppColors.success)
                            : (dark
                                  ? AppColors.warningDark
                                  : AppColors.warning),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(rental.customerName),
                subtitle: Text(formatIndianPhone(rental.customerPhone)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Call customer',
                      icon: const Icon(Icons.call_outlined),
                      onPressed: () => _call(context, rental),
                    ),
                    IconButton(
                      tooltip: 'WhatsApp customer',
                      icon: const Icon(Icons.chat_outlined),
                      onPressed: () => _whatsApp(context, rental),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              _row(context, 'Start', formatRentalDateTime(rental.startAt)),
              _row(context, 'Due', formatRentalDateTime(rental.dueAt)),
              if (rental.returnedAt != null)
                _row(
                  context,
                  'Returned',
                  formatRentalDateTime(rental.returnedAt),
                ),
              _row(
                context,
                'Daily rate',
                '${formatRupees(rental.dailyRate)}/day',
                last: rental.notes.isEmpty,
              ),
              if (rental.notes.isNotEmpty)
                _row(context, 'Notes', rental.notes, last: true),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rental.status == RentalStatus.returned
                      ? 'Final bill'
                      : 'Money (estimate until return)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                _moneyRow(
                  context,
                  rental.status == RentalStatus.returned
                      ? 'Total charge'
                      : 'Estimated total',
                  formatRupees(rental.totalCharge),
                  bold: true,
                ),
                if (rental.discount > 0)
                  _moneyRow(
                    context,
                    'Discount included',
                    '−${formatRupees(rental.discount)}',
                  ),
                if (rental.otherCharges > 0)
                  _moneyRow(
                    context,
                    'Other charges included',
                    formatRupees(rental.otherCharges),
                  ),
                _moneyRow(
                  context,
                  'Paid so far',
                  formatRupees(rental.amountPaid),
                ),
                _moneyRow(
                  context,
                  'Balance due',
                  formatRupees(rental.balanceDue),
                  bold: true,
                ),
                if (rental.status == RentalStatus.cancelled &&
                    rental.amountPaid > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Cancelled — ${formatRupees(rental.amountPaid)} '
                      'collected may need refunding to the customer.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (rental.payments.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Payments', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < rental.payments.length; i++) ...[
                  ListTile(
                    leading: const Icon(Icons.payments_outlined),
                    title: Text(formatRupees(rental.payments[i].amount)),
                    subtitle: Text(
                      [
                        formatRentalDateTime(rental.payments[i].at),
                        if (rental.payments[i].note.isNotEmpty)
                          rental.payments[i].note,
                        if (rental.payments[i].by.isNotEmpty)
                          'by ${rental.payments[i].by}',
                      ].join(' • '),
                    ),
                  ),
                  if (i < rental.payments.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Created by ${rental.createdBy.isEmpty ? '—' : rental.createdBy}'
          '${rental.createdAt == null ? '' : ' • ${formatRentalDateTime(rental.createdAt)}'}'
          '${rental.returnedBy.isEmpty ? '' : '\nReturned by ${rental.returnedBy}'}'
          '${rental.cancelledBy.isEmpty ? '' : '\nCancelled by ${rental.cancelledBy}'}',
          style: theme.textTheme.bodySmall,
        ),
        if (canGenerateInvoice(
          role: role,
          features: session.shop.features,
          status: rental.status,
        )) ...[
          const SizedBox(height: 24),
          _InvoiceButtons(
            isEstimate: rental.status != RentalStatus.returned,
            invoice: () => _invoice(rental),
          ),
        ],
        if (canProcess) ...[
          const SizedBox(height: 24),
          if (rental.status == RentalStatus.active)
            FilledButton.icon(
              onPressed: () => _openReturn(context, rental),
              icon: const Icon(Icons.assignment_turned_in_outlined),
              label: const Text('Return Tool'),
            ),
          if (rental.status == RentalStatus.booked)
            FilledButton.icon(
              onPressed: () => _activate(context, ref, rental),
              icon: const Icon(Icons.outbound_outlined),
              label: const Text('Check Out Booking'),
            ),
          if (rental.balanceDue > 0 &&
              rental.status != RentalStatus.cancelled) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _recordPayment(context, ref, rental),
              icon: const Icon(Icons.payments_outlined),
              label: Text(
                'Record Payment (${formatRupees(rental.balanceDue)} due)',
              ),
            ),
          ],
          if ((rental.status == RentalStatus.booked &&
                  canCancelBooking(role)) ||
              (rental.status == RentalStatus.active &&
                  canCancelActiveRental(role))) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _cancel(context, ref, rental),
              icon: const Icon(Icons.cancel_outlined),
              label: Text(
                rental.status == RentalStatus.booked
                    ? 'Cancel Booking'
                    : 'Cancel Rental',
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool last = false,
  }) {
    return Column(
      children: [
        ListTile(title: Text(label), subtitle: Text(value)),
        if (!last) const Divider(height: 1),
      ],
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

  InvoiceData _invoice(Rental rental) => buildInvoice(
    rental: rental,
    shop: session.shop,
    supportEmail: session.settings.supportEmail,
    generatedAt: DateTime.now(),
  );

  Future<void> _openReturn(BuildContext context, Rental rental) async {
    final message = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ReturnScreen(session: session, rental: rental),
      ),
    );
    if (message != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _activate(
    BuildContext context,
    WidgetRef ref,
    Rental rental,
  ) async {
    final confirmed = await _confirm(
      context,
      title: 'Check out booking?',
      body:
          'Issue "${rental.toolName}" to ${rental.customerName} now '
          'and start billing? Due ${formatRentalDate(rental.dueAt)}'
          '${rental.dueAt.isBefore(DateTime.now()) ? ' (already past — due resets to tomorrow)' : ''}.',
      confirmLabel: 'Check Out',
    );
    if (!confirmed || !context.mounted) return;
    await _run(
      context,
      () => ref
          .read(rentalRepositoryProvider)
          .activateRental(
            session.shop.id,
            rental,
            updatedBy: session.user.displayName,
          ),
      'Rental ${rental.displayNumber} is now active.',
    );
  }

  Future<void> _cancel(
    BuildContext context,
    WidgetRef ref,
    Rental rental,
  ) async {
    final confirmed = await _confirm(
      context,
      title: rental.status == RentalStatus.booked
          ? 'Cancel booking?'
          : 'Cancel rental?',
      body:
          '"${rental.toolName}" goes back to Available.'
          '${rental.amountPaid > 0 ? ' ${formatRupees(rental.amountPaid)} was collected — refund the customer separately.' : ''}',
      confirmLabel: 'Cancel Rental',
    );
    if (!confirmed || !context.mounted) return;
    await _run(
      context,
      () => ref
          .read(rentalRepositoryProvider)
          .cancelRental(
            session.shop.id,
            rental,
            cancelledBy: session.user.displayName,
          ),
      'Rental ${rental.displayNumber} cancelled.',
    );
  }

  Future<void> _recordPayment(
    BuildContext context,
    WidgetRef ref,
    Rental rental,
  ) async {
    final result = await showDialog<({double amount, String note})>(
      context: context,
      builder: (_) => _RecordPaymentDialog(balanceDue: rental.balanceDue),
    );
    if (result == null || !context.mounted) return;
    await _run(
      context,
      () => ref
          .read(rentalRepositoryProvider)
          .recordPayment(
            session.shop.id,
            rental,
            amount: result.amount,
            note: result.note,
            receivedBy: session.user.displayName,
          ),
      'Payment of ${formatRupees(result.amount)} recorded.',
    );
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String confirmLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String successMessage,
  ) async {
    try {
      await action();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(successMessage)));
      }
    } on RentalException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Something went wrong. Try again.')),
        );
      }
    }
  }

  String? _dialNumber(Rental rental) =>
      normalizeIndianPhone(rental.customerPhone);

  Future<void> _call(BuildContext context, Rental rental) async {
    final number = _dialNumber(rental);
    final ok = number != null && await launchUrl(Uri.parse('tel:+91$number'));
    if (!ok && context.mounted) _launchFailed(context, rental);
  }

  Future<void> _whatsApp(BuildContext context, Rental rental) async {
    final number = _dialNumber(rental);
    final ok =
        number != null &&
        await launchUrl(
          Uri.parse('https://wa.me/91$number'),
          mode: LaunchMode.externalApplication,
        );
    if (!ok && context.mounted) _launchFailed(context, rental);
  }

  void _launchFailed(BuildContext context, Rental rental) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Could not open dialer/WhatsApp. Number: '
          '${formatIndianPhone(rental.customerPhone)}',
        ),
      ),
    );
  }
}

class _RecordPaymentDialog extends StatefulWidget {
  const _RecordPaymentDialog({required this.balanceDue});

  final double balanceDue;

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    final balance = widget.balanceDue;
    _amount = TextEditingController(
      text: balance == balance.roundToDouble()
          ? '${balance.toInt()}'
          : '$balance',
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record Payment'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Balance due: ${formatRupees(widget.balanceDue)}'),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              decoration: const InputDecoration(
                labelText: 'Amount received (₹) *',
                prefixText: '₹ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final amount = parseMoney(value, emptyAsZero: false);
                if (amount == null) return 'Enter the amount received';
                return validateCollection(amount, widget.balanceDue);
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'Note',
                hintText: 'Cash, UPI, etc.',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, (
              amount: parseMoney(_amount.text) ?? 0,
              note: _note.text.trim(),
            ));
          },
          child: const Text('Record'),
        ),
      ],
    );
  }
}

/// Share / print invoice actions with a busy state while the PDF
/// generates; failures surface as a SnackBar, never silent.
class _InvoiceButtons extends StatefulWidget {
  const _InvoiceButtons({required this.isEstimate, required this.invoice});

  final bool isEstimate;
  final InvoiceData Function() invoice;

  @override
  State<_InvoiceButtons> createState() => _InvoiceButtonsState();
}

class _InvoiceButtonsState extends State<_InvoiceButtons> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(InvoiceData) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action(widget.invoice());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not generate the invoice PDF. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spinner = SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : () => _run(shareInvoicePdf),
            icon: _busy ? spinner : const Icon(Icons.share_outlined),
            label: Text(
              _busy
                  ? 'Generating…'
                  : widget.isEstimate
                  ? 'Share Estimate'
                  : 'Share Invoice',
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _run(printInvoicePdf),
            icon: const Icon(Icons.print_outlined),
            label: const Text('Print / Save PDF'),
          ),
        ),
      ],
    );
  }
}

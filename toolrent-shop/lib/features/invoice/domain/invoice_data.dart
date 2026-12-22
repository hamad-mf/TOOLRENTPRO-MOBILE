import '../../auth/domain/app_user.dart';
import '../../auth/domain/shop.dart';
import '../../customers/domain/customer_logic.dart' show formatIndianPhone;
import '../../rentals/domain/rental.dart';
import '../../rentals/domain/rental_logic.dart';

/// Pure invoice content builder. The PDF renderer only lays this
/// out, so every number/line is unit-tested without the pdf package.
///
/// Amounts use the ₹ glyph — the invoice PDF embeds subsetted
/// Noto Sans (see invoice_pdf.dart), so Unicode renders correctly.
class InvoiceLine {
  const InvoiceLine(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;
}

class InvoiceData {
  const InvoiceData({
    required this.shopName,
    required this.systemName,
    this.shopPhone = '',
    this.shopEmail = '',
    required this.title,
    required this.isEstimate,
    required this.fileName,
    required this.metaLines,
    required this.customerLines,
    required this.toolLines,
    required this.chargeLines,
    required this.paymentLines,
    required this.footerLines,
  });

  final String shopName;
  final String systemName;

  /// Shop contact shown under the shop name; empty = omitted
  /// (shops created before contact fields existed).
  final String shopPhone;
  final String shopEmail;

  /// "Rental Invoice" or "Rental Estimate" (not yet returned).
  final String title;
  final bool isEstimate;
  final String fileName;
  final List<InvoiceLine> metaLines;
  final List<InvoiceLine> customerLines;
  final List<InvoiceLine> toolLines;
  final List<InvoiceLine> chargeLines;
  final List<InvoiceLine> paymentLines;
  final List<String> footerLines;
}

/// "₹1,00,000" Indian grouping, paise only when non-zero.
String formatInvoiceAmount(num amount) {
  final negative = amount < 0;
  final absolute = amount.abs();
  final rupees = absolute.floor();
  final paise = ((absolute - rupees) * 100).round();
  final digits = rupees.toString();
  String grouped;
  if (digits.length <= 3) {
    grouped = digits;
  } else {
    final lastThree = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    grouped = '${parts.join(',')},$lastThree';
  }
  final paisePart = paise == 0 ? '' : '.${paise.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}₹$grouped$paisePart';
}

/// Whether the Generate Invoice action shows: pdfInvoicing feature
/// on, rental not cancelled, and a role that processes rentals
/// (floor staff never see money).
bool canGenerateInvoice({
  required UserRole role,
  required List<ShopFeature> features,
  required RentalStatus status,
}) =>
    features.contains(ShopFeature.pdfInvoicing) &&
    status != RentalStatus.cancelled &&
    canProcessRentals(role);

InvoiceData buildInvoice({
  required Rental rental,
  required Shop shop,
  required String supportEmail,
  required DateTime generatedAt,
}) {
  final isEstimate = rental.status != RentalStatus.returned;
  final endAt = rental.returnedAt ?? rental.dueAt;
  final days = billedDays(rental.startAt, endAt);
  final baseCharge = roundMoney(days * rental.dailyRate);
  final number = rental.rentalNumber.toString().padLeft(6, '0');

  return InvoiceData(
    shopName: shop.name.trim().isEmpty ? shop.displayName : shop.name,
    systemName: shop.systemName.trim(),
    shopPhone: shop.hasPhone ? formatIndianPhone(shop.phone) : '',
    shopEmail: shop.email.trim(),
    title: isEstimate ? 'Rental Estimate' : 'Rental Invoice',
    isEstimate: isEstimate,
    fileName: 'invoice-$number.pdf',
    metaLines: [
      InvoiceLine('Invoice #', number, bold: true),
      InvoiceLine('Date', formatRentalDate(generatedAt)),
      InvoiceLine('Status', rental.status.label),
    ],
    customerLines: [
      InvoiceLine('Customer', rental.customerName, bold: true),
      if (rental.customerPhone.trim().isNotEmpty)
        InvoiceLine('Phone', rental.customerPhone),
    ],
    toolLines: [
      InvoiceLine('Tool', rental.toolName, bold: true),
      if (rental.toolSerial.trim().isNotEmpty)
        InvoiceLine('Serial', rental.toolSerial),
      InvoiceLine('Checkout', formatRentalDateTime(rental.startAt)),
      InvoiceLine('Due', formatRentalDateTime(rental.dueAt)),
      if (rental.returnedAt != null)
        InvoiceLine('Returned', formatRentalDateTime(rental.returnedAt)),
      InvoiceLine('Billed days', '$days'),
    ],
    chargeLines: [
      InvoiceLine(
        'Daily rate (${formatInvoiceAmount(rental.dailyRate)} x $days day(s))',
        formatInvoiceAmount(baseCharge),
      ),
      if (rental.discount > 0)
        InvoiceLine('Discount', '-${formatInvoiceAmount(rental.discount)}'),
      if (rental.otherCharges > 0)
        InvoiceLine('Other charges', formatInvoiceAmount(rental.otherCharges)),
      InvoiceLine(
        isEstimate ? 'Estimated total' : 'Total charge',
        formatInvoiceAmount(rental.totalCharge),
        bold: true,
      ),
      InvoiceLine('Paid', formatInvoiceAmount(rental.amountPaid)),
      InvoiceLine(
        'Balance due',
        formatInvoiceAmount(rental.balanceDue),
        bold: true,
      ),
    ],
    paymentLines: [
      for (final payment in rental.payments)
        InvoiceLine(
          '${formatRentalDate(payment.at)}'
          '${payment.note.trim().isEmpty ? '' : ' - ${payment.note.trim()}'}'
          '${payment.by.trim().isEmpty ? '' : ' (by ${payment.by.trim()})'}',
          formatInvoiceAmount(payment.amount),
        ),
    ],
    footerLines: [
      'Thank you for your business!',
      if (supportEmail.trim().isNotEmpty) 'Support: ${supportEmail.trim()}',
      'Computer-generated invoice, no signature required.',
    ],
  );
}

class InvoiceItem {
  final String name;
  final int price;
  final int qty;
  const InvoiceItem({required this.name, required this.price, required this.qty});

  int get subtotal => price * qty;
}

class Invoice {
  final String id;
  final String number;
  final String status; // unpaid | paid | void
  final String? method; // cash | transfer | qris | debit
  final int total;
  final String? voidReason;
  final DateTime? paidAt;
  final DateTime createdAt;
  final List<InvoiceItem> items;

  /// Hanya terisi pada tampilan klinik.
  final String? patientName;
  final String? appointmentId;
  const Invoice({
    required this.id,
    required this.number,
    required this.status,
    this.method,
    required this.total,
    this.voidReason,
    this.paidAt,
    required this.createdAt,
    this.items = const [],
    this.patientName,
    this.appointmentId,
  });

  factory Invoice.fromRow(Map<String, dynamic> r, List<InvoiceItem> items) => Invoice(
    id: r['id'] as String,
    number: r['number'] as String,
    status: r['status'] as String,
    method: r['method'] as String?,
    total: (r['total'] as num).toInt(),
    voidReason: r['void_reason'] as String?,
    paidAt: r['paid_at'] == null ? null : DateTime.parse(r['paid_at'] as String).toUtc(),
    createdAt: DateTime.parse(r['created_at'] as String).toUtc(),
    items: items,
    patientName: r['patient_name'] as String?,
    appointmentId: r['appointment_id'] as String?,
  );
}

const paymentMethodLabels = {'cash': 'Tunai', 'transfer': 'Transfer', 'qris': 'QRIS', 'debit': 'Debit'};

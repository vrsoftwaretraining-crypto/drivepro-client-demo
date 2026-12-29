// Developed by @Ramana Code Softwares

import 'package:file_saver/file_saver.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Creates a PDF only when the admin explicitly requests a receipt download.
class PaymentReceiptService {
  PaymentReceiptService._();

  static Future<void> download({
    required String schoolName,
    required String recipientName,
    required String paymentType,
    required DateTime paymentDate,
    required double amount,
    required String transactionNumber,
    String paymentMethod = '',
    String period = '',
  }) async {
    final school = schoolName.trim().isEmpty ? 'Driving School' : schoolName.trim();
    final transaction = transactionNumber.trim().isEmpty ? 'Not provided' : transactionNumber.trim();
    final doc = pw.Document();
   await initializeDateFormatting('en_GB');

final dateText = DateFormat(
  'dd MMM yyyy, HH:mm',
  'en_GB',
  ).format(paymentDate);

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(42),
      build: (context) => pw.Container(
        padding: const pw.EdgeInsets.all(28),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.blueGrey, width: 1.5), borderRadius: pw.BorderRadius.circular(10)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Text(school, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900)),
          pw.SizedBox(height: 7),
          pw.Text('PAYMENT RECEIPT', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, letterSpacing: 2, color: PdfColors.blueGrey700)),
          pw.SizedBox(height: 22),
          pw.Divider(color: PdfColors.blueGrey300),
          _row('Payment for', paymentType),
          _row('Name', recipientName),
          _row('Payment date', dateText),
          _row('Amount paid', 'GBP ${amount.toStringAsFixed(2)}'),
          _row('Transaction number', transaction),
          if (paymentMethod.trim().isNotEmpty) _row('Payment method', paymentMethod),
          if (period.trim().isNotEmpty) _row('Payment period', period),
          pw.SizedBox(height: 18),
          pw.Container(padding: const pw.EdgeInsets.all(14), decoration: const pw.BoxDecoration(color: PdfColors.blue50), child: pw.Text('Payment received and recorded by the school.', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900))),
          pw.Spacer(),
          pw.Divider(color: PdfColors.blueGrey300),
          pw.Align(alignment: pw.Alignment.centerRight, child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Text('ADMIN AUTHORISED', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo800, letterSpacing: 1.2)),
            pw.SizedBox(height: 4),
            pw.Text(school, style: const pw.TextStyle(fontSize: 9)),
          ])),
          pw.SizedBox(height: 14),
          pw.Text('This is an automatically generated digital receipt. It is issued electronically by the school and does not contain a cryptographic digital signature.', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        ]),
      ),
    ));

    final bytes = await doc.save();
    final safeName = recipientName.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    final safeTransaction = transaction.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    await FileSaver.instance.saveFile(
      name: 'Payment_Receipt_${safeName}_${safeTransaction}',
      bytes: bytes,
      ext: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static pw.Widget _row(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 9),
    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.SizedBox(width: 145, child: pw.Text(label, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey700))),
      pw.Expanded(child: pw.Text(value, style: const pw.TextStyle(fontSize: 12, color: PdfColors.black))),
    ]),
  );
}

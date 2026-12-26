import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/entities/chat_entities.dart';
import '../../domain/entities/contract_invoice.dart';
import 'currency_converter.dart';

class InvoiceExportEngine {
  static const double defaultEscrowFeeRate = 0.05;
  static const double defaultTaxRate = 0.08;

  /// Builds a fully reconciled [ContractInvoice] with escrow protection fees,
  /// configurable tax withholding, settlement currency conversion, and a
  /// deterministic ledger verification hash.
  static ContractInvoice buildFromContract({
    required ContractOffer offer,
    required String clientName,
    String issuerName = 'Safeer Hussain',
    EscrowDispute? dispute,
    double escrowFeeRate = defaultEscrowFeeRate,
    double taxRate = defaultTaxRate,
    String settlementCurrency = 'USD',
    String? issuedAtIso,
  }) {
    final safeFeeRate = escrowFeeRate.clamp(0.0, 0.25);
    final safeTaxRate = taxRate.clamp(0.0, 0.40);
    final resolvedCurrency =
        CurrencyConverter.currencies.containsKey(settlementCurrency)
        ? settlementCurrency
        : offer.currency;
    final rateInfo =
        CurrencyConverter.currencies[resolvedCurrency] ??
        CurrencyConverter.currencies['USD']!;

    double settleableRatio = 1.0;
    String settlementNotes = offer.terms;

    if (dispute != null && offer.status == 'RESOLVED') {
      if (dispute.status == 'RESOLVED_SPLIT') {
        settleableRatio = 0.5;
        settlementNotes =
            '50/50 Tribunal Compromise Settlement: ${dispute.resolutionNotes}';
      } else if (dispute.status == 'RESOLVED_REFUND') {
        settleableRatio = 0.0;
        settlementNotes =
            '100% Client Refund Adjudication: ${dispute.resolutionNotes}';
      } else if (dispute.status == 'RESOLVED_PAYOUT') {
        settleableRatio = 1.0;
        settlementNotes =
            '100% Milestone Release Ruling: ${dispute.resolutionNotes}';
      }
    }

    final grossUsd = _round2(offer.budget * settleableRatio);
    final feeUsd = _round2(grossUsd * safeFeeRate);
    final taxUsd = _round2(grossUsd * safeTaxRate);
    final netUsd = _round2((grossUsd - feeUsd - taxUsd).clamp(0.0, grossUsd));

    final timestamp = issuedAtIso ?? DateTime.now().toIso8601String();
    final txHash = computeTransactionHash(
      contractId: offer.id,
      grossAmountUsd: grossUsd,
      netPayoutUsd: netUsd,
      issuerName: issuerName,
      clientName: clientName,
      settlementCurrency: resolvedCurrency,
    );

    final invoiceSuffix = txHash.substring(2, 8).toUpperCase();
    final invoiceNumber = 'INV-${timestamp.substring(0, 4)}-$invoiceSuffix';

    final lineItems = <InvoiceLineItem>[
      InvoiceLineItem(
        label: 'Milestone Principal (${offer.deliveryDays}d Scope)',
        category: 'CREDIT',
        amountUsd: grossUsd,
      ),
      InvoiceLineItem(
        label:
            'Escrow Protection Fee (${(safeFeeRate * 100).toStringAsFixed(1)}%)',
        category: 'FEE',
        amountUsd: -feeUsd,
      ),
      InvoiceLineItem(
        label:
            'Withholding Service Tax (${(safeTaxRate * 100).toStringAsFixed(1)}%)',
        category: 'TAX',
        amountUsd: -taxUsd,
      ),
    ];

    return ContractInvoice(
      id: 'inv_${offer.id}',
      invoiceNumber: invoiceNumber,
      contractId: offer.id,
      conversationId: offer.conversationId,
      contractTitle: offer.title,
      issuerName: issuerName,
      clientName: clientName,
      contractStatus: offer.status,
      grossAmountUsd: grossUsd,
      escrowFeeRate: safeFeeRate,
      escrowFeeUsd: feeUsd,
      taxRate: safeTaxRate,
      taxAmountUsd: taxUsd,
      netPayoutUsd: netUsd,
      settlementCurrency: resolvedCurrency,
      exchangeRateToUsd: rateInfo.rateToUsd,
      transactionHash: txHash,
      notes: settlementNotes,
      issuedAt: timestamp,
      lineItems: lineItems,
    );
  }

  /// Recalculates taxes and currency peg while preserving original invoice ID,
  /// number, and contract linkage.
  static ContractInvoice recalculateTaxAndCurrency(
    ContractInvoice current, {
    required double taxRate,
    required String settlementCurrency,
  }) {
    final safeTaxRate = taxRate.clamp(0.0, 0.40);
    final resolvedCurrency =
        CurrencyConverter.currencies.containsKey(settlementCurrency)
        ? settlementCurrency
        : current.settlementCurrency;
    final rateInfo =
        CurrencyConverter.currencies[resolvedCurrency] ??
        CurrencyConverter.currencies['USD']!;

    final feeUsd = _round2(current.grossAmountUsd * current.escrowFeeRate);
    final taxUsd = _round2(current.grossAmountUsd * safeTaxRate);
    final netUsd = _round2(
      (current.grossAmountUsd - feeUsd - taxUsd).clamp(
        0.0,
        current.grossAmountUsd,
      ),
    );

    final updatedHash = computeTransactionHash(
      contractId: current.contractId,
      grossAmountUsd: current.grossAmountUsd,
      netPayoutUsd: netUsd,
      issuerName: current.issuerName,
      clientName: current.clientName,
      settlementCurrency: resolvedCurrency,
    );

    final items = <InvoiceLineItem>[
      InvoiceLineItem(
        label: current.lineItems.isNotEmpty
            ? current.lineItems.first.label
            : 'Milestone Principal',
        category: 'CREDIT',
        amountUsd: current.grossAmountUsd,
      ),
      InvoiceLineItem(
        label:
            'Escrow Protection Fee (${(current.escrowFeeRate * 100).toStringAsFixed(1)}%)',
        category: 'FEE',
        amountUsd: -feeUsd,
      ),
      InvoiceLineItem(
        label:
            'Withholding Service Tax (${(safeTaxRate * 100).toStringAsFixed(1)}%)',
        category: 'TAX',
        amountUsd: -taxUsd,
      ),
    ];

    return current.copyWith(
      escrowFeeUsd: feeUsd,
      taxRate: safeTaxRate,
      taxAmountUsd: taxUsd,
      netPayoutUsd: netUsd,
      settlementCurrency: resolvedCurrency,
      exchangeRateToUsd: rateInfo.rateToUsd,
      transactionHash: updatedHash,
      lineItems: items,
    );
  }

  /// Generates a deterministic 64-hex-character ledger hash prefixed with `0x`.
  static String computeTransactionHash({
    required String contractId,
    required double grossAmountUsd,
    required double netPayoutUsd,
    required String issuerName,
    required String clientName,
    required String settlementCurrency,
  }) {
    final seed =
        '$contractId|${grossAmountUsd.toStringAsFixed(2)}|${netPayoutUsd.toStringAsFixed(2)}|$issuerName|$clientName|$settlementCurrency';
    final bytes = utf8.encode(seed);
    final words = List<int>.filled(8, 0);

    const initialSeeds = [
      0x6a09e667,
      0xbb67ae85,
      0x3c6ef372,
      0xa54ff53a,
      0x510e527f,
      0x9b05688c,
      0x1f83d9ab,
      0x5be0cd19,
    ];
    for (int i = 0; i < 8; i++) {
      words[i] = initialSeeds[i];
    }

    for (int idx = 0; idx < bytes.length; idx++) {
      final b = bytes[idx];
      final slot = idx % 8;
      words[slot] =
          ((words[slot] * 0x01000193) ^
              (b + (idx * 31)) ^
              (words[(slot + 3) % 8] >> 5)) &
          0xffffffff;
    }

    for (int round = 0; round < 4; round++) {
      for (int i = 0; i < 8; i++) {
        words[i] =
            ((words[i] ^ words[(i + 5) % 8]) * 0x9e3779b1 + (round * 17)) &
            0xffffffff;
      }
    }

    final hexBuffer = StringBuffer('0x');
    for (final w in words) {
      hexBuffer.write(w.toRadixString(16).padLeft(8, '0'));
    }
    return hexBuffer.toString();
  }

  /// Generates a valid, self-contained PDF 1.4 document representing the
  /// reconciled milestone contract invoice and ledger hash.
  static Uint8List generatePdfBytes(ContractInvoice invoice) {
    final contentLines = _buildPdfContentCommands(invoice);
    final streamBytes = latin1.encode(contentLines);

    final objects = <String>[
      '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
      '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
      '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>\nendobj\n',
      '4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>\nendobj\n',
      '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>\nendobj\n',
    ];

    final out = BytesBuilder();
    void writeAscii(String s) {
      out.add(latin1.encode(s));
    }

    writeAscii('%PDF-1.4\n%AgoraMarket Escrow Invoice\n');

    final offsets = <int>[0];
    for (final obj in objects) {
      offsets.add(out.length);
      writeAscii(obj);
    }

    // Object 6: Content stream
    offsets.add(out.length);
    writeAscii('6 0 obj\n<< /Length ${streamBytes.length} >>\nstream\n');
    out.add(streamBytes);
    writeAscii('\nendstream\nendobj\n');

    final xrefOffset = out.length;
    writeAscii('xref\n0 ${offsets.length}\n');
    writeAscii('0000000000 65535 f \n');
    for (int i = 1; i < offsets.length; i++) {
      writeAscii('${offsets[i].toString().padLeft(10, '0')} 00000 n \n');
    }

    writeAscii(
      'trailer\n<< /Size ${offsets.length} /Root 1 0 R >>\nstartxref\n$xrefOffset\n%%EOF\n',
    );

    return out.toBytes();
  }

  static String _buildPdfContentCommands(ContractInvoice invoice) {
    final buf = StringBuffer();

    void addText(
      String text,
      double x,
      double y, {
      double size = 10,
      bool bold = false,
    }) {
      final fontKey = bold ? '/F2' : '/F1';
      final escaped = _pdfEscape(_asciiClean(text));
      buf.writeln('BT $fontKey $size Tf 1 0 0 1 $x $y Tm ($escaped) Tj ET');
    }

    void addRule(double y) {
      buf.writeln('0.75 0.78 0.82 RG 0.8 w 48 $y m 564 $y l S');
    }

    // Header banner
    buf.writeln('0.06 0.09 0.14 rg 48 706 516 46 re f');
    buf.writeln('0.96 0.98 1.0 rg');
    addText(
      'AGORAMARKET ESCROW SETTLEMENT INVOICE',
      62,
      730,
      size: 13,
      bold: true,
    );
    addText(
      'Invoice ${invoice.invoiceNumber}   |   Status: ${invoice.contractStatus}',
      62,
      714,
      size: 9.5,
    );

    // Body text color
    buf.writeln('0.10 0.12 0.16 rg');

    double y = 682;
    addText('ISSUER & BENEFICIARY', 48, y, size: 9, bold: true);
    addText('CLIENT & ESCROW COUNTERPARTY', 310, y, size: 9, bold: true);
    y -= 16;
    addText(invoice.issuerName, 48, y, size: 11, bold: true);
    addText(invoice.clientName, 310, y, size: 11, bold: true);
    y -= 14;
    addText('Contract ID: ${invoice.contractId}', 48, y, size: 9);
    addText('Issued At: ${_formatDate(invoice.issuedAt)}', 310, y, size: 9);

    y -= 18;
    addRule(y);
    y -= 20;

    addText('MILESTONE DELIVERABLE', 48, y, size: 9, bold: true);
    y -= 16;
    addText(invoice.contractTitle, 48, y, size: 11.5, bold: true);
    y -= 14;
    for (final line in _wrapText(invoice.notes, 84)) {
      addText(line, 48, y, size: 9);
      y -= 12;
    }

    y -= 8;
    addRule(y);
    y -= 20;

    // Ledger Table Header
    addText('LEDGER LINE ITEM', 48, y, size: 9, bold: true);
    addText('CLASS', 340, y, size: 9, bold: true);
    addText('AMOUNT (USD)', 460, y, size: 9, bold: true);
    y -= 16;

    for (final item in invoice.lineItems) {
      final signPrefix = item.amountUsd < 0 ? '-' : '';
      final absVal = item.amountUsd.abs().toStringAsFixed(2);
      addText(item.label, 48, y, size: 9.5);
      addText(item.category, 340, y, size: 9);
      addText('${signPrefix}USD $absVal', 460, y, size: 9.5, bold: true);
      y -= 16;
    }

    y -= 6;
    addRule(y);
    y -= 22;

    addText('Net Settlement (USD)', 48, y, size: 11, bold: true);
    addText(
      'USD ${invoice.netPayoutUsd.toStringAsFixed(2)}',
      460,
      y,
      size: 11,
      bold: true,
    );
    y -= 18;

    addText(
      'Converted Payout (${invoice.settlementCurrency} @ ${invoice.exchangeRateToUsd.toStringAsFixed(2)})',
      48,
      y,
      size: 10,
      bold: true,
    );
    addText(
      '${invoice.settlementCurrency} ${invoice.netSettlementInCurrency.toStringAsFixed(2)}',
      460,
      y,
      size: 10.5,
      bold: true,
    );

    y -= 24;
    addRule(y);
    y -= 20;

    addText('VERIFIED ESCROW TRANSACTION HASH', 48, y, size: 9, bold: true);
    y -= 15;
    addText(invoice.transactionHash, 48, y, size: 8.5);
    y -= 20;
    addText(
      'Generated locally by AgoraMarket On-Device Invoice Engine.',
      48,
      y,
      size: 8,
    );

    return buf.toString();
  }

  /// Writes the generated PDF receipt onto local storage and returns its path.
  static Future<File> exportPdfToFile(
    ContractInvoice invoice, {
    Directory? directory,
  }) async {
    final targetDir = directory ?? await getApplicationDocumentsDirectory();
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }
    final sanitizedName = invoice.invoiceNumber.replaceAll(
      RegExp(r'[^A-Za-z0-9\-_]'),
      '_',
    );
    final filePath = p.join(targetDir.path, '$sanitizedName.pdf');
    final file = File(filePath);
    final pdfBytes = generatePdfBytes(invoice);
    file.writeAsBytesSync(pdfBytes, flush: true);
    return file;
  }

  /// Formats a human-readable structured invoice ledger receipt for sharing or clipboard.
  static String formatPlainTextReceipt(ContractInvoice invoice) {
    final convertedNet = CurrencyConverter.format(
      invoice.netPayoutUsd,
      invoice.settlementCurrency,
    );
    final buf = StringBuffer()
      ..writeln('AGORAMARKET ESCROW SETTLEMENT RECEIPT')
      ..writeln('========================================')
      ..writeln('Invoice Number : ${invoice.invoiceNumber}')
      ..writeln('Contract ID    : ${invoice.contractId}')
      ..writeln('Milestone      : ${invoice.contractTitle}')
      ..writeln('Status         : ${invoice.contractStatus}')
      ..writeln('Issuer         : ${invoice.issuerName}')
      ..writeln('Client         : ${invoice.clientName}')
      ..writeln('Issued At      : ${_formatDate(invoice.issuedAt)}')
      ..writeln('----------------------------------------')
      ..writeln(
        'Gross Escrow   : \$${invoice.grossAmountUsd.toStringAsFixed(2)} USD',
      )
      ..writeln(
        'Escrow Fee (${(invoice.escrowFeeRate * 100).toStringAsFixed(0)}%) : -\$${invoice.escrowFeeUsd.toStringAsFixed(2)} USD',
      )
      ..writeln(
        'Service Tax (${(invoice.taxRate * 100).toStringAsFixed(0)}%): -\$${invoice.taxAmountUsd.toStringAsFixed(2)} USD',
      )
      ..writeln('----------------------------------------')
      ..writeln(
        'Net Settlement : \$${invoice.netPayoutUsd.toStringAsFixed(2)} USD ($convertedNet ${invoice.settlementCurrency})',
      )
      ..writeln('----------------------------------------')
      ..writeln('Transaction Hash:')
      ..writeln(invoice.transactionHash);

    return buf.toString().trimRight();
  }

  /// Formats a machine-readable JSON representation of the invoice receipt.
  static String formatJsonReceipt(ContractInvoice invoice) {
    final payload = {
      'invoiceNumber': invoice.invoiceNumber,
      'contractId': invoice.contractId,
      'contractTitle': invoice.contractTitle,
      'status': invoice.contractStatus,
      'issuerName': invoice.issuerName,
      'clientName': invoice.clientName,
      'issuedAt': invoice.issuedAt,
      'financials': {
        'grossAmountUsd': invoice.grossAmountUsd,
        'escrowFeeRate': invoice.escrowFeeRate,
        'escrowFeeUsd': invoice.escrowFeeUsd,
        'taxRate': invoice.taxRate,
        'taxAmountUsd': invoice.taxAmountUsd,
        'netPayoutUsd': invoice.netPayoutUsd,
        'settlementCurrency': invoice.settlementCurrency,
        'exchangeRateToUsd': invoice.exchangeRateToUsd,
        'netSettlementConverted': _round2(invoice.netSettlementInCurrency),
      },
      'transactionHash': invoice.transactionHash,
      'lineItems': invoice.lineItems.map((e) => e.toMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static double _round2(double val) => (val * 100).roundToDouble() / 100.0;

  static String _asciiClean(String input) {
    return input
        .replaceAll('•', '-')
        .replaceAll('Rs ', 'PKR ')
        .replaceAll('€', 'EUR ')
        .replaceAll('£', 'GBP ')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '');
  }

  static String _pdfEscape(String input) {
    return input
        .replaceAll(r'\', r'\\')
        .replaceAll('(', r'\(')
        .replaceAll(')', r'\)');
  }

  static String _formatDate(String iso) {
    if (iso.length >= 16) {
      return '${iso.substring(0, 10)} ${iso.substring(11, 16)} UTC';
    }
    return iso;
  }

  static List<String> _wrapText(String text, int maxChars) {
    final cleaned = _asciiClean(text).trim();
    if (cleaned.isEmpty) return const ['Verified milestone completion.'];

    final words = cleaned.split(RegExp(r'\s+'));
    final lines = <String>[];
    final current = StringBuffer();

    for (final w in words) {
      if (current.isEmpty) {
        current.write(w);
      } else if (current.length + 1 + w.length <= maxChars) {
        current.write(' $w');
      } else {
        lines.add(current.toString());
        current.clear();
        current.write(w);
      }
    }
    if (current.isNotEmpty) {
      lines.add(current.toString());
    }
    return lines.take(4).toList();
  }
}

import 'dart:convert';

class InvoiceLineItem {
  final String label;
  final String category; // 'CREDIT', 'FEE', 'TAX'
  final double amountUsd;

  const InvoiceLineItem({
    required this.label,
    required this.category,
    required this.amountUsd,
  });

  Map<String, dynamic> toMap() {
    return {'label': label, 'category': category, 'amount_usd': amountUsd};
  }

  factory InvoiceLineItem.fromMap(Map<String, dynamic> map) {
    return InvoiceLineItem(
      label: map['label'] as String,
      category: map['category'] as String,
      amountUsd: (map['amount_usd'] as num).toDouble(),
    );
  }
}

class ContractInvoice {
  final String id;
  final String invoiceNumber;
  final String contractId;
  final String conversationId;
  final String contractTitle;
  final String issuerName;
  final String clientName;
  final String contractStatus;
  final double grossAmountUsd;
  final double escrowFeeRate;
  final double escrowFeeUsd;
  final double taxRate;
  final double taxAmountUsd;
  final double netPayoutUsd;
  final String settlementCurrency;
  final double exchangeRateToUsd;
  final String transactionHash;
  final String notes;
  final String issuedAt;
  final List<InvoiceLineItem> lineItems;

  const ContractInvoice({
    required this.id,
    required this.invoiceNumber,
    required this.contractId,
    required this.conversationId,
    required this.contractTitle,
    required this.issuerName,
    required this.clientName,
    required this.contractStatus,
    required this.grossAmountUsd,
    required this.escrowFeeRate,
    required this.escrowFeeUsd,
    required this.taxRate,
    required this.taxAmountUsd,
    required this.netPayoutUsd,
    required this.settlementCurrency,
    required this.exchangeRateToUsd,
    required this.transactionHash,
    required this.notes,
    required this.issuedAt,
    required this.lineItems,
  });

  double get netSettlementInCurrency => netPayoutUsd * exchangeRateToUsd;
  double get grossInCurrency => grossAmountUsd * exchangeRateToUsd;
  double get escrowFeeInCurrency => escrowFeeUsd * exchangeRateToUsd;
  double get taxInCurrency => taxAmountUsd * exchangeRateToUsd;
  double get totalDeductionsUsd => escrowFeeUsd + taxAmountUsd;

  String get shortHash {
    if (transactionHash.length <= 18) return transactionHash;
    return '${transactionHash.substring(0, 10)}...${transactionHash.substring(transactionHash.length - 8)}';
  }

  ContractInvoice copyWith({
    String? id,
    String? invoiceNumber,
    String? contractId,
    String? conversationId,
    String? contractTitle,
    String? issuerName,
    String? clientName,
    String? contractStatus,
    double? grossAmountUsd,
    double? escrowFeeRate,
    double? escrowFeeUsd,
    double? taxRate,
    double? taxAmountUsd,
    double? netPayoutUsd,
    String? settlementCurrency,
    double? exchangeRateToUsd,
    String? transactionHash,
    String? notes,
    String? issuedAt,
    List<InvoiceLineItem>? lineItems,
  }) {
    return ContractInvoice(
      id: id ?? this.id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      contractId: contractId ?? this.contractId,
      conversationId: conversationId ?? this.conversationId,
      contractTitle: contractTitle ?? this.contractTitle,
      issuerName: issuerName ?? this.issuerName,
      clientName: clientName ?? this.clientName,
      contractStatus: contractStatus ?? this.contractStatus,
      grossAmountUsd: grossAmountUsd ?? this.grossAmountUsd,
      escrowFeeRate: escrowFeeRate ?? this.escrowFeeRate,
      escrowFeeUsd: escrowFeeUsd ?? this.escrowFeeUsd,
      taxRate: taxRate ?? this.taxRate,
      taxAmountUsd: taxAmountUsd ?? this.taxAmountUsd,
      netPayoutUsd: netPayoutUsd ?? this.netPayoutUsd,
      settlementCurrency: settlementCurrency ?? this.settlementCurrency,
      exchangeRateToUsd: exchangeRateToUsd ?? this.exchangeRateToUsd,
      transactionHash: transactionHash ?? this.transactionHash,
      notes: notes ?? this.notes,
      issuedAt: issuedAt ?? this.issuedAt,
      lineItems: lineItems ?? this.lineItems,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'invoice_number': invoiceNumber,
      'contract_id': contractId,
      'conversation_id': conversationId,
      'contract_title': contractTitle,
      'issuer_name': issuerName,
      'client_name': clientName,
      'contract_status': contractStatus,
      'gross_amount_usd': grossAmountUsd,
      'escrow_fee_rate': escrowFeeRate,
      'escrow_fee_usd': escrowFeeUsd,
      'tax_rate': taxRate,
      'tax_amount_usd': taxAmountUsd,
      'net_payout_usd': netPayoutUsd,
      'settlement_currency': settlementCurrency,
      'exchange_rate_to_usd': exchangeRateToUsd,
      'transaction_hash': transactionHash,
      'notes': notes,
      'issued_at': issuedAt,
      'line_items_json': jsonEncode(lineItems.map((i) => i.toMap()).toList()),
    };
  }

  factory ContractInvoice.fromMap(Map<String, dynamic> map) {
    final rawItems = map['line_items_json'] as String? ?? '[]';
    final decoded = jsonDecode(rawItems) as List<dynamic>;
    final parsedItems = decoded
        .map(
          (e) => InvoiceLineItem.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();

    return ContractInvoice(
      id: map['id'] as String,
      invoiceNumber: map['invoice_number'] as String,
      contractId: map['contract_id'] as String,
      conversationId: map['conversation_id'] as String,
      contractTitle: map['contract_title'] as String,
      issuerName: map['issuer_name'] as String,
      clientName: map['client_name'] as String,
      contractStatus: map['contract_status'] as String,
      grossAmountUsd: (map['gross_amount_usd'] as num).toDouble(),
      escrowFeeRate: (map['escrow_fee_rate'] as num).toDouble(),
      escrowFeeUsd: (map['escrow_fee_usd'] as num).toDouble(),
      taxRate: (map['tax_rate'] as num).toDouble(),
      taxAmountUsd: (map['tax_amount_usd'] as num).toDouble(),
      netPayoutUsd: (map['net_payout_usd'] as num).toDouble(),
      settlementCurrency: map['settlement_currency'] as String,
      exchangeRateToUsd: (map['exchange_rate_to_usd'] as num).toDouble(),
      transactionHash: map['transaction_hash'] as String,
      notes: map['notes'] as String,
      issuedAt: map['issued_at'] as String,
      lineItems: parsedItems,
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/app_feedback.dart';
import '../../../core/utils/currency_converter.dart';
import '../../../core/utils/invoice_export_engine.dart';
import '../../../domain/entities/chat_entities.dart';
import '../../../domain/entities/contract_invoice.dart';
import '../../profile/profile_provider.dart';
import '../chat_provider.dart';
import 'invoice_share_sheet.dart';

class InvoiceReceiptView extends StatefulWidget {
  final ContractInvoice initialInvoice;
  final Directory? exportDirectory;

  const InvoiceReceiptView({
    super.key,
    required this.initialInvoice,
    this.exportDirectory,
  });

  static Future<void> openForContract(
    BuildContext context,
    ContractOffer offer, {
    Directory? exportDirectory,
  }) async {
    final chatProvider = Provider.of<ChatProvider>(context, listen: false);
    String currency = 'USD';
    try {
      currency = Provider.of<ProfileProvider>(
        context,
        listen: false,
      ).selectedCurrency;
    } catch (_) {}

    final invoice = await chatProvider.generateOrFetchInvoice(
      offer: offer,
      settlementCurrency: currency,
    );

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvoiceReceiptView(
          initialInvoice: invoice,
          exportDirectory: exportDirectory,
        ),
      ),
    );
  }

  static Future<void> openInvoice(
    BuildContext context,
    ContractInvoice invoice, {
    Directory? exportDirectory,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvoiceReceiptView(
          initialInvoice: invoice,
          exportDirectory: exportDirectory,
        ),
      ),
    );
  }

  @override
  State<InvoiceReceiptView> createState() => _InvoiceReceiptViewState();
}

class _InvoiceReceiptViewState extends State<InvoiceReceiptView> {
  static const List<double> _taxPresets = [0.0, 0.05, 0.08, 0.15];
  static const List<String> _currencyPresets = ['USD', 'PKR', 'EUR', 'GBP'];

  late ContractInvoice _invoice;
  String? _exportedPdfPath;
  int? _exportedPdfBytes;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _invoice = widget.initialInvoice;
  }

  Future<void> _updateParams({double? taxRate, String? currency}) async {
    final nextTax = taxRate ?? _invoice.taxRate;
    final nextCurrency = currency ?? _invoice.settlementCurrency;

    try {
      final chatProvider = Provider.of<ChatProvider>(context, listen: false);
      final updated = await chatProvider.updateInvoiceParameters(
        invoice: _invoice,
        taxRate: nextTax,
        settlementCurrency: nextCurrency,
      );
      if (mounted) {
        setState(() {
          _invoice = updated;
          _exportedPdfPath = null;
          _exportedPdfBytes = null;
        });
      }
    } catch (_) {
      final updated = InvoiceExportEngine.recalculateTaxAndCurrency(
        _invoice,
        taxRate: nextTax,
        settlementCurrency: nextCurrency,
      );
      if (mounted) {
        setState(() {
          _invoice = updated;
          _exportedPdfPath = null;
          _exportedPdfBytes = null;
        });
      }
    }
  }

  Future<void> _exportPdfDirect() async {
    setState(() => _isExporting = true);
    try {
      final file = await InvoiceExportEngine.exportPdfToFile(
        _invoice,
        directory: widget.exportDirectory,
      );
      final bytesLen = file.lengthSync();
      if (!mounted) return;
      setState(() {
        _exportedPdfPath = file.path;
        _exportedPdfBytes = bytesLen;
        _isExporting = false;
      });
      AppFeedback.showSuccess(
        context,
        'Generated ${_invoice.invoiceNumber}.pdf ($bytesLen bytes)',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isExporting = false);
      AppFeedback.showError(context, 'PDF export failed: $e');
    }
  }

  void _openShareSheet() {
    InvoiceShareSheet.show(
      context,
      _invoice,
      exportDirectory: widget.exportDirectory,
      onPdfExported: (file) {
        if (mounted) {
          setState(() {
            _exportedPdfPath = file.path;
            _exportedPdfBytes = file.lengthSync();
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        toolbarHeight: isLandscape ? 42 : 56,
        title: Text(
          'Invoice ${_invoice.invoiceNumber}',
          style: TextStyle(
            fontSize: isLandscape ? 14 : 17,
            fontWeight: FontWeight.w800,
            color: colorScheme.onSurface,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Export PDF receipt',
            onPressed: _isExporting ? null : _exportPdfDirect,
            icon: Icon(
              Icons.picture_as_pdf_rounded,
              size: 20,
              color: colorScheme.primary,
            ),
          ),
          IconButton(
            tooltip: 'Share settlement receipt',
            onPressed: _openShareSheet,
            icon: Icon(
              Icons.ios_share_rounded,
              size: 20,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: isLandscape
          ? _buildLandscapeLayout(colorScheme)
          : _buildPortraitLayout(colorScheme),
      bottomNavigationBar: isLandscape
          ? null
          : _buildPortraitBottomBar(colorScheme),
    );
  }

  Widget _buildPortraitLayout(ColorScheme colorScheme) {
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildInvoiceHeaderCard(colorScheme),
          const SizedBox(height: 12),
          _buildFinancialBreakdownCard(colorScheme),
          const SizedBox(height: 12),
          _buildConfigurationCard(colorScheme),
          const SizedBox(height: 12),
          _buildTransactionHashCard(colorScheme),
          if (_exportedPdfPath != null) ...[
            const SizedBox(height: 12),
            _buildExportedArtifactBanner(colorScheme),
          ],
        ],
      ),
    );
  }

  Widget _buildPortraitBottomBar(ColorScheme colorScheme) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
        ),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _isExporting ? null : _exportPdfDirect,
                icon: _isExporting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorScheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                label: Text(
                  _isExporting ? 'Generating...' : 'Export PDF',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _openShareSheet,
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: const Text(
                  'Share Receipt',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLandscapeLayout(ColorScheme colorScheme) {
    return Row(
      children: [
        // Left Pane: Metadata, Configuration, Transaction Hash
        Expanded(
          flex: 5,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildInvoiceHeaderCard(colorScheme),
                const SizedBox(height: 10),
                _buildConfigurationCard(colorScheme),
                const SizedBox(height: 10),
                _buildTransactionHashCard(colorScheme),
              ],
            ),
          ),
        ),
        VerticalDivider(width: 1, color: colorScheme.outlineVariant),
        // Right Pane: Fee & Tax Breakdown + Action Buttons
        Expanded(
          flex: 5,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildFinancialBreakdownCard(colorScheme),
                const SizedBox(height: 10),
                if (_exportedPdfPath != null) ...[
                  _buildExportedArtifactBanner(colorScheme),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isExporting ? null : _exportPdfDirect,
                        icon: const Icon(
                          Icons.picture_as_pdf_rounded,
                          size: 16,
                        ),
                        label: Text(
                          _isExporting ? 'Generating...' : 'Export PDF',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openShareSheet,
                        icon: const Icon(Icons.ios_share_rounded, size: 16),
                        label: const Text(
                          'Share Receipt',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInvoiceHeaderCard(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  size: 18,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _invoice.invoiceNumber,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      'Issued ${_formatTimestamp(_invoice.issuedAt)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _invoice.contractStatus,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _invoice.contractTitle,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _invoice.notes,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _PartyLabel(
                  caption: 'Beneficiary',
                  name: _invoice.issuerName,
                  colorScheme: colorScheme,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PartyLabel(
                  caption: 'Client Counterparty',
                  name: _invoice.clientName,
                  colorScheme: colorScheme,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFinancialBreakdownCard(ColorScheme colorScheme) {
    final convertedNet = CurrencyConverter.format(
      _invoice.netPayoutUsd,
      _invoice.settlementCurrency,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.calculate_outlined,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Escrow Fee & Tax Breakdown',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._invoice.lineItems.map((item) {
            final isDeduction = item.amountUsd < 0;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isDeduction
                        ? '-\$${item.amountUsd.abs().toStringAsFixed(2)}'
                        : '\$${item.amountUsd.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isDeduction
                          ? colorScheme.error
                          : colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Net Escrow Payout',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Rate: 1 USD = ${_invoice.exchangeRateToUsd.toStringAsFixed(2)} ${_invoice.settlementCurrency}',
                        style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '\$${_invoice.netPayoutUsd.toStringAsFixed(2)} USD',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        '$convertedNet (${_invoice.settlementCurrency})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigurationCard(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Withholding Tax & Settlement Currency',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _taxPresets.map((rate) {
              final isSelected = (_invoice.taxRate - rate).abs() < 0.001;
              return ChoiceChip(
                label: Text(
                  'Tax ${(rate * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? colorScheme.onPrimary
                        : colorScheme.onSurface,
                  ),
                ),
                selected: isSelected,
                selectedColor: colorScheme.primary,
                onSelected: (_) => _updateParams(taxRate: rate),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _currencyPresets.map((code) {
              final isSelected = _invoice.settlementCurrency == code;
              return ChoiceChip(
                label: Text(
                  code,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? colorScheme.onSecondary
                        : colorScheme.onSurface,
                  ),
                ),
                selected: isSelected,
                selectedColor: colorScheme.secondary,
                onSelected: (_) => _updateParams(currency: code),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionHashCard(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            Icons.verified_user_rounded,
            size: 18,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Escrow Verification Hash',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _invoice.transactionHash,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy transaction hash',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _invoice.transactionHash));
              AppFeedback.showSuccess(
                context,
                'Escrow transaction hash copied to clipboard.',
              );
            },
            icon: Icon(
              Icons.copy_rounded,
              size: 18,
              color: colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportedArtifactBanner(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.secondary.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            size: 18,
            color: colorScheme.secondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PDF Document Ready (${_exportedPdfBytes ?? 0} bytes)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                Text(
                  _exportedPdfPath ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTimestamp(String iso) {
    if (iso.length >= 16) {
      return '${iso.substring(0, 10)} ${iso.substring(11, 16)} UTC';
    }
    return iso;
  }
}

class _PartyLabel extends StatelessWidget {
  final String caption;
  final String name;
  final ColorScheme colorScheme;

  const _PartyLabel({
    required this.caption,
    required this.name,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          caption,
          style: TextStyle(fontSize: 10, color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

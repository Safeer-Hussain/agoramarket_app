import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/app_feedback.dart';
import '../../../core/utils/invoice_export_engine.dart';
import '../../../domain/entities/contract_invoice.dart';
import '../chat_provider.dart';

class InvoiceShareSheet extends StatelessWidget {
  final ContractInvoice invoice;
  final Directory? exportDirectory;
  final ValueChanged<File>? onPdfExported;

  const InvoiceShareSheet({
    super.key,
    required this.invoice,
    this.exportDirectory,
    this.onPdfExported,
  });

  static Future<void> show(
    BuildContext context,
    ContractInvoice invoice, {
    Directory? exportDirectory,
    ValueChanged<File>? onPdfExported,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => InvoiceShareSheet(
        invoice: invoice,
        exportDirectory: exportDirectory,
        onPdfExported: onPdfExported,
      ),
    );
  }

  Future<void> _exportPdf(BuildContext context) async {
    try {
      final file = await InvoiceExportEngine.exportPdfToFile(
        invoice,
        directory: exportDirectory,
      );
      final bytesLen = await file.length();
      onPdfExported?.call(file);
      if (!context.mounted) return;
      Navigator.of(context).pop();
      AppFeedback.showSuccess(
        context,
        'Exported ${invoice.invoiceNumber}.pdf ($bytesLen bytes)',
      );
    } catch (e) {
      if (!context.mounted) return;
      AppFeedback.showError(context, 'Failed to export PDF invoice: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenHeight = MediaQuery.of(context).size.height;
    final plainReceipt = InvoiceExportEngine.formatPlainTextReceipt(invoice);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: screenHeight * 0.88),
        child: Container(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainer,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.ios_share_rounded,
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
                            'Share Settlement Receipt',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            '${invoice.invoiceNumber} - ${invoice.shortHash}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close share sheet',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Preview receipt snippet
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Text(
                    plainReceipt,
                    maxLines: 7,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      height: 1.35,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                _buildShareTile(
                  context: context,
                  icon: Icons.picture_as_pdf_rounded,
                  title: 'Save Formal PDF Invoice (.pdf)',
                  subtitle:
                      'Write PDF 1.4 tax & escrow document to local storage',
                  onTap: () => _exportPdf(context),
                ),
                const SizedBox(height: 8),

                _buildShareTile(
                  context: context,
                  icon: Icons.receipt_long_outlined,
                  title: 'Copy Plaintext Ledger Receipt',
                  subtitle: 'Copy itemized fees, taxes, and verification hash to clipboard',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: plainReceipt));
                    Navigator.of(context).pop();
                    AppFeedback.showSuccess(
                      context,
                      'Formatted invoice receipt copied to clipboard.',
                    );
                  },
                ),
                const SizedBox(height: 8),

                _buildShareTile(
                  context: context,
                  icon: Icons.data_object_rounded,
                  title: 'Copy Structured JSON Audit',
                  subtitle: 'Export machine-readable tax and hash payload for bookkeeping',
                  onTap: () {
                    final jsonStr = InvoiceExportEngine.formatJsonReceipt(
                      invoice,
                    );
                    Clipboard.setData(ClipboardData(text: jsonStr));
                    Navigator.of(context).pop();
                    AppFeedback.showSuccess(
                      context,
                      'Structured JSON ledger copied to clipboard.',
                    );
                  },
                ),
                const SizedBox(height: 8),

                _buildShareTile(
                  context: context,
                  icon: Icons.forum_outlined,
                  title: 'Dispatch Receipt Audit to Chat',
                  subtitle: 'Post settlement confirmation hash directly into contract thread',
                  onTap: () async {
                    final chatProvider = Provider.of<ChatProvider>(
                      context,
                      listen: false,
                    );
                    await chatProvider.shareInvoiceSummaryToThread(invoice);
                    if (!context.mounted) return;
                    Navigator.of(context).pop();
                    AppFeedback.showSuccess(
                      context,
                      'Settlement audit posted to contract conversation.',
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShareTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: colorScheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

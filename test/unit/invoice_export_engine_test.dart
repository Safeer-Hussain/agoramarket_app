import 'dart:convert';
import 'dart:io';

import 'package:agora_market_app/core/database/app_database.dart';
import 'package:agora_market_app/core/utils/invoice_export_engine.dart';
import 'package:agora_market_app/data/repositories/chat_repository_impl.dart';
import 'package:agora_market_app/domain/entities/chat_entities.dart';
import 'package:agora_market_app/domain/entities/contract_invoice.dart';
import 'package:agora_market_app/presentation/chat/chat_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mocks/mock_repositories.dart';

void main() {
  group('ContractInvoice & InvoiceExportEngine Unit Tests', () {
    const sampleOffer = ContractOffer(
      id: 'contract_inv_01',
      conversationId: 'conv_01',
      title: 'Sub-8ms Video Reel Architecture',
      budget: 3800.0,
      currency: 'USD',
      deliveryDays: 14,
      status: 'COMPLETED',
      terms: 'Complete 120 FPS scrubber, SQLite persistence, and test suite.',
      createdAt: '2026-12-26T10:00:00Z',
    );

    test('buildFromContract calculates escrow fees, taxes, net payout, and hash accurately', () {
      final invoice = InvoiceExportEngine.buildFromContract(
        offer: sampleOffer,
        clientName: 'Ayesha Khan',
        settlementCurrency: 'USD',
        issuedAtIso: '2026-12-26T12:00:00Z',
      );

      expect(invoice.grossAmountUsd, 3800.0);
      expect(invoice.escrowFeeRate, 0.05);
      expect(invoice.escrowFeeUsd, 190.0);
      expect(invoice.taxRate, 0.08);
      expect(invoice.taxAmountUsd, 304.0);
      expect(invoice.netPayoutUsd, 3306.0);
      expect(invoice.lineItems.length, 3);
      expect(invoice.invoiceNumber, startsWith('INV-2026-'));
      expect(
        RegExp(r'^0x[0-9a-f]{64}$').hasMatch(invoice.transactionHash),
        isTrue,
      );
    });

    test(
      'adjusts settlement amounts cleanly for resolved arbitration disputes',
      () {
        const resolvedOffer = ContractOffer(
          id: 'contract_disp_01',
          conversationId: 'conv_01',
          title: 'Disputed Milestone Contract',
          budget: 2000.0,
          currency: 'USD',
          deliveryDays: 7,
          status: 'RESOLVED',
          terms: 'Deliver API gateway module.',
          createdAt: '2026-12-26T10:00:00Z',
        );

        const splitDispute = EscrowDispute(
          id: 'disp_01',
          contractId: 'contract_disp_01',
          conversationId: 'conv_01',
          claimantName: 'Client',
          reason: 'Partial delivery',
          evidenceNotes: 'Half of endpoints completed.',
          claimAmount: 2000.0,
          proposedRefundPercent: 50.0,
          status: 'RESOLVED_SPLIT',
          resolutionNotes: 'Settled 50/50 split.',
          createdAt: '2026-12-26T10:00:00Z',
        );

        final splitInvoice = InvoiceExportEngine.buildFromContract(
          offer: resolvedOffer,
          clientName: 'Bilal Tariq',
          dispute: splitDispute,
        );

        expect(splitInvoice.grossAmountUsd, 1000.0);
        expect(splitInvoice.escrowFeeUsd, 50.0);
        expect(splitInvoice.taxAmountUsd, 80.0);
        expect(splitInvoice.netPayoutUsd, 870.0);
        expect(splitInvoice.notes, contains('50/50 Tribunal Compromise'));

        final refundDispute = splitDispute.copyWith(status: 'RESOLVED_REFUND');
        final refundInvoice = InvoiceExportEngine.buildFromContract(
          offer: resolvedOffer,
          clientName: 'Bilal Tariq',
          dispute: refundDispute,
        );
        expect(refundInvoice.grossAmountUsd, 0.0);
        expect(refundInvoice.netPayoutUsd, 0.0);
      },
    );

    test(
      'recalculateTaxAndCurrency updates deductions, conversion, and hash',
      () {
        final base = InvoiceExportEngine.buildFromContract(
          offer: sampleOffer,
          clientName: 'Ayesha Khan',
          settlementCurrency: 'USD',
        );

        final updated = InvoiceExportEngine.recalculateTaxAndCurrency(
          base,
          taxRate: 0.15,
          settlementCurrency: 'PKR',
        );

        expect(updated.taxRate, 0.15);
        expect(updated.taxAmountUsd, 570.0);
        expect(updated.netPayoutUsd, 3040.0);
        expect(updated.settlementCurrency, 'PKR');
        expect(updated.exchangeRateToUsd, 278.50);
        expect(updated.netSettlementInCurrency, closeTo(3040.0 * 278.50, 0.01));
        expect(updated.transactionHash, isNot(equals(base.transactionHash)));
      },
    );

    test(
      'ContractInvoice toMap and fromMap roundtrip preserves all fields',
      () {
        final original = InvoiceExportEngine.buildFromContract(
          offer: sampleOffer,
          clientName: 'Ayesha Khan',
          settlementCurrency: 'EUR',
        );

        final map = original.toMap();
        final decoded = ContractInvoice.fromMap(map);

        expect(decoded.id, original.id);
        expect(decoded.invoiceNumber, original.invoiceNumber);
        expect(decoded.grossAmountUsd, original.grossAmountUsd);
        expect(decoded.escrowFeeUsd, original.escrowFeeUsd);
        expect(decoded.taxAmountUsd, original.taxAmountUsd);
        expect(decoded.netPayoutUsd, original.netPayoutUsd);
        expect(decoded.settlementCurrency, 'EUR');
        expect(decoded.transactionHash, original.transactionHash);
        expect(decoded.lineItems.length, original.lineItems.length);
        expect(decoded.lineItems.first.label, original.lineItems.first.label);
      },
    );

    test(
      'generatePdfBytes produces valid PDF 1.4 structure with xref and EOF',
      () async {
        final invoice = InvoiceExportEngine.buildFromContract(
          offer: sampleOffer,
          clientName: 'Ayesha Khan',
          settlementCurrency: 'USD',
          issuedAtIso: '2026-12-26T12:00:00Z',
        );

        final bytes = InvoiceExportEngine.generatePdfBytes(invoice);
        final rawPdf = latin1.decode(bytes);

        expect(rawPdf, startsWith('%PDF-1.4\n'));
        expect(rawPdf, contains('/Type /Catalog'));
        expect(rawPdf, contains('/BaseFont /Helvetica'));
        expect(rawPdf, contains(invoice.invoiceNumber));
        expect(rawPdf, contains(invoice.transactionHash));
        expect(rawPdf, contains('USD 3306.00'));
        expect(rawPdf, contains('xref\n0 7\n'));
        expect(rawPdf, contains('%%EOF'));

        // Verify local file export in temp directory
        final tempDir = Directory.systemTemp.createTempSync('agora_pdf_test_');
        try {
          final exportedFile = await InvoiceExportEngine.exportPdfToFile(
            invoice,
            directory: tempDir,
          );
          expect(await exportedFile.exists(), isTrue);
          expect(await exportedFile.length(), equals(bytes.length));
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );

    test(
      'formatPlainTextReceipt and formatJsonReceipt produce valid payloads',
      () {
        final invoice = InvoiceExportEngine.buildFromContract(
          offer: sampleOffer,
          clientName: 'Ayesha Khan',
          settlementCurrency: 'USD',
        );

        final plain = InvoiceExportEngine.formatPlainTextReceipt(invoice);
        expect(plain, contains('AGORAMARKET ESCROW SETTLEMENT RECEIPT'));
        expect(plain, contains(invoice.invoiceNumber));
        expect(plain, contains(invoice.transactionHash));

        final jsonStr = InvoiceExportEngine.formatJsonReceipt(invoice);
        final parsed = jsonDecode(jsonStr) as Map<String, dynamic>;
        expect(parsed['invoiceNumber'], invoice.invoiceNumber);
        expect(parsed['transactionHash'], invoice.transactionHash);
        expect(
          (parsed['financials'] as Map<String, dynamic>)['netPayoutUsd'],
          3306.0,
        );
      },
    );
  });

  group('ChatProvider Invoice Workflow Tests', () {
    late MockChatRepository mockRepo;
    late ChatProvider provider;

    setUp(() {
      mockRepo = MockChatRepository();
      provider = ChatProvider(repository: mockRepo);
    });

    test(
      'completes accepted contract, generates invoice, and updates parameters',
      () async {
        await provider.loadConversations();
        const contractId = 'contract_01';

        await provider.updateContractStatus(contractId, 'ACCEPTED');
        final accepted = provider.getContractOffer(contractId)!;

        final invoice = await provider.completeContractAndGenerateInvoice(
          accepted,
          settlementCurrency: 'USD',
        );

        expect(provider.getContractOffer(contractId)?.status, 'COMPLETED');
        expect(provider.getInvoiceForContract(contractId)?.id, invoice.id);
        expect(provider.allInvoices.length, 1);

        final updated = await provider.updateInvoiceParameters(
          invoice: invoice,
          taxRate: 0.15,
          settlementCurrency: 'PKR',
        );
        expect(updated.taxRate, 0.15);
        expect(updated.settlementCurrency, 'PKR');
        expect(
          (await mockRepo.getInvoiceForContract(contractId))?.taxRate,
          0.15,
        );
      },
    );

    test(
      'shareInvoiceSummaryToThread appends ledger verification message',
      () async {
        await provider.loadConversations();
        final offer = provider.getContractOffer('contract_01')!;
        final invoice = await provider.generateOrFetchInvoice(offer: offer);
        final beforeCount = provider.messages.length;

        await provider.shareInvoiceSummaryToThread(invoice);

        expect(provider.messages.length, beforeCount + 1);
        expect(provider.messages.last.senderName, 'AgoraMarket Ledger');
        expect(provider.messages.last.text, contains(invoice.invoiceNumber));
      },
    );
  });

  group('SQLite ChatRepositoryImpl Invoice Persistence Tests', () {
    test(
      'seeds completed Zoya contract invoice and persists updates',
      () async {
        final db = AppDatabase();
        final repo = ChatRepositoryImpl(database: db);

        final seededOffers = await repo.getAllContractOffers();
        expect(
          seededOffers.any(
            (o) => o.id == 'contract_zoya_01' && o.status == 'COMPLETED',
          ),
          isTrue,
        );

        final seededInvoice = await repo.getInvoiceForContract(
          'contract_zoya_01',
        );
        expect(seededInvoice, isNotNull);
        expect(seededInvoice!.grossAmountUsd, 2400.0);
        expect(seededInvoice.transactionHash, startsWith('0x'));

        final updated = InvoiceExportEngine.recalculateTaxAndCurrency(
          seededInvoice,
          taxRate: 0.15,
          settlementCurrency: 'EUR',
        );
        await repo.saveInvoice(updated);

        final reloaded = await repo.getInvoiceForContract('contract_zoya_01');
        expect(reloaded?.taxRate, 0.15);
        expect(reloaded?.settlementCurrency, 'EUR');
        expect((await repo.getAllInvoices()).isNotEmpty, isTrue);
      },
    );
  });
}

import 'dart:io';

import 'package:agora_market_app/core/theme/app_theme.dart';
import 'package:agora_market_app/core/utils/invoice_export_engine.dart';
import 'package:agora_market_app/domain/entities/chat_entities.dart';
import 'package:agora_market_app/presentation/chat/chat_inbox_view.dart';
import 'package:agora_market_app/presentation/chat/chat_provider.dart';
import 'package:agora_market_app/presentation/chat/widgets/contract_proposal_card.dart';
import 'package:agora_market_app/presentation/chat/widgets/invoice_receipt_view.dart';
import 'package:agora_market_app/presentation/chat/widgets/invoice_share_sheet.dart';
import 'package:agora_market_app/presentation/profile/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../mocks/mock_repositories.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const completedOffer = ContractOffer(
    id: 'contract_widget_01',
    conversationId: 'conv_01',
    title: 'High-Concurrency Real-Time Escrow Engine',
    budget: 4000.0,
    currency: 'USD',
    deliveryDays: 14,
    status: 'COMPLETED',
    terms:
        'Delivered adaptive split layout, offline DB schema, and PDF exporter.',
    createdAt: '2026-12-26T09:00:00Z',
  );

  Future<Widget> buildTestApp({
    required Widget home,
    required ChatProvider chatProvider,
    bool darkMode = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ChatProvider>.value(value: chatProvider),
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => ProfileProvider(
            profileRepository: MockProfileRepository(),
            marketplaceRepository: MockMarketplaceRepository(),
            prefs: prefs,
          ),
        ),
      ],
      child: MaterialApp(
        theme: darkMode ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: home,
      ),
    );
  }

  group('Sprint 32 InvoiceReceiptView & Export Widget Tests', () {
    testWidgets(
      'Displays itemized fee breakdown, tax adjustments, hash, and exports PDF file',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockRepo = MockChatRepository();
        mockRepo.contracts[completedOffer.id] = completedOffer;
        final chatProvider = ChatProvider(repository: mockRepo);
        await chatProvider.loadConversations();

        final invoice = InvoiceExportEngine.buildFromContract(
          offer: completedOffer,
          clientName: 'Ayesha Khan',
          settlementCurrency: 'USD',
          issuedAtIso: '2026-12-26T12:00:00Z',
        );
        await mockRepo.saveInvoice(invoice);

        final tempDir = Directory.systemTemp.createTempSync(
          'agora_widget_pdf_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        await tester.pumpWidget(
          await buildTestApp(
            chatProvider: chatProvider,
            darkMode: false,
            home: InvoiceReceiptView(
              initialInvoice: invoice,
              exportDirectory: tempDir,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Escrow Fee & Tax Breakdown'), findsOneWidget);
        expect(find.text(invoice.invoiceNumber), findsOneWidget);
        expect(find.text(invoice.transactionHash), findsOneWidget);
        expect(find.text('\$3480.00 USD'), findsOneWidget);

        // Adjust tax rate to 15% and switch currency to PKR
        await tester.ensureVisible(find.text('Tax 15%'));
        await tester.tap(find.text('Tax 15%'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('PKR'));
        await tester.tap(find.text('PKR'));
        await tester.pumpAndSettle();

        expect(find.text('\$3200.00 USD'), findsOneWidget);

        // One-tap Export PDF
        await tester.tap(find.text('Export PDF'));
        await tester.pumpAndSettle();

        expect(find.textContaining('PDF Document Ready'), findsOneWidget);
        expect(tempDir.listSync().length, 1);

        // Open Share Receipt sheet and copy formatted receipt
        await tester.tap(find.text('Share Receipt'));
        await tester.pumpAndSettle();

        expect(find.byType(InvoiceShareSheet), findsOneWidget);
        expect(find.text('Share Settlement Receipt'), findsOneWidget);

        await tester.tap(find.text('Copy Plaintext Ledger Receipt'));
        await tester.pumpAndSettle();

        expect(
          find.text('Formatted invoice receipt copied to clipboard.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'ContractProposalCard transitions ACCEPTED milestone to COMPLETED and opens invoice',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockRepo = MockChatRepository();
        const acceptedOffer = ContractOffer(
          id: 'contract_01',
          conversationId: 'conv_01',
          title: 'UI Architecture Overhaul',
          budget: 3500.0,
          currency: 'USD',
          deliveryDays: 14,
          status: 'ACCEPTED',
          terms: 'Milestone 1 and 2 delivery.',
          createdAt: '2026-12-26T00:00:00Z',
        );
        mockRepo.contracts['contract_01'] = acceptedOffer;
        final chatProvider = ChatProvider(repository: mockRepo);
        await chatProvider.loadConversations();

        await tester.pumpWidget(
          await buildTestApp(
            chatProvider: chatProvider,
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: ContractProposalCard(offer: acceptedOffer),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Complete & Issue Invoice'), findsOneWidget);
        await tester.tap(find.text('Complete & Issue Invoice'));
        await tester.pumpAndSettle();

        expect(find.byType(InvoiceReceiptView), findsOneWidget);
        expect(
          chatProvider.getContractOffer('contract_01')?.status,
          'COMPLETED',
        );
      },
    );

    testWidgets(
      'Zero RenderFlex overflow on 800x360 landscape viewport in InvoiceReceiptView and ShareSheet',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockRepo = MockChatRepository();
        final chatProvider = ChatProvider(repository: mockRepo);
        await chatProvider.loadConversations();

        final invoice = InvoiceExportEngine.buildFromContract(
          offer: completedOffer,
          clientName: 'Ayesha Khan',
        );

        await tester.pumpWidget(
          await buildTestApp(
            chatProvider: chatProvider,
            home: InvoiceReceiptView(initialInvoice: invoice),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Escrow Fee & Tax Breakdown'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Scroll Share Receipt button into view and open ShareSheet inside 800x360 landscape
        await tester.ensureVisible(find.text('Share Receipt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Share Receipt'));
        await tester.pumpAndSettle();

        expect(find.byType(InvoiceShareSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('ChatInboxView opens Escrow Invoices ledger sheet cleanly', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mockRepo = MockChatRepository();
      mockRepo.contracts[completedOffer.id] = completedOffer;
      final chatProvider = ChatProvider(repository: mockRepo);
      await chatProvider.loadConversations();

      await tester.pumpWidget(
        await buildTestApp(
          chatProvider: chatProvider,
          home: const ChatInboxView(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Escrow Invoices & Receipts'));
      await tester.pumpAndSettle();

      expect(find.text('Escrow Contracts & Invoice Ledger'), findsOneWidget);
      expect(find.text(completedOffer.title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/database/app_database.dart';
import '../../domain/entities/chat_entities.dart';
import '../../domain/entities/contract_invoice.dart';
import '../../domain/repositories/chat_repository.dart';

class ChatRepositoryImpl implements ChatRepository {
  final AppDatabase _database;

  ChatRepositoryImpl({AppDatabase? database})
    : _database = database ?? AppDatabase();

  @override
  Future<List<ChatConversation>> getConversations() async {
    final db = await _database.database;
    final rows = await db.query('chat_conversations');
    return rows.map((r) => ChatConversation.fromMap(r)).toList();
  }

  @override
  Future<List<ChatMessage>> getMessages(String conversationId) async {
    final db = await _database.database;
    final rows = await db.query(
      'chat_messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'timestamp ASC',
    );
    return rows.map((r) => ChatMessage.fromMap(r)).toList();
  }

  @override
  Future<void> sendMessage(ChatMessage message) async {
    final db = await _database.database;
    await db.insert('chat_messages', message.toMap());

    // Update conversation last_message
    await db.update(
      'chat_conversations',
      {
        'last_message': message.isContract
            ? 'Contract Proposal Sent'
            : message.text,
        'last_message_time': message.timestamp,
      },
      where: 'id = ?',
      whereArgs: [message.conversationId],
    );
  }

  @override
  Future<List<ContractOffer>> getAllContractOffers() async {
    final db = await _database.database;
    final rows = await db.query('contract_offers', orderBy: 'created_at DESC');
    return rows.map((r) => ContractOffer.fromMap(r)).toList();
  }

  @override
  Future<ContractOffer?> getContractOffer(String contractId) async {
    final db = await _database.database;
    final rows = await db.query(
      'contract_offers',
      where: 'id = ?',
      whereArgs: [contractId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ContractOffer.fromMap(rows.first);
  }

  @override
  Future<void> createContractOffer(ContractOffer offer) async {
    final db = await _database.database;
    await db.insert('contract_offers', offer.toMap());
  }

  @override
  Future<void> updateContractStatus(String contractId, String status) async {
    final db = await _database.database;
    await db.update(
      'contract_offers',
      {'status': status},
      where: 'id = ?',
      whereArgs: [contractId],
    );
  }

  @override
  Future<void> submitDispute(EscrowDispute dispute) async {
    final db = await _database.database;
    await db.insert('escrow_disputes', dispute.toMap());
    await db.update(
      'contract_offers',
      {'status': 'DISPUTED'},
      where: 'id = ?',
      whereArgs: [dispute.contractId],
    );
  }

  @override
  Future<EscrowDispute?> getDisputeForContract(String contractId) async {
    final db = await _database.database;
    final rows = await db.query(
      'escrow_disputes',
      where: 'contract_id = ?',
      whereArgs: [contractId],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return EscrowDispute.fromMap(rows.first);
  }

  @override
  Future<void> resolveDispute({
    required String disputeId,
    required String contractId,
    required String resolutionStatus,
    required String resolutionNotes,
  }) async {
    final db = await _database.database;
    final now = DateTime.now().toIso8601String();
    await db.update(
      'escrow_disputes',
      {
        'status': resolutionStatus,
        'resolution_notes': resolutionNotes,
        'resolved_at': now,
      },
      where: 'id = ?',
      whereArgs: [disputeId],
    );

    await db.update(
      'contract_offers',
      {'status': 'RESOLVED'},
      where: 'id = ?',
      whereArgs: [contractId],
    );
  }

  @override
  Future<List<ContractInvoice>> getAllInvoices() async {
    final db = await _database.database;
    final rows = await db.query('contract_invoices', orderBy: 'issued_at DESC');
    return rows.map((r) => ContractInvoice.fromMap(r)).toList();
  }

  @override
  Future<ContractInvoice?> getInvoiceForContract(String contractId) async {
    final db = await _database.database;
    final rows = await db.query(
      'contract_invoices',
      where: 'contract_id = ?',
      whereArgs: [contractId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ContractInvoice.fromMap(rows.first);
  }

  @override
  Future<void> saveInvoice(ContractInvoice invoice) async {
    final db = await _database.database;
    await db.insert(
      'contract_invoices',
      invoice.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}

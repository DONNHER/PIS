import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/lending_models.dart';

class TransactionRepository {
  final SupabaseClient _client;

  TransactionRepository(this._client);

  Future<List<TransactionModel>> getTransactions({
    int offset = 0,
    int limit = 10,
    String? sortBy,
    List<String>? typesIn,
    String? status,
  }) async {
    try {
      var query = _client.from('transactions').select('*, shareholders(full_name)');

      if (typesIn != null && typesIn.isNotEmpty) {
        query = query.filter('type', 'in', typesIn);
      }

      if (status != null && status != 'All') {
        query = query.eq('status', status);
      }

      final response = await query
          .order(sortBy ?? 'date', ascending: false)
          .range(offset, offset + limit - 1);

      return (response as List)
          .map((json) => TransactionModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error getting transactions: $e');
      return [];
    }
  }

  Future<int> getTransactionsCount({
    List<String>? typesIn,
    String? status,
  }) async {
    try {
      // Use the same pattern as shareholder_repository.dart
      var query = _client.from('transactions').select('id');

      if (typesIn != null && typesIn.isNotEmpty) {
        query = query.filter('type', 'in', typesIn);
      }

      if (status != null && status != 'All') {
        query = query.eq('status', status);
      }

      final response = await query.count(CountOption.exact);
      return response.count;
    } catch (e) {
      debugPrint('Error getting transactions count: $e');
      return 0;
    }
  }

  Future<List<TransactionModel>> getTransactionsByShareholderId(String shareholderId) async {
    try {
      final response = await _client
          .from('transactions').select('*, shareholders(full_name)')
          .eq('shareholder_id', shareholderId)
          .order('date', ascending: false);

      return (response as List)
          .map((json) => TransactionModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error getting transactions for shareholder: $e');
      return [];
    }
  }

  Future<List<TransactionModel>> getUserTransactions({
    required String shareholderId,
    int limit = 5,
    List<String>? typesIn,
  }) async {
    try {
      var query = _client
          .from('transactions')
          .select('*, shareholders(full_name)')
          .eq('shareholder_id', shareholderId);

      if (typesIn != null && typesIn.isNotEmpty) {
        query = query.filter('type', 'in', typesIn);
      }

      final response = await query
          .order('date', ascending: false)
          .limit(limit);

      return (response as List)
          .map((json) => TransactionModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error getting user transactions: $e');
      return [];
    }
  }

  Future<List<TransactionModel>> getTransactionsByReferenceId(String referenceId) async {
    try {
      final response = await _client
          .from('transactions')
          .select('*, shareholders(full_name)')
          .eq('reference_id', referenceId)
          .order('date', ascending: false);

      return (response as List)
          .map((json) => TransactionModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error getting transactions by reference: $e');
      return [];
    }
  }

  Future<void> deleteTransaction(String id) async {
    try {
      await _client.from('transactions').delete().eq('id', id);
    } catch (e) {
      throw Exception('Failed to delete transaction: $e');
    }
  }

  /// ✨ ADDED: Inserts a new capital deposit record into the 'transactions' table
  Future<void> insertTransaction(Map<String, dynamic> data) async {
    try {
      debugPrint('--- 📝 REPO: INSERTING TRANSACTION ---');
      await _client.from('transactions').insert(data);
      debugPrint('✅ REPO: Transaction insert complete.');
    } on PostgrestException catch (e) {
      debugPrint('PostgrestException in insertTransaction: ${e.message}');
      throw Exception('Database payload error: ${e.message}');
    } catch (e) {
      debugPrint('General error in insertTransaction: $e');
      throw Exception('Failed to record transaction history: $e');
    }
  }

  /// ✨ UPDATED: Added ipAddress to the logging parameters
  Future<void> logActivity({
    required String action,
    required String details,
    required String shareholderId,
    String? ipAddress, // 👈 Added optional IP address parameter
  }) async {
    try {
      debugPrint('--- 📝 REPO: LOGGING ACTIVITY TRACKER ---');

      final Map<String, dynamic> logPayload = {
        'shareholder_id': shareholderId,
        'action': action,
        'description': details, // Assumes Option B from earlier adjustment
        'created_at': DateTime.now().toIso8601String(),
      };

      // Only append ip_address if it successfully resolved
      if (ipAddress != null) {
        logPayload['ip_address'] = ipAddress;
      }

      await _client.from('activity_logs').insert(logPayload);
      debugPrint('✅ REPO: Activity log insert complete with IP: $ipAddress');
    } on PostgrestException catch (e) {
      debugPrint('PostgrestException in logActivity: ${e.message}');
    } catch (e) {
      debugPrint('General error in logActivity: $e');
    }
  }
}
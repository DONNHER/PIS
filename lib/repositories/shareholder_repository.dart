import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shareholder_model.dart';

class ShareholderRepository {
  final SupabaseClient _client;

  const ShareholderRepository(this._client);

  Future<ShareholderModel?> getShareholderByEmail(String email) async {
    try {
      final response = await _client
          .from('shareholders')
          .select()
          .eq('email', email)
          .maybeSingle();

      if (response == null) return null;
      return ShareholderModel.fromJson(response);
    } catch (e) {
      debugPrint('Error getting shareholder by email: $e');
      return null;
    }
  }

  /// Bridges the Supabase Auth UUID directly to the Shareholder Profile user_id column
  Future<ShareholderModel?> getShareholderByUserId(String authUuid) async {
    try {
      debugPrint('--- 🔍 REPO: FETCHING BY AUTH UUID ---');
      debugPrint('Searching shareholders.user_id for: $authUuid');

      final response = await _client
          .from('shareholders')
          .select()
          .eq('user_id', authUuid) 
          .maybeSingle();

      if (response == null) {
        debugPrint('❌ RESULT: No record found for Auth UUID: $authUuid');
        return null;
      }

      debugPrint('✅ RESULT: Found Profile for ${response['full_name']}');
      return ShareholderModel.fromJson(response);
    } catch (e) {
      debugPrint('ShareholderRepo ERROR: $e');
      return null;
    }
  }

  Future<void> addShareholder(Map<String, dynamic> data) async {
    try {
      await _client.from('shareholders').insert(data);
    } on PostgrestException catch (e) {
      throw Exception('Failed to add shareholder: ${e.message}');
    } catch (e) {
      throw Exception('Failed to add shareholder: $e');
    }
  }

  Future<List<ShareholderModel>> getShareholders({
    int offset = 0,
    int limit = 10,
    String? sortBy,
  }) async {
    try {
      final sortColumn = sortBy == 'Amount' ? 'total_share_capital' : 'full_name';
      final response = await _client
          .from('shareholders')
          .select('*')
          .order(sortColumn, ascending: sortBy != 'Amount')
          .range(offset, offset + limit - 1);

      return (response as List)
          .map((json) => ShareholderModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error in getShareholders: $e');
      return [];
    }
  }

  Future<ShareholderModel?> getShareholderById(String id) async {
    try {
      final response = await _client
          .from('shareholders')
          .select('*')
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      return ShareholderModel.fromJson(response);
    } catch (e) {
      debugPrint('Error getting shareholder by ID: $e');
      return null;
    }
  }

  Future<int> getShareholdersCount() async {
    try {
      final response = await _client
          .from('shareholders')
          .select('id')
          .count(CountOption.exact);
      return response.count;
    } catch (e) {
      debugPrint('Error getting shareholders count: $e');
      return 0;
    }
  }

  Future<Map<String, dynamic>> getPaginatedShareholders({
    required int offset,
    required int limit,
    String? sortBy,
  }) async {
    try {
      final response = await _client
          .from('shareholders')
          .select('*')
          .order(sortBy == 'Amount' ? 'total_share_capital' : 'full_name',
          ascending: sortBy != 'Amount')
          .range(offset, offset + limit - 1)
          .count(CountOption.exact);

      final List<dynamic> data = response.data as List<dynamic>;
      return {
        'data': data.map((json) => ShareholderModel.fromJson(json)).toList(),
        'count': response.count,
      };
    } catch (e) {
      debugPrint('ShareholderRepo Error (getPaginatedShareholders): $e');
      return {'data': [], 'count': 0};
    }
  }

  Future<void> deleteShareholder(String id) async {
    await _client.from('shareholders').delete().eq('id', id);
  }

  Future<void> seedShareholders() async {
    debugPrint('SeedShareholders: Development placeholder called.');
  }

  Future<void> updateShareCapital(String id, double newTotalCapital) async {
    try {
      debugPrint('--- 📝 REPO: UPDATING SHARE CAPITAL ---');
      await _client
          .from('shareholders')
          .update({
        'total_share_capital': newTotalCapital,
      })
          .eq('id', id);
    } on PostgrestException catch (e) {
      throw Exception('Database update failed: ${e.message}');
    } catch (e) {
      throw Exception('Failed to update share capital: $e');
    }
  }
}

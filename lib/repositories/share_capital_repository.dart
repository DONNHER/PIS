import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/share_capital_model.dart';

class ShareCapitalRepository {
  final SupabaseClient _client;

  const ShareCapitalRepository(this._client);

  Future<List<ShareCapitalModel>> getShareCapitals({
    int offset = 0,
    int limit = 10,
    String? sortBy,
  }) async {
    try {
      final sortColumn = sortBy == 'Amount' ? 'amount' : 'created_at';

      debugPrint('ShareCapitalRepo: Fetching capitals (offset: $offset, limit: $limit)');

      final response = await _client
          .from('share_capitals')
          .select('*')
          .order(sortColumn, ascending: false)
          .range(offset, offset + limit - 1);

      debugPrint('ShareCapitalRepo: Received ${response.length} rows');

      return (response as List)
          .map((json) => ShareCapitalModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (e) {
      debugPrint('ShareCapitalRepo ERROR (getShareCapitals): ${e.message} | Details: ${e.details}');
      throw Exception('Failed to fetch share capitals: ${e.message}');
    } catch (e) {
      debugPrint('ShareCapitalRepo UNEXPECTED ERROR: $e');
      rethrow;
    }
  }

  Future<int> getShareCapitalsCount() async {
    try {
      final response = await _client
          .from('share_capitals')
          .select('id')
          .count(CountOption.exact);

      debugPrint('ShareCapitalRepo: Total count in DB: ${response.count}');
      return response.count;
    } catch (e) {
      debugPrint('ShareCapitalRepo ERROR (getShareCapitalsCount): $e');
      return 0;
    }
  }

  Future<void> addShareCapital(ShareCapitalModel capital) async {
    try {
      debugPrint('ShareCapitalRepo: Adding capital for ID: ${capital.id}');
      await _client.from('share_capitals').insert(capital.toJson());
      debugPrint('ShareCapitalRepo: Add successful');
    } on PostgrestException catch (e) {
      debugPrint('ShareCapitalRepo ERROR (addShareCapital): ${e.message} | Hint: ${e.hint}');
      throw Exception('Failed to add share capital: ${e.message}');
    }
  }

  Future<void> deleteShareCapital(String id) async {
    try {
      debugPrint('ShareCapitalRepo: Deleting ID: $id');
      await _client.from('share_capitals').delete().eq('id', id);
      debugPrint('ShareCapitalRepo: Delete successful');
    } on PostgrestException catch (e) {
      debugPrint('ShareCapitalRepo ERROR (deleteShareCapital): ${e.message}');
      throw Exception('Failed to delete share capital: ${e.message}');
    }
  }
}
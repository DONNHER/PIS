import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/activity_log_model.dart';

class ActivityLogRepository {
  final SupabaseClient _client;

  const ActivityLogRepository(this._client);

  Future<List<ActivityLogModel>> getActivityLogs({
    int offset = 0,
    int limit = 10,
    String? dateFilter,
    DateTime? startDate,
    DateTime? endDate,
    String? userId,
    String? shareholderId,
  }) async {
    try {
      var query = _client.from('activity_logs').select('*');

      // 1. Filter by Profile/User
      if (shareholderId != null) {
        query = query.eq('shareholder_id', shareholderId);
      } else if (userId != null) {
        query = query.eq('user_id', userId);
      }

      // 2. Filter by Date
      if (startDate != null) {
        query = query.gte('created_at', startDate.toIso8601String());
      }
      if (endDate != null) {
        // Adjust end date to the end of the day
        final adjustedEnd = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
        query = query.lte('created_at', adjustedEnd.toIso8601String());
      } else if (dateFilter != null && dateFilter != 'All' && dateFilter != 'Custom') {
        final start = _getStartDate(dateFilter);
        if (start != null) {
          query = query.gte('created_at', start.toIso8601String());
        }
      }
      
      final response = await query
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      return (response as List)
          .map((json) => ActivityLogModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch activity logs: ${e.message}');
    } catch (e) {
      debugPrint('ActivityLogRepo Error: $e');
      return [];
    }
  }

  Future<int> getActivityLogsCount({
    String? userId, 
    String? shareholderId,
    String? dateFilter,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      var query = _client.from('activity_logs').select('id');
      
      if (shareholderId != null) {
        query = query.eq('shareholder_id', shareholderId);
      } else if (userId != null) {
        query = query.eq('user_id', userId);
      }

      if (startDate != null) {
        query = query.gte('created_at', startDate.toIso8601String());
      }
      if (endDate != null) {
        final adjustedEnd = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
        query = query.lte('created_at', adjustedEnd.toIso8601String());
      } else if (dateFilter != null && dateFilter != 'All' && dateFilter != 'Custom') {
        final start = _getStartDate(dateFilter);
        if (start != null) {
          query = query.gte('created_at', start.toIso8601String());
        }
      }

      final response = await query.count(CountOption.exact);
      return response.count;
    } catch (e) {
      debugPrint('Error getting activity logs count: $e');
      return 0;
    }
  }

  DateTime? _getStartDate(String filter) {
    final now = DateTime.now();
    if (filter == 'Today') {
      return DateTime(now.year, now.month, now.day);
    } else if (filter == 'This Week') {
      final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
      return DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);
    } else if (filter == 'This Month') {
      return DateTime(now.year, now.month, 1);
    }
    return null;
  }

  Future<void> logActivity(ActivityLogModel log) async {
    try {
      await _client.from('activity_logs').insert(log.toJson());
    } on PostgrestException catch (e) {
      debugPrint('Error logging activity: ${e.message}');
    }
  }

  Future<void> deleteActivityLog(String id) async {
    try {
      await _client.from('activity_logs').delete().eq('id', id);
    } on PostgrestException catch (e) {
      throw Exception('Failed to delete activity log: ${e.message}');
    }
  }
}

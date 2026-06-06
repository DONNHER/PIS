import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/notification_model.dart';

class NotificationRepository {
  final SupabaseClient _client;

  NotificationRepository(this._client);

  /// Subscribes to real-time updates for notifications
  Stream<List<NotificationModel>> subscribeToNotifications({
    required String shareholderId, // Use the Shareholder PK (af66faef...)
  }) {
    debugPrint('🔔 NotificationRepo: Subscribing for Shareholder PK: $shareholderId');

    // Filters for notifications where user is the primary target OR a listed co-maker
    return _client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((data) {
      return data
          .map((json) => NotificationModel.fromJson(json))
          .where((n) => n.shareholderId == shareholderId || n.comakerId == shareholderId)
          .toList();
    });
  }

  /// One-time fetch for notifications (Uses optimized server-side OR filter)
  Future<List<NotificationModel>> getNotifications(String shareholderId) async {
    try {
      final response = await _client
          .from('notifications')
          .select()
          .or('shareholder_id.eq.$shareholderId,comaker_id.eq.$shareholderId')
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => NotificationModel.fromJson(json))
          .toList();
    } catch (e) {
      debugPrint('Error fetching notifications: $e');
      return [];
    }
  }

  Future<void> markAsRead(String id) async {
    await _client.from('notifications').update({'is_unread': false}).eq('id', id);
  }

  Future<void> markAllAsRead(String shareholderId) async {
    await _client.from('notifications')
        .update({'is_unread': false})
        .or('shareholder_id.eq.$shareholderId,comaker_id.eq.$shareholderId');
  }
}

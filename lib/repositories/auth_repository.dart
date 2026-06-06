import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}

class AuthRepository {
  final SupabaseClient _client;

  const AuthRepository(this._client);

  Future<UserModel> register({
    required String email,
    required String password,
    required String username,
    required String firstname,
    required String lastname,
    required UserRole role,
  }) async {
    AuthResponse? response;
    try {
      response = await _client.auth.signUp(
        email: email,
        password: password,
        data: {
          'username': username,
          'firstname': firstname,
          'lastname': lastname,
          'role': role.name,
        },
      );

      if (response.user == null) {
        throw const AuthException('Registration failed. Please try again.');
      }

      return await _fetchProfile(response.user!.id, email: email);

    } on AuthApiException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('already registered') || msg.contains('already been registered') || msg.contains('user already exists')) {
        final existingUser = await findUserByContact(email);
        if (existingUser != null) {
          throw const AuthException('An account with this email already exists.');
        } else {
          throw const AuthException('Account exists but profile setup is incomplete. Please try logging in to finish setup.');
        }
      }
      throw AuthException(e.message);
    } catch (e) {
      if (response?.user != null) {
        throw AuthException('Account created, but profile generation failed: ${e.toString().replaceAll('Exception: ', '')}');
      }
      throw AuthException('Registration failed: $e');
    }
  }

  Future<UserModel?> findUserByContact(String email) async {
    try {
      final data = await _client.from('users').select().eq('email', email).maybeSingle();
      if (data != null) return UserModel.fromJson(data);
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (response.user == null) {
        throw const AuthException('Login failed.');
      }

      return await _fetchProfile(response.user!.id, email: email);
    } on AuthApiException catch (e) {
      throw AuthException(e.message);
    } catch (e) {
      throw AuthException('Login failed: $e');
    }
  }

  Future<void> logout() async {
    await _client.auth.signOut();
  }

  Future<UserModel> _fetchProfile(String authId, {String? email}) async {
    const maxAttempts = 3;
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final data = await _client
            .from('users')
            .select()
            .eq('id', authId)
            .maybeSingle();

        if (data != null) return UserModel.fromJson(data);
      } catch (_) {}
      await Future.delayed(Duration(milliseconds: 500 * attempt));
    }

    try {
      final user = _client.auth.currentUser;
      if (user != null && user.id == authId) {
        final meta = user.userMetadata ?? {};

        final Map<String, dynamic> newUserRow = {
          'id': authId, 
          'email': email ?? user.email,
          'username': meta['username'] ?? email?.split('@')[0] ?? 'user',
          'firstname': meta['firstname'] ?? 'Firstname',
          'lastname': meta['lastname'] ?? 'Lastname',
          'role': meta['role'] ?? 'shareholder',
        };

        debugPrint('⚙️ [DB WRITE] Repository attempting manual fallback row creation...');
        final freshInsert = await _client.from('users').insert(newUserRow).select().single();
        return UserModel.fromJson(freshInsert);
      }
    } catch (e) {
      debugPrint('❌ [DB WRITING ERROR] Critical failure: $e');
    }

    throw const AuthException('Profile registration could not be completed at this time.');
  }

  Future<UserModel?> restoreSession() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try { return await _fetchProfile(user.id); } catch (_) { return null; }
  }
}

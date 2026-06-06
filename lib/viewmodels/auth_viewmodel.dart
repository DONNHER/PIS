import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;
import 'dart:io';
import '../models/user_model.dart';
import '../models/activity_log_model.dart';
import '../repositories/auth_repository.dart';
import '../repositories/activity_log_repository.dart';
import '../services/authorization_service.dart';
import '../services/role_based_router.dart';

enum AuthStatus {
  initial,
  loading,
  authenticated,
  unauthenticated,
  error,
}

class AuthViewModel extends ChangeNotifier {
  final AuthRepository _repository;
  final ActivityLogRepository? _activityLogRepo;

  AuthStatus _status = AuthStatus.initial;
  UserModel? _currentUser;
  String? _errorMessage;

  bool _obscurePassword = true;
  bool _agreeToTerms = false;

  AuthViewModel(this._repository, [this._activityLogRepo]);

  AuthStatus get status => _status;
  UserModel? get currentUser => _currentUser;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _status == AuthStatus.authenticated;
  bool get isLoading => _status == AuthStatus.loading;
  bool get obscurePassword => _obscurePassword;
  bool get agreeToTerms => _agreeToTerms;

  AuthorizationService? get authorizationService {
    if (_currentUser == null) return null;
    return AuthorizationService(_currentUser!.role);
  }

  String? get dashboardRoute {
    if (_currentUser == null) return null;
    return RoleBasedRouter.getDashboardRoute(_currentUser!.role);
  }

  bool canAccessRoute(String routeName) {
    if (_currentUser == null) return false;
    return RoleBasedRouter.hasAccess(_currentUser!.role, routeName);
  }

  void togglePasswordVisibility() {
    _obscurePassword = !_obscurePassword;
    notifyListeners();
  }

  void setAgreeToTerms(bool value) {
    _agreeToTerms = value;
    notifyListeners();
  }

  Future<String> _getDeviceIp() async {
    try {
      if (kIsWeb) return 'Web Client';

      for (var interface in await NetworkInterface.list()) {
        for (var addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
            return addr.address;
          }
        }
      }
      return 'Unknown IP';
    } catch (e) {
      return 'Error detecting IP';
    }
  }

  Future<void> logActivity(String action, String description) async {
    if (_currentUser != null && _activityLogRepo != null) {
      final ip = await _getDeviceIp();
      final log = ActivityLogModel(
        id: '',
        userId: _currentUser!.id,
        action: action,
        ipAddress: ip,
        createdAt: DateTime.now(),
        description: description,
      );
      await _activityLogRepo.logActivity(log);
    }
  }

  Future<void> restoreSession() async {
    _status = AuthStatus.loading;
    notifyListeners();

    final user = await _repository.restoreSession();
    if (user != null) {
      _currentUser = user;
      _status = AuthStatus.authenticated;
      await logActivity('SESSION_RESTORED', 'User session was automatically restored');
    } else {
      _status = AuthStatus.unauthenticated;
    }
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      _currentUser = await _repository.login(
        email: email.trim(),
        password: password,
      );

      if (_currentUser != null) {
        final authId = Supabase.instance.client.auth.currentUser?.id;
        debugPrint('🚀 [AUTH LOGIN DEBUG] Login successful');
        debugPrint('🆔 Internal User ID: ${_currentUser!.id}');
        debugPrint('🔑 Supabase Auth UUID: $authId');
        debugPrint('🛡️ User Role: ${_currentUser!.role}');
        debugPrint('──────────────────────────────────────────────────');
      }

      _status = AuthStatus.authenticated;
      final ip = await _getDeviceIp();
      final platform = kIsWeb ? 'Chrome/Web' : Platform.operatingSystem;
      await logActivity('LOGIN', 'Logged in via $platform (IP: $ip)');

      notifyListeners();
      return true;
    } on AuthException catch (e) {
      _status = AuthStatus.error;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _status = AuthStatus.error;
      _errorMessage = 'An unexpected error occurred.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> register({
    required String username,
    required String email,
    required String password,
    required String firstName,
    required String lastName,
    required UserRole role,
  }) async {
    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      _currentUser = await _repository.register(
        username: username.trim(),
        email: email.trim(),
        password: password,
        firstname: firstName.trim(),
        lastname: lastName.trim(),
        role: role,
      );

      // ─── REGISTRATION SUCCESS DEBUG TRACKER ──────────────────────────
      if (_currentUser != null) {
        debugPrint('✨ [REGISTRATION DEBUG] New account successfully saved to table!');
        debugPrint('👤 Name: $firstName $lastName ($username)');
        debugPrint('📧 Email: $email');
        debugPrint('🛡️ Assigned Role: ${role.name.toUpperCase()}');

        if (role == UserRole.shareholder) {
          debugPrint('📈 [ROLE EXCLUSIVE] Shareholder record finalized inside app layout.');
        } else {
          debugPrint('💼 [ROLE EXCLUSIVE] Internal administrative user created.');
        }
        debugPrint('──────────────────────────────────────────────────');
      }

      _status = AuthStatus.authenticated;
      await logActivity('REGISTER', 'New user account created for $firstName $lastName');
      notifyListeners();
      return true;
    } on AuthException catch (e) {
      _status = AuthStatus.error;
      _errorMessage = e.message;

      debugPrint('❌ [REGISTRATION CONTROLLED EXCEPTION]');
      debugPrint('⚠️ Error: ${e.message}');
      debugPrint('──────────────────────────────────────────────────');

      notifyListeners();
      return false;
    } catch (e) {
      _status = AuthStatus.error;
      _errorMessage = 'An unexpected error occurred.';

      debugPrint('💥 [REGISTRATION UNEXPECTED CRASH]');
      debugPrint('⚠️ Native Stack Exception: $e');
      debugPrint('──────────────────────────────────────────────────');

      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    await logActivity('LOGOUT', 'User logged out');
    await _repository.logout();
    _currentUser = null;
    _status = AuthStatus.unauthenticated;
    _errorMessage = null;
    notifyListeners();
  }

  void clearError() {
    if (_status == AuthStatus.error) {
      _status = AuthStatus.unauthenticated;
    }
    _errorMessage = null;
    notifyListeners();
  }

  void reset() {
    _status = AuthStatus.initial;
    _currentUser = null;
    _errorMessage = null;
    _obscurePassword = true;
    _agreeToTerms = false;
    notifyListeners();
  }
}

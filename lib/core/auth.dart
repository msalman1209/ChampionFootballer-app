import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'models.dart';
import 'push_notifications.dart';

/// Auth state, mirroring the website's auth flow
/// (web frontend src/lib/api.ts `authAPI` + src/lib/authStorage.ts).
///
/// Endpoints (POST, JSON body):
///   /auth/login              { user: { email, password } } -> { user, token }
///   /auth/register           { user: {...} }               -> { user, token }
///   /auth/verify-registration { email, code }
///   /auth/resend-verification { email }
///   /auth/reset-password     { email }
///   /auth/verify-reset-code  { email, code }
///   /auth/verify-otp        { email, code }
///   /auth/logout             (authenticated)
///   /auth/data               (authenticated) -> current user
///
/// The token + user are persisted with SharedPreferences so the app
/// stays signed in, exactly like the website session.
class AuthService extends ChangeNotifier {
  AuthService(this._api, {PushNotificationService? pushNotifications})
      : _push = pushNotifications;

  final ApiClient _api;

  /// Push notifications hook (optional). All calls are best-effort and
  /// guarded inside the service, so auth never breaks if push fails.
  final PushNotificationService? _push;

  static const _kToken = 'cf_token';
  static const _kUser = 'cf_user';

  User? _user;
  bool _initialised = false;
  bool _busy = false;
  String? _error;

  User? get user => _user;
  bool get isLoggedIn => _user != null && _api.token != null;
  bool get initialised => _initialised;
  bool get busy => _busy;
  String? get error => _error;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_kToken);
    final userJson = prefs.getString(_kUser);
    if (token != null && token.isNotEmpty) {
      _api.token = token;
      if (userJson != null) {
        try {
          _user = User.fromJson(jsonDecode(userJson) as Map<String, dynamic>);
        } catch (_) {
          _user = null;
        }
      }
      // Refresh the session from the server when possible.
      try {
        final data = await _api.get('/auth/data');
        final map = _extractUserMap(data);
        if (map != null) {
          _user = User.fromJson(map);
          await _persist();
        }
      } catch (_) {
        // Offline or expired token: keep the cached user, the next
        // authorised call will surface a 401 and force a fresh login.
      }
    }
    _initialised = true;
    notifyListeners();
    if (isLoggedIn) {
      // Session restored: silently re-register the push token.
      unawaited(_push?.registerTokenIfPermitted() ?? Future<void>.value());
    }
  }

  Map<String, dynamic>? _extractUserMap(dynamic data) {
    if (data is Map<String, dynamic>) {
      if (data['user'] is Map<String, dynamic>) {
        return data['user'] as Map<String, dynamic>;
      }
      if (data['id'] != null || data['email'] != null) return data;
    }
    return null;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (_api.token != null) {
      await prefs.setString(_kToken, _api.token!);
    } else {
      await prefs.remove(_kToken);
    }
    if (_user != null) {
      await prefs.setString(_kUser, jsonEncode(_user!.toJson()));
    } else {
      await prefs.remove(_kUser);
    }
  }

  Future<bool> login(String email, String password) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final data = await _api.post('/auth/login', body: {
        'user': {'email': email.trim(), 'password': password},
      });
      final map = data as Map<String, dynamic>;
      final token = map['token']?.toString();
      final userMap = _extractUserMap(map);
      if (token == null || token.isEmpty || userMap == null) {
        _error = map['error']?.toString() ??
            map['message']?.toString() ??
            'Login failed';
        return false;
      }
      _api.token = token;
      _user = User.fromJson(userMap);
      await _persist();
      unawaited(_push?.registerTokenIfPermitted() ??
          Future<void>.value());
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> register(Map<String, dynamic> fields) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final data = await _api.post('/auth/register', body: {'user': fields});
      final map = data as Map<String, dynamic>;
      final token = map['token']?.toString();
      final userMap = _extractUserMap(map);
      if (token != null && token.isNotEmpty && userMap != null) {
        _api.token = token;
        _user = User.fromJson(userMap);
        await _persist();
        unawaited(_push?.registerTokenIfPermitted() ??
            Future<void>.value());
        return true;
      }
      // Some accounts need email verification first; the caller checks
      // requiresVerification / email on the response via [error].
      _error = map['message']?.toString() ?? map['error']?.toString();
      return false;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> verifyRegistration(String email, String code) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final data = await _api.post('/auth/verify-registration',
          body: {'email': email.trim(), 'code': code.trim()});
      final map = data as Map<String, dynamic>;
      final token = map['token']?.toString();
      final userMap = _extractUserMap(map);
      if (token != null && token.isNotEmpty && userMap != null) {
        _api.token = token;
        _user = User.fromJson(userMap);
        await _persist();
        unawaited(_push?.registerTokenIfPermitted() ??
            Future<void>.value());
        return true;
      }
      _error = map['error']?.toString() ?? map['message']?.toString();
      return false;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> resendVerification(String email) async {
    try {
      await _api.post('/auth/resend-verification',
          body: {'email': email.trim()});
    } catch (_) {
      // Non-fatal: the login screen shows a generic message.
    }
  }

  Future<bool> requestPasswordReset(String email) async {
    try {
      await _api
          .post('/auth/reset-password', body: {'email': email.trim()});
      return true;
    } catch (e) {
      _error = e is ApiException ? e.message : e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    // Remove this device's push token first, while still authenticated.
    // Best effort: the service never throws.
    await _push?.removeDeviceToken();
    try {
      await _api.post('/auth/logout');
    } catch (_) {
      // Log out locally even if the server call fails.
    }
    _api.token = null;
    _user = null;
    await _persist();
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}

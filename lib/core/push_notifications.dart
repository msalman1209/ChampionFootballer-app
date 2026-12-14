import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'api.dart';
import 'routes.dart';

/// Firebase Cloud Messaging push notifications (mobile app only —
/// there is no web push).
///
/// Categories (shared contract with backend):
///   match_reminders — 24h + 1h before kickoff (toggleable)
///   stats_reminders — score uploaded + 24h after match end (toggleable)
///   achievements    — achievement unlocks + XP tier milestones (toggleable)
///   general         — every other in-app (Alerts) notification, mirrored
///                     to push by the backend; always sent, no toggle.
///
/// Backend API (Bearer auth, same base URL as every other call):
///   POST /notifications/devices         { token, platform }
///   POST /notifications/devices/remove  { token }
///   GET  /notifications/preferences     -> { preferences: {...} }
///   PUT  /notifications/preferences     any subset of the three booleans
///
/// Push payload data (all strings):
///   { category, type, screen, matchId, leagueId, url }
///   screen: match -> match detail, match_stats -> add stats / votes
///           (MatchPlayScreen), rewards -> rewards screen,
///           league -> league detail, home/unknown -> home.
///
/// Everything degrades gracefully until Firebase is configured
/// (android/app/google-services.json): [init] catches the failure,
/// [isConfigured] stays false and every method becomes a no-op, so the
/// app builds and runs exactly as before.
enum PushPermissionState {
  /// Firebase is not configured yet (no google-services.json).
  notConfigured,

  /// Permission granted (or provisional on iOS); pushes can arrive.
  granted,

  /// Permission denied; the user must enable it in device settings.
  denied,

  /// Permission has not been requested yet.
  notDetermined,
}

/// The three per-category preferences, mirroring the backend shape.
class NotificationPreferences {
  const NotificationPreferences({
    this.matchReminders = true,
    this.statsReminders = true,
    this.achievements = true,
  });

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    bool flag(String key) => json[key] is bool ? json[key] as bool : true;
    return NotificationPreferences(
      matchReminders: flag('matchReminders'),
      statsReminders: flag('statsReminders'),
      achievements: flag('achievements'),
    );
  }

  final bool matchReminders;
  final bool statsReminders;
  final bool achievements;

  NotificationPreferences copyWith({
    bool? matchReminders,
    bool? statsReminders,
    bool? achievements,
  }) {
    return NotificationPreferences(
      matchReminders: matchReminders ?? this.matchReminders,
      statsReminders: statsReminders ?? this.statsReminders,
      achievements: achievements ?? this.achievements,
    );
  }
}

/// Background message handler. Runs in its own isolate, so it must be a
/// top-level function. Messages with a notification payload are shown in
/// the system tray automatically by Android; this handler only needs to
/// initialise Firebase so data handling works in the background isolate.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Firebase not configured yet; nothing to do.
  }
}

class PushNotificationService {
  PushNotificationService(this._api);

  final ApiClient _api;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  /// Android notification channels, one per category. The ids are part
  /// of the shared contract with the backend payload.
  static const Map<String, String> _channelNames = {
    'match_reminders': 'Match reminders',
    'stats_reminders': 'Match statistics & voting reminders',
    'achievements': 'Achievements & ranking updates',
    'general': 'General notifications',
  };

  static const Map<String, String> _channelDescriptions = {
    'match_reminders': 'Reminders 24 hours and 1 hour before kick-off.',
    'stats_reminders':
        'Reminders to enter your match statistics and cast your votes.',
    'achievements': 'Achievement unlocks and ranking milestones.',
    'general': 'Match, league and season updates from your Alerts.',
  };

  bool _configured = false;
  String? _token;
  GlobalKey<NavigatorState>? _navigatorKey;

  /// Tap data waiting for a navigator (terminated-state launch) or for
  /// the user to sign in before routing.
  Map<String, dynamic>? _pendingTapData;

  final Completer<void> _ready = Completer<void>();

  /// True once Firebase initialised successfully. False until
  /// google-services.json is added; the UI shows a "not set up yet"
  /// note in that case.
  bool get isConfigured => _configured;

  /// Completes when [init] has finished (successfully or not).
  Future<void> get ready => _ready.future;

  bool get _isLoggedIn => _api.token != null && _api.token!.isNotEmpty;

  String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  /// Initialise Firebase, local notifications, channels and message
  /// listeners. Safe to call without Firebase config: failures leave
  /// push disabled instead of crashing the app.
  Future<void> init({required GlobalKey<NavigatorState> navigatorKey}) async {
    _navigatorKey = navigatorKey;
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Push notifications disabled (Firebase not configured): $e');
      if (!_ready.isCompleted) _ready.complete();
      return;
    }
    _configured = true;

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      await _localNotifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: _onLocalNotificationTap,
      );
      await _createChannels();

      FirebaseMessaging.onMessage.listen(_onForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(
        (message) => _handleTapData(message.data),
      );
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        _token = token;
        if (_isLoggedIn) unawaited(_registerToken(token));
      });

      // App was terminated and launched by tapping a push.
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _handleTapData(initial.data);

      // App was terminated and launched by tapping a foreground
      // notification we displayed via flutter_local_notifications.
      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        final payload = launchDetails?.notificationResponse?.payload;
        if (payload != null) _handleTapPayload(payload);
      }
    } catch (e) {
      debugPrint('Push notification setup incomplete: $e');
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  Future<void> _createChannels() async {
    final android = _localNotifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    for (final entry in _channelNames.entries) {
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          entry.key,
          entry.value,
          description: _channelDescriptions[entry.key],
          importance: Importance.high,
        ),
      );
    }
  }

  /// Current permission state, for the profile settings UI.
  Future<PushPermissionState> permissionState() async {
    await ready;
    if (!_configured) return PushPermissionState.notConfigured;
    try {
      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      return _mapStatus(settings.authorizationStatus);
    } catch (_) {
      return PushPermissionState.notDetermined;
    }
  }

  PushPermissionState _mapStatus(AuthorizationStatus status) {
    switch (status) {
      case AuthorizationStatus.authorized:
      case AuthorizationStatus.provisional:
        return PushPermissionState.granted;
      case AuthorizationStatus.denied:
      case AuthorizationStatus.deniedPermanently:
        return PushPermissionState.denied;
      case AuthorizationStatus.notDetermined:
        return PushPermissionState.notDetermined;
    }
  }

  /// Ask for notification permission (system dialog) and, when granted,
  /// register this device's token with the backend.
  Future<PushPermissionState> requestPermissionAndRegister() async {
    await ready;
    if (!_configured) return PushPermissionState.notConfigured;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final state = _mapStatus(settings.authorizationStatus);
      if (state == PushPermissionState.granted) {
        await _fetchAndRegisterToken();
      }
      return state;
    } catch (e) {
      debugPrint('Push permission request failed: $e');
      return PushPermissionState.notDetermined;
    }
  }

  /// Silent registration for app start / login: only registers when
  /// permission was already granted, never shows a dialog. Also flushes
  /// a notification tap that arrived before sign-in.
  Future<void> registerTokenIfPermitted() async {
    try {
      await ready;
      if (_configured && _isLoggedIn) {
        final settings =
            await FirebaseMessaging.instance.getNotificationSettings();
        if (_mapStatus(settings.authorizationStatus) ==
            PushPermissionState.granted) {
          await _fetchAndRegisterToken();
        }
      }
    } catch (e) {
      debugPrint('Push token registration skipped: $e');
    }
    _flushPendingTap();
  }

  Future<void> _fetchAndRegisterToken() async {
    if (!_isLoggedIn) return;
    try {
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      _token = token;
      await _registerToken(token);
    } catch (e) {
      debugPrint('Could not get FCM token: $e');
    }
  }

  Future<void> _registerToken(String token) async {
    if (!_isLoggedIn) return;
    try {
      await _api.post('/notifications/devices', body: {
        'token': token,
        'platform': _platform,
      });
    } catch (e) {
      debugPrint('Could not register push token with backend: $e');
    }
  }

  /// Remove this device's token from the backend. Call on logout while
  /// the auth token is still set. Best effort: never throws and never
  /// blocks logout for long.
  Future<void> removeDeviceToken() async {
    try {
      await ready;
      if (!_configured || !_isLoggedIn) return;
      var token = _token;
      if (token == null || token.isEmpty) {
        token = await FirebaseMessaging.instance
            // ignore: deprecated_member_use
            .getToken()
            .timeout(const Duration(seconds: 3), onTimeout: () => null);
      }
      if (token == null || token.isEmpty) return;
      await _api.post('/notifications/devices/remove',
          body: {'token': token}).timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('Could not remove push token from backend: $e');
    }
  }

  /// Load the signed-in user's category preferences.
  /// Returns null when the request fails.
  Future<NotificationPreferences?> fetchPreferences() async {
    try {
      final data = await _api.get('/notifications/preferences');
      if (data is Map<String, dynamic> &&
          data['preferences'] is Map<String, dynamic>) {
        return NotificationPreferences.fromJson(
            data['preferences'] as Map<String, dynamic>);
      }
      return null;
    } catch (e) {
      debugPrint('Could not load notification preferences: $e');
      return null;
    }
  }

  /// Update a subset of the preferences, e.g.
  /// `{'matchReminders': false}`. Returns true on success.
  Future<bool> updatePreferences(Map<String, bool> changes) async {
    try {
      await _api.put('/notifications/preferences', body: changes);
      return true;
    } catch (e) {
      debugPrint('Could not update notification preferences: $e');
      return false;
    }
  }

  /// Foreground messages are not shown by the system, so display them
  /// ourselves on the channel matching the payload category.
  void _onForegroundMessage(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    final category = message.data['category']?.toString();
    final channelId =
        _channelNames.containsKey(category) ? category! : 'general';
    unawaited(
      _localNotifications.show(
        id: (message.messageId ?? notification.hashCode.toString())
            .hashCode
            .abs(),
        title: notification.title,
        body: notification.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            _channelNames[channelId]!,
            channelDescription: _channelDescriptions[channelId],
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        payload: jsonEncode(message.data),
      ),
    );
  }

  void _onLocalNotificationTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null) _handleTapPayload(payload);
  }

  void _handleTapPayload(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) _handleTapData(decoded);
    } catch (_) {
      // Unknown payload; ignore.
    }
  }

  void _handleTapData(Map<String, dynamic> data) {
    _pendingTapData = data;
    _flushPendingTap();
  }

  /// Route a tapped notification to its screen. Waits (briefly) for the
  /// navigator on terminated-state launches, and holds the tap until
  /// sign-in so deep links never land on top of the login screen.
  void _flushPendingTap([int attempts = 0]) {
    final data = _pendingTapData;
    if (data == null) return;

    final screen = data['screen']?.toString();
    final matchId = data['matchId']?.toString() ?? '';
    final leagueId = data['leagueId']?.toString() ?? '';
    String route = Routes.home;
    Object? arguments;
    switch (screen) {
      case 'match':
        if (matchId.isNotEmpty) {
          route = Routes.matchDetail;
          arguments = matchId;
        }
        break;
      case 'match_stats':
        // Add stats / votes screen.
        if (matchId.isNotEmpty) {
          route = Routes.matchPlay;
          arguments = matchId;
        }
        break;
      case 'rewards':
        route = Routes.rewards;
        break;
      case 'league':
        if (leagueId.isNotEmpty) {
          route = Routes.leagueDetail;
          arguments = leagueId;
        }
        break;
      default:
        // 'home', unknown or missing screen: land on home.
        route = Routes.home;
        break;
    }
    if (!_isLoggedIn) return; // flushed again after login

    final navigator = _navigatorKey?.currentState;
    if (navigator == null) {
      if (attempts < 20) {
        Future<void>.delayed(
          const Duration(milliseconds: 300),
          () => _flushPendingTap(attempts + 1),
        );
      }
      return;
    }
    _pendingTapData = null;
    unawaited(navigator.pushNamed(route, arguments: arguments));
  }
}

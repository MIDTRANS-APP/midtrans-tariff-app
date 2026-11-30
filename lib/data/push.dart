import '../shot.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../firebase_options.dart';

/// Tariff updates and MIDTRANS offers by push notification, only for people who
/// said yes. Nothing is sent to MIDTRANS: the device joins two Firebase topics of
/// this app, `broadcast_<app>` and `broadcast_<app>_<lang>` (AppConfig.pushApp: sy or
/// gcc), and the platform's super-admin sends to them, so one app can be left
/// out. Saying no, or switching it off in About, leaves them. The old shared
/// topics (news_ar, news_en, both apps together) are left at the next start.
class Push extends ChangeNotifier {
  static const _enabledKey = 'push_enabled';
  static const _askedKey = 'push_asked';

  /// False until Firebase is set up for this build (see firebase_options.dart).
  bool available = false;
  bool enabled = false;
  bool asked = false;
  String _lang = 'ar';

  /// Message received while the app is open (Android does not show those itself).
  void Function(String title, String body)? onForeground;

  static String appTopic() => 'broadcast_${AppConfig.pushApp}';
  static String langTopic(String lang) => 'broadcast_${AppConfig.pushApp}_$lang';
  static const legacyTopics = ['news_ar', 'news_en'];

  Future<void> start(String lang) async {
    _lang = lang;
    final p = await SharedPreferences.getInstance();
    enabled = p.getBool(_enabledKey) ?? false;
    asked = (p.getBool(_askedKey) ?? false) || Shot.on;
    if (!await ensureFirebase()) return;
    available = true;
    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n != null) onForeground?.call(n.title ?? '', n.body ?? '');
    });
    notifyListeners();
    // first launch: the phone's own prompt for updates and offers (owner 2026-11-29);
    // a no there is kept, and the switch in settings can turn it on later
    if (!asked) {
      await setEnabled(true);
      return;
    }
    // keep the topics in line with the stored choice (cheap, idempotent)
    await _leaveLegacy();
    if (enabled) await _subscribe();
  }

  /// The person's answer, from the home card or the switch in About.
  Future<void> setEnabled(bool on) async {
    final p = await SharedPreferences.getInstance();
    asked = true;
    await p.setBool(_askedKey, true);
    if (on && available) {
      final settings = await FirebaseMessaging.instance.requestPermission();
      on = settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    }
    enabled = on;
    await p.setBool(_enabledKey, on);
    notifyListeners();
    if (!available) return;
    on ? await _subscribe() : await _unsubscribe();
  }

  /// The app's language changed: move to the topic in that language.
  Future<void> setLang(String lang) async {
    if (lang == _lang) return;
    final old = _lang;
    _lang = lang;
    if (!available || !enabled) return;
    await _safe(() => FirebaseMessaging.instance.unsubscribeFromTopic(langTopic(old)));
    await _subscribe();
  }

  Future<void> _subscribe() async {
    await _safe(() => FirebaseMessaging.instance.subscribeToTopic(appTopic()));
    await _safe(() => FirebaseMessaging.instance.subscribeToTopic(langTopic(_lang)));
  }

  Future<void> _unsubscribe() async {
    await _safe(() => FirebaseMessaging.instance.unsubscribeFromTopic(appTopic()));
    for (final l in const ['ar', 'en']) {
      await _safe(() => FirebaseMessaging.instance.unsubscribeFromTopic(langTopic(l)));
    }
    await _leaveLegacy();
  }

  // Before 1.0.4 (Syrian) / 1.0.3 (GCC) both apps shared news_ar / news_en.
  Future<void> _leaveLegacy() async {
    for (final t in legacyTopics) {
      await _safe(() => FirebaseMessaging.instance.unsubscribeFromTopic(t));
    }
  }

  // Topic calls need the network; a failure is retried at the next start.
  Future<void> _safe(Future<void> Function() call) async {
    try {
      await call();
    } catch (e) {
      debugPrint('push: $e');
    }
  }
}

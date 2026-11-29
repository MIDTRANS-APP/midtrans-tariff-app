import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';

import 'funnel.dart';

/// The funnel events in Firebase Analytics (spec §5). Never personal data: the events
/// carry counts, codes of countries and methods only. No advertising ID and no ad
/// personalisation (also off in AndroidManifest.xml and Info.plist).
class FirebaseFunnel extends FunnelSink {
  const FirebaseFunnel();

  static Future<void> setup() async {
    if (Firebase.apps.isEmpty) return;
    final a = FirebaseAnalytics.instance;
    await a.setAnalyticsCollectionEnabled(true);
    await a.setConsent(
      analyticsStorageConsentGranted: true,
      adStorageConsentGranted: false,
      adUserDataConsentGranted: false,
      adPersonalizationSignalsConsentGranted: false,
    );
  }

  @override
  void log(String event, Map<String, Object> params) {
    if (Firebase.apps.isEmpty) return;
    FirebaseAnalytics.instance.logEvent(name: event, parameters: params).catchError((_) {});
  }
}

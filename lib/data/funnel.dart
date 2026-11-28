import 'package:flutter/foundation.dart';

/// The few events that show whether «اشحن هذه البضاعة» works (spec §5). No personal
/// data ever: no name, phone, email or request text. One sink per build, set in main()
/// like the ad provider; the default only prints in debug builds.
abstract class FunnelSink {
  const FunnelSink();
  void log(String event, Map<String, Object> params);
}

class DebugFunnel extends FunnelSink {
  const DebugFunnel();
  @override
  void log(String event, Map<String, Object> params) {
    if (kDebugMode) debugPrint('funnel: $event $params');
  }
}

class Funnel {
  static FunnelSink sink = const DebugFunnel();

  static void _log(String e, [Map<String, Object> p = const {}]) {
    try {
      sink.log(e, p);
    } catch (_) {/* measuring never breaks the app */}
  }

  static void search(int results) => _log('tariff_search', {'results': results});
  static void itemView(String code) => _log('item_view', {'chapter': code.length >= 2 ? code.substring(0, 2) : code});
  static void shipTap(String entry) => _log('ship_tap', {'entry': entry});
  static void shipSubmit({required String mode, required String origin, required bool signedIn}) =>
      _log('ship_form_submit', {'mode': mode, 'origin_country': origin, 'signed_in': signedIn ? 1 : 0});
  static void shipOk(String mode) => _log('ship_request_ok', {'mode': mode});
  static void shipFail(String reason) => _log('ship_request_fail', {'reason': reason});
  static void whatsappTap() => _log('whatsapp_tap');
}

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'mira_client.dart';
import 'tariff_models.dart';

/// «اشحن هذه البضاعة» (phase 1 spec, docs/SPEC-phase1-ship-this-2026-11-29.md): a
/// shipping quote request filled from a code page, sent to the team through MIRA's
/// existing request door (/handoff, kind shipment_quote). MIRA's server puts it in the
/// Desk and copies it to the platform CRM; the app talks to MIRA only.
enum ShipMode {
  seaFcl('sea_fcl'),
  seaLcl('sea_lcl'),
  air('air'),
  land('land');

  const ShipMode(this.wire);
  final String wire;
}

enum ShipDestination {
  unknown('unknown'),
  latakia('latakia'),
  tartus('tartus'),
  damascus('damascus'),
  aleppo('aleppo'),
  other('other');

  const ShipDestination(this.wire);
  final String wire;
}

enum Incoterm {
  unknown('unknown'),
  exw('EXW'),
  fob('FOB'),
  cfr('CFR'),
  cif('CIF');

  const Incoterm(this.wire);
  final String wire;
}

const containerSizes = ['20', '40', '40HC'];

/// What the visitor asked for. Numbers are kept as typed (no rounding, no conversion).
class ShipQuote {
  ShipQuote({
    required this.row,
    required this.publishedFee,
    required this.originCountry,
    required this.mode,
    required this.destination,
    this.containerSize = '40HC',
    this.containerCount,
    this.weightKg,
    this.volumeCbm,
    this.goodsValueUsd,
    this.incoterm = Incoterm.unknown,
    this.clearance = true,
    this.notes = '',
  });

  final TariffRow row;

  /// The fee line exactly as the visitor saw it, for the team only.
  final String publishedFee;
  final String originCountry; // ISO code
  final ShipMode mode;
  final ShipDestination destination;
  final String containerSize;
  final int? containerCount;
  final num? weightKg;
  final num? volumeCbm;
  final num? goodsValueUsd;
  final Incoterm incoterm;
  final bool clearance;
  final String notes;

  /// The four required answers: origin, method, quantity (containers for a full
  /// container, the weight otherwise) and the arrival in Syria (unknown is an answer).
  bool get complete =>
      originCountry.isNotEmpty &&
      (mode == ShipMode.seaFcl ? (containerCount ?? 0) > 0 : (weightKg ?? 0) > 0);

  Map<String, Object?> toJson(String lang) => {
        'hs_code': row.code,
        'hs_display': row.displayCode,
        'description': row.description(lang),
        'published_fee': publishedFee,
        'tariff_reviewed': row.lastReviewed,
        'origin_country': originCountry,
        'mode': mode.wire,
        'containers': mode == ShipMode.seaFcl ? [{'size': containerSize, 'count': containerCount}] : const [],
        'weight_kg': mode == ShipMode.seaFcl ? null : weightKg,
        'volume_cbm': mode == ShipMode.seaLcl || mode == ShipMode.air ? volumeCbm : null,
        'goods_value': goodsValueUsd == null ? null : {'currency': 'USD', 'amount': goodsValueUsd},
        'incoterm': incoterm.wire,
        'destination': destination.wire,
        'clearance': clearance,
        'notes': notes.length > 500 ? notes.substring(0, 500) : notes,
      };
}

/// A number typed by the visitor: Arabic-Indic digits accepted, thousands commas
/// dropped. Null when empty or not a positive number.
num? parseAmount(String text) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  var t = text.trim();
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(ar[i], '$i').replaceAll(fa[i], '$i');
  }
  t = t.replaceAll(RegExp(r'[,،\s]'), '').replaceAll('٫', '.');
  if (t.isEmpty) return null;
  final n = num.tryParse(t);
  return (n == null || n <= 0) ? null : n;
}

/// One request the visitor sent, kept on the phone for «طلباتي».
class SentShipRequest {
  const SentShipRequest({required this.number, required this.code, required this.displayCode, required this.at});
  final String? number;
  final String code;
  final String displayCode;
  final DateTime at;

  Map<String, Object?> toJson() => {'number': number, 'code': code, 'display': displayCode, 'at': at.toUtc().toIso8601String()};

  static SentShipRequest? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at'] ?? ''}');
    if (at == null) return null;
    return SentShipRequest(number: j['number'] as String?, code: '${j['code'] ?? ''}', displayCode: '${j['display'] ?? ''}', at: at);
  }
}

class ShipHistory {
  static const _key = 'ship_requests_v1';

  static Future<List<SentShipRequest>> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final list = jsonDecode(p.getString(_key) ?? '[]') as List;
      return [for (final j in list) ?SentShipRequest.fromJson(j)];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> add(SentShipRequest r) async {
    final all = [r, ...await load()];
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final x in all.take(50)) x.toJson()]));
  }
}

/// The result of one send: the request number, or why it failed.
class ShipSendResult {
  const ShipSendResult({this.number, this.replyBy, this.anyOnline = false, this.isTest = false});
  final String? number;
  final String? replyBy;
  final bool anyOnline;
  final bool isTest;
  bool get ok => number != null;
}

class ShipRequests {
  ShipRequests({MiraClient? client}) : client = client ?? MiraClient();
  final MiraClient client;

  /// Sends [quote] for [lead]. The same [requestKey] on a retry gives the same number.
  /// [idToken] is the signed-in account's Firebase token: MIRA's server checks it, then
  /// the platform makes the account a customer and sends its welcome (owner 2026-11-29).
  Future<ShipSendResult> send(ShipQuote quote, MiraLead lead, {required String lang, required String requestKey, required String idToken}) async {
    final h = await client.handoff(lead, lang: lang, requestKey: requestKey, kind: 'shipment_quote', extra: {
      'id_token': idToken,
      'app': AppConfig.miraAppId,
      'source_page': MiraClient.sourcePage,
      'visitor_id': lead.visitorId,
      'whatsapp': lead.whatsapp,
      'quote': quote.toJson(lang),
    });
    return ShipSendResult(number: h?.number, replyBy: h?.replyBy, anyOnline: h?.anyOnline ?? false, isTest: h?.isTest ?? false);
  }
}

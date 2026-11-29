import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'countries.dart';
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

/// Import into a GCC state from anywhere, or export from a GCC state to anywhere
/// (owner 2026-11-29). Between two GCC states it is an import into the receiving one.
enum ShipDirection {
  import('import'),
  export('export');

  const ShipDirection(this.wire);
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

/// Container types for a full-container request (owner 2026-11-29: a drop-down, and more
/// than one type in a request). [rateKey] matches the public price list's container size.
class ContainerType {
  const ContainerType(this.code, this.ar, this.en, {this.rateKey});
  final String code;
  final String ar;
  final String en;
  final String? rateKey;
  String label(String lang) => lang == 'en' ? en : ar;
}

/// A form opened from the freight prices strip: route and container already chosen.
class ShipPrefill {
  const ShipPrefill({this.origin, this.destination, this.container});
  final String? origin; // ISO
  final String? destination; // ISO
  final String? container; // a containerTypes code

  /// From a public price line: country names (English) and the list's container size.
  static ShipPrefill fromRate(String originCountry, String destinationCountry, String containerSize) {
    final n = containerSize.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
    final container = switch (n) {
      '20' || '20GP' || '20DV' || '20DC' || '20ST' => '20DV',
      '40' || '40GP' || '40DV' || '40DC' || '40ST' => '40DV',
      '40HC' || '40HQ' => '40HC',
      '45HC' || '45HQ' => '45HC',
      '20RF' || '20RE' => '20RF',
      '40RH' || '40RF' || '40HR' => '40RH',
      _ => null,
    };
    return ShipPrefill(origin: countryByName(originCountry)?.code, destination: countryByName(destinationCountry)?.code, container: container);
  }
}

const containerTypes = <ContainerType>[
  ContainerType('20DV', '20 قدم عادية', '20′ Dry', rateKey: '20'),
  ContainerType('40DV', '40 قدم عادية', '40′ Dry', rateKey: '40'),
  ContainerType('40HC', '40 قدم مرتفعة \u2066HC\u2069', '40′ High Cube', rateKey: '40HC'),
  ContainerType('45HC', '45 قدم مرتفعة \u2066HC\u2069', '45′ High Cube'),
  ContainerType('20RF', '20 قدم مبرّدة', '20′ Reefer'),
  ContainerType('40RH', '40 قدم مبرّدة مرتفعة', '40′ Reefer High Cube'),
  ContainerType('20OT', '20 قدم مفتوحة السقف', '20′ Open Top'),
  ContainerType('40OT', '40 قدم مفتوحة السقف', '40′ Open Top'),
  ContainerType('OTHER', 'نوع آخر — اذكره في الملاحظات', 'Other — describe it in the notes'),
];

ContainerType? containerType(String code) => containerTypes.where((c) => c.code == code).firstOrNull;

/// One line of a full-container request: the type and how many.
class ShipContainer {
  const ShipContainer(this.type, this.count);
  final String type;
  final int? count;
  Map<String, Object?> toJson() => {'type': type, 'count': count};
}

/// What the visitor asked for. Numbers are kept as typed (no rounding, no conversion).
class ShipQuote {
  ShipQuote({
    this.row,
    required this.publishedFee,
    required this.direction,
    required this.gccCountry,
    required this.otherCountry,
    required this.mode,
    this.containers = const [],
    this.weightKg,
    this.volumeCbm,
    this.goodsValueUsd,
    this.incoterm = Incoterm.unknown,
    this.clearance = true,
    this.notes = '',
  });

  /// The tariff code the request is about; null when it starts from MIRA's chat
  /// without one (owner 2026-11-29).
  final TariffRow? row;

  /// The fee line exactly as the visitor saw it, for the team only.
  final String publishedFee;
  final ShipDirection direction;

  /// The GCC state the goods arrive in (import) or leave from (export). ISO code.
  final String gccCountry;

  /// The country at the other end, anywhere in the world. ISO code.
  final String otherCountry;
  final ShipMode mode;

  String get originCountry => direction == ShipDirection.import ? otherCountry : gccCountry;
  String get destinationCountry => direction == ShipDirection.import ? gccCountry : otherCountry;
  final List<ShipContainer> containers;
  final num? weightKg;
  final num? volumeCbm;
  final num? goodsValueUsd;
  final Incoterm incoterm;
  final bool clearance;
  final String notes;

  /// The required answers: both countries (not the same one), method and quantity
  /// (containers for a full container, the weight otherwise).
  bool get complete =>
      gccCountry.isNotEmpty &&
      otherCountry.isNotEmpty &&
      gccCountry != otherCountry &&
      (mode != ShipMode.land || landCountries.contains(otherCountry)) &&
      (mode == ShipMode.seaFcl ? containers.isNotEmpty && containers.every((c) => (c.count ?? 0) > 0) : (weightKg ?? 0) > 0);

  Map<String, Object?> toJson(String lang) => {
        'hs_code': row?.code,
        'hs_display': row?.displayCode,
        // MIRA takes up to 600 characters (a few tariff lines are longer)
        'description': switch (row?.description(lang)) { final d? when d.length > 600 => d.substring(0, 600), final d => d },
        'published_fee': publishedFee,
        'tariff_reviewed': row?.lastReviewed,
        'direction': direction.wire,
        'origin_country': originCountry,
        'destination_country': destinationCountry,
        'mode': mode.wire,
        'containers': mode == ShipMode.seaFcl ? [for (final c in containers) c.toJson()] : const [],
        'weight_kg': mode == ShipMode.seaFcl ? null : weightKg,
        'volume_cbm': mode == ShipMode.seaLcl || mode == ShipMode.air ? volumeCbm : null,
        'goods_value': goodsValueUsd == null ? null : {'currency': 'USD', 'amount': goodsValueUsd},
        'incoterm': incoterm.wire,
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

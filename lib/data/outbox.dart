import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mira_client.dart';
import 'ship_request.dart';

/// Something the person sent without a connection (owner 2026-11-30: «يرسل لنا مسج
/// اوفلاين تصلنا عند اتصاله»): a shipping quote request, or a question to MIRA that
/// goes to the team. Kept on the phone and sent once the phone is online, while the
/// app is open or the next time it opens. Each item keeps its request key, so a
/// send that is retried never makes a second request.
class OutboxItem {
  OutboxItem({
    required this.kind,
    required this.key,
    required this.lang,
    required this.lead,
    required this.created,
    this.quote,
    this.text,
    this.code = '',
    this.displayCode = '',
    this.sessionId,
    this.tries = 0,
  });

  /// 'ship' (a quote request) or 'message' (a question for the team).
  final String kind;
  final String key;
  final String lang;
  final MiraLead lead;
  final DateTime created;
  final Map<String, Object?>? quote;
  final String? text;
  final String code;
  final String displayCode;
  final String? sessionId;
  int tries;

  Map<String, Object?> toJson() => {
        'kind': kind,
        'key': key,
        'lang': lang,
        'lead': lead.toJson(),
        'created': created.toUtc().toIso8601String(),
        'quote': quote,
        'text': text,
        'code': code,
        'display': displayCode,
        'session': sessionId,
        'tries': tries,
      };

  static OutboxItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final created = DateTime.tryParse('${j['created'] ?? ''}');
    final lead = j['lead'];
    if (created == null || lead is! Map) return null;
    return OutboxItem(
      kind: '${j['kind'] ?? ''}',
      key: '${j['key'] ?? ''}',
      lang: '${j['lang'] ?? 'ar'}',
      lead: MiraLead.fromJson(Map<String, dynamic>.from(lead)),
      created: created,
      quote: j['quote'] is Map ? Map<String, Object?>.from(j['quote'] as Map) : null,
      text: j['text'] as String?,
      code: '${j['code'] ?? ''}',
      displayCode: '${j['display'] ?? ''}',
      sessionId: j['session'] as String?,
      tries: (j['tries'] as num?)?.toInt() ?? 0,
    );
  }
}

class Outbox extends ChangeNotifier {
  Outbox({MiraClient? client, this.idToken}) : client = client ?? MiraClient();

  static const _key = 'outbox_v1';

  /// A server that keeps refusing an item: it is dropped after this many answers.
  static const maxTries = 8;

  final MiraClient client;

  /// The signed-in account's token, asked fresh at each send (it expires in an hour).
  Future<String?> Function()? idToken;

  /// Told when a kept request has gone, with its number (MIR-…) or null.
  void Function(OutboxItem item, String? number)? onSent;

  List<OutboxItem> items = [];
  bool _sending = false;
  Timer? _timer;

  bool get isEmpty => items.isEmpty;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final list = jsonDecode(p.getString(_key) ?? '[]') as List;
      items = [for (final j in list) ?OutboxItem.fromJson(j)];
    } catch (_) {
      items = [];
    }
    notifyListeners();
  }

  Future<void> _store() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final i in items) i.toJson()]));
  }

  Future<void> add(OutboxItem item) async {
    items = [...items.where((i) => i.key != item.key), item];
    await _store();
    notifyListeners();
    _schedule();
  }

  static String newSessionId() {
    final r = Random.secure();
    return 'tariff-app-${List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join()}';
  }

  /// While something waits: try again every two minutes (and at start and resume).
  void _schedule() {
    _timer?.cancel();
    if (items.isEmpty) return;
    _timer = Timer(const Duration(minutes: 2), flush);
  }

  /// Sends what waits, oldest first; stops at the first sign of no connection.
  Future<void> flush() async {
    _timer?.cancel();
    if (_sending || items.isEmpty) return;
    _sending = true;
    try {
      for (final item in List.of(items)) {
        final String? number;
        try {
          number = await _send(item);
        } on MiraOffline {
          break;
        } catch (e) {
          if (MiraClient.isOffline(e)) break;
          debugPrint('outbox: ${e.runtimeType}');
          continue;
        }
        items.remove(item);
        await _store();
        notifyListeners();
        onSent?.call(item, number);
      }
    } finally {
      _sending = false;
      _schedule();
    }
  }

  /// The number when it went; throws [MiraOffline] when offline. A refused item is
  /// kept for [maxTries] answers, then dropped (it would never go).
  Future<String?> _send(OutboxItem item) async {
    if (item.kind == 'ship') {
      final token = await idToken?.call();
      if (token == null) throw const MiraOffline(); // the token needs the network too
      final r = await ShipRequests(client: client).sendJson(item.quote ?? const {}, item.lead,
          lang: item.lang, requestKey: item.key, idToken: token);
      if (r.ok) {
        await ShipHistory.add(SentShipRequest(number: r.number, code: item.code, displayCode: item.displayCode, at: item.created));
        return r.isTest ? null : r.number;
      }
      return _refused(item);
    }
    // a question to the team: the conversation first, then the request
    final session = item.sessionId ?? newSessionId();
    final took = await client.mirrorTurns(session, item.lead, lang: item.lang, turns: [
      {
        'turn_id': 't-${item.key}',
        'role': 'visitor',
        'text': item.text ?? '',
        'at': item.created.toUtc().toIso8601String(),
        'meta': const <String, Object?>{},
      },
    ]);
    if (!took) return _refused(item);
    final h = await client.handoff(item.lead, lang: item.lang, requestKey: item.key, offlineThrows: true, sessionId: session);
    if (h?.number == null) return _refused(item);
    return h!.isTest ? null : h.number;
  }

  Future<String?> _refused(OutboxItem item) async {
    item.tries++;
    if (item.tries >= maxTries) return null; // dropped by the caller (removed as sent)
    await _store();
    throw StateError('refused');
  }
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:midtrans_tariff/data/mira_client.dart';
import 'package:midtrans_tariff/data/outbox.dart';
import 'package:midtrans_tariff/data/ship_request.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _lead = MiraLead(name: 'Test', phone: '+971500000000', whatsapp: '+971500000000', email: 't@example.com', visitorId: 'acct-x');

OutboxItem _ship(String key) => OutboxItem(
      kind: 'ship',
      key: key,
      lang: 'ar',
      lead: _lead,
      created: DateTime.utc(2026, 11, 30),
      quote: const {'hs_code': '01012100', 'mode': 'sea_fcl'},
      code: '01012100',
      displayCode: '0101.21.00',
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('offline: the request stays on the phone, also after a restart', () async {
    var calls = 0;
    final offline = MockClient((_) async {
      calls++;
      throw http.ClientException('no network');
    });
    final box = Outbox(client: MiraClient(client: offline), idToken: () async => 'token');
    await box.add(_ship('r-1'));
    await box.flush();
    expect(calls, 1);
    expect(box.items, hasLength(1));

    final again = Outbox(client: MiraClient(client: offline));
    await again.load();
    expect(again.items.single.key, 'r-1');
    expect(again.items.single.quote?['hs_code'], '01012100');
  });

  test('online: sent once with its own key, kept in «طلباتي», removed from the queue', () async {
    final bodies = <Map<String, dynamic>>[];
    final online = MockClient((req) async {
      bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response(jsonEncode({'data': {'request_number': 'MIR-1'}}), 200);
    });
    final box = Outbox(client: MiraClient(client: online), idToken: () async => 'token');
    final sent = <String?>[];
    box.onSent = (_, n) => sent.add(n);
    await box.add(_ship('r-2'));
    await box.flush();
    expect(box.items, isEmpty);
    expect(sent, ['MIR-1']);
    expect(bodies.single['request_key'], 'r-2');
    expect(bodies.single['kind'], 'shipment_quote');
    expect(bodies.single['id_token'], 'token');
    expect((await ShipHistory.load()).single.number, 'MIR-1');
  });

  test('a message written offline goes to the conversation, then as a request to the team', () async {
    final paths = <String>[];
    final online = MockClient((req) async {
      paths.add(req.url.path);
      return http.Response(jsonEncode({'data': {'request_number': 'MIR-2'}}), 200);
    });
    final box = Outbox(client: MiraClient(client: online));
    await box.add(OutboxItem(kind: 'message', key: 'r-3', lang: 'ar', lead: _lead, created: DateTime.now(), text: 'سؤال', sessionId: 'tariff-app-1'));
    await box.flush();
    expect(box.items, isEmpty);
    expect(paths.map((p) => p.split('/').last), ['mirror', 'handoff']);
  });

  test('a request the server keeps refusing is dropped after a few answers', () async {
    final refuse = MockClient((_) async => http.Response('{}', 422));
    final box = Outbox(client: MiraClient(client: refuse), idToken: () async => 'token');
    await box.add(_ship('r-4'));
    for (var i = 0; i < Outbox.maxTries - 1; i++) {
      await box.flush();
      expect(box.items, hasLength(1));
    }
    await box.flush();
    expect(box.items, isEmpty);
  });
}

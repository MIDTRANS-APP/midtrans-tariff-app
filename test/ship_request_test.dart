import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:midtrans_gcc_tariff/ads/ad_slot.dart';
import 'package:midtrans_gcc_tariff/app_state.dart';
import 'package:midtrans_gcc_tariff/config.dart';
import 'package:midtrans_gcc_tariff/data/countries.dart';
import 'package:midtrans_gcc_tariff/data/mira_client.dart';
import 'package:midtrans_gcc_tariff/data/money.dart';
import 'package:midtrans_gcc_tariff/data/ship_request.dart';
import 'package:midtrans_gcc_tariff/data/tariff_models.dart';
import 'package:midtrans_gcc_tariff/l10n.dart';
import 'package:midtrans_gcc_tariff/data/push.dart';
import 'package:midtrans_gcc_tariff/ui/item_screen.dart';
import 'package:midtrans_gcc_tariff/ui/about_screen.dart';
import 'package:midtrans_gcc_tariff/ui/contact_us.dart';
import 'package:midtrans_gcc_tariff/ui/search_screen.dart';
import 'package:midtrans_gcc_tariff/ui/mira_screen.dart';
import 'package:midtrans_gcc_tariff/ui/ship_request_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «اشحن هذه البضاعة» in the GCC app (Syrian spec §8, plus owner 2026-11-29: import
/// into the Gulf from anywhere, export from the Gulf to anywhere, countries A→Z).
void main() {
  final row = TariffRow({
    'hs_code': '0901.11.00.0000',
    'description_ar': 'بن غير محمص',
    'description_en': 'Coffee, not roasted',
    'last_reviewed': '2026-10-20',
  });
  final data = TariffData(source: TariffSource(const {}), rows: [row], origin: 'bundle');
  const account = MiraLead(name: 'A', phone: '+971500000000', whatsapp: '+971500000000', email: 'a@b.co', visitorId: 'acct-u1');

  tearDown(() {
    AppConfig.shipRequests = false;
    Ads.quietUntil = null;
  });

  Future<AppState> open(WidgetTester t, Widget home, {double width = 1206}) async {
    final state = AppState()..useForTest(data);
    // tall enough for the whole form to be built (the list builds lazily)
    t.view.physicalSize = Size(width, 7000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: home)),
    ));
    await t.pump();
    await t.pump();
    return state;
  }

  group('data', () {
    test('money is «USD 7,884», decimals as given', () {
      expect(usd(7884), 'USD 7,884');
      expect(usd(100253.33), 'USD 100,253.33');
      expect(usd(500), 'USD 500');
      expect(usd(1850.5), 'USD 1,850.5');
    });

    test('typed numbers: Arabic digits and commas, nothing rounded', () {
      expect(parseAmount('٧,٨٨٤'), 7884);
      expect(parseAmount('12.75'), 12.75);
      expect(parseAmount(''), isNull);
      expect(parseAmount('0'), isNull);
    });

    test('the quote body matches the spec', () {
      final q = ShipQuote(
        row: row,
        publishedFee: 'الإجمالي 53.33 دولار حسب الوزن',
        direction: ShipDirection.import,
        gccCountry: 'SA',
        otherCountry: 'CN',
        mode: ShipMode.seaFcl,
        containers: const [ShipContainer('40HC', 2), ShipContainer('20RF', 1)],
        goodsValueUsd: 7884.5,
      );
      expect(q.complete, isTrue);
      final j = q.toJson('ar');
      expect(j['hs_code'], '090111000000');
      expect(j['hs_display'], row.displayCode);
      expect(j['mode'], 'sea_fcl');
      expect(j['containers'], [{'type': '40HC', 'count': 2}, {'type': '20RF', 'count': 1}]);
      expect(j['weight_kg'], isNull);
      expect(j['goods_value'], {'currency': 'USD', 'amount': 7884.5});
      expect(j['direction'], 'import');
      expect(j['origin_country'], 'CN');
      expect(j['destination_country'], 'SA');
      expect(j['incoterm'], 'unknown');
      expect(j['clearance'], isTrue);
      expect(j['published_fee'], 'الإجمالي 53.33 دولار حسب الوزن');
    });

    test('part loads need a weight', () {
      ShipQuote q(num? w) => ShipQuote(row: row, publishedFee: '', direction: ShipDirection.import, gccCountry: 'AE', otherCountry: 'TR', mode: ShipMode.seaLcl, weightKg: w);
      expect(q(null).complete, isFalse);
      expect(q(1200).complete, isTrue);
    });

    test('the texts name the company exactly and never as «&»', () {
      for (final lang in ['ar', 'en']) {
        final s = S(lang);
        expect(s.shipByLine, contains('MIDTRANS SHIPPING AND SERVICES'));
        expect(s.shipByLine, isNot(contains('&')));
        expect(s.signature, 'MIDTRANS Operations Team');
        for (final t in [s.shipThis, s.shipFormTitle, s.sendRequest, s.requestReceived]) {
          expect(t.toLowerCase(), isNot(contains('ai')), reason: t);
          expect(t, isNot(contains('ذكاء')));
          expect(t, isNot(contains('ميرا')));
        }
      }
    });
  });

  test('container types: a full container needs every line counted', () {
    ShipQuote q(List<ShipContainer> c) => ShipQuote(row: row, publishedFee: '', direction: ShipDirection.import, gccCountry: 'AE', otherCountry: 'CN', mode: ShipMode.seaFcl, containers: c);
    expect(q(const []).complete, isFalse);
    expect(q(const [ShipContainer('40HC', 1), ShipContainer('20DV', null)]).complete, isFalse);
    expect(q(const [ShipContainer('40HC', 1), ShipContainer('20DV', 3)]).complete, isTrue);
    expect(containerTypes.map((c) => c.code).toSet().length, containerTypes.length, reason: 'codes are unique');
    expect(containerTypes.last.code, 'OTHER');
  });

  test('export: from a GCC state to anywhere; never the same country at both ends', () {
    ShipQuote q(ShipDirection d, String gcc, String other) =>
        ShipQuote(row: row, publishedFee: '', direction: d, gccCountry: gcc, otherCountry: other, mode: ShipMode.air, weightKg: 300);
    final e = q(ShipDirection.export, 'SA', 'SY').toJson('en');
    expect(e['direction'], 'export');
    expect(e['origin_country'], 'SA');
    expect(e['destination_country'], 'SY');
    expect(q(ShipDirection.import, 'SA', 'AE').complete, isTrue, reason: 'UAE → Saudi Arabia is an import into Saudi Arabia');
    expect(q(ShipDirection.import, 'AE', 'AE').complete, isFalse);
    expect(q(ShipDirection.export, 'AE', '').complete, isFalse);
  });

  test('land freight: only Europe, Türkiye, Egypt, Syria, Jordan, Lebanon, Iraq and the GCC', () {
    ShipQuote q(String other, {String gcc = 'AE'}) =>
        ShipQuote(row: row, publishedFee: '', direction: ShipDirection.import, gccCountry: gcc, otherCountry: other, mode: ShipMode.land, weightKg: 5000);
    for (final ok in ['DE', 'TR', 'EG', 'SY', 'JO', 'LB', 'IQ', 'SA']) {
      expect(q(ok).complete, isTrue, reason: ok);
    }
    for (final no in ['CN', 'IN', 'US', 'IR']) {
      expect(q(no).complete, isFalse, reason: no);
    }
    expect(landCountries.every((c) => countryByCode(c) != null), isTrue, reason: 'every land code is a known country');
  });

  testWidgets('the method comes first; land narrows the country list', (t) async {
    SharedPreferences.setMockInitialValues({'ship_last_route': 'import|AE|CN'});
    await open(t, ShipRequestScreen(code: '090111000000', signedInAs: (_) => account, idToken: () async => 'tok'));
    await t.pumpAndSettle();
    final method = t.getTopLeft(find.text('طريقة الشحن')).dy;
    expect(method, lessThan(t.getTopLeft(find.text('نوع الشحنة')).dy), reason: 'method above the route');
    expect(find.text('الصين'), findsOneWidget);
    await t.tap(find.text('بري'));
    await t.pumpAndSettle();
    expect(find.text('الصين'), findsNothing, reason: 'China is not served by land: cleared');
    expect(find.textContaining('الشحن البري: أوروبا وتركيا ومصر'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('ship-other')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'الصين');
    await t.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'الصين'), findsNothing);
    await t.enterText(find.byType(TextField).last, 'تركيا');
    await t.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'تركيا'), findsOneWidget);
  });

  test('countries: the six GCC states, the world in alphabetical order', () {
    expect(gccCountries.map((c) => c.code), ['AE', 'SA', 'QA', 'KW', 'BH', 'OM']);
    expect(worldCountries.map((c) => c.code).toSet().length, worldCountries.length, reason: 'no duplicates');
    expect(worldCountries.length, greaterThan(190));
    final en = countriesSorted('en').map((c) => c.en).toList();
    expect(en.first, 'Afghanistan');
    expect(en.last, 'Zimbabwe');
    expect([...en]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())), en);
    final ar = countriesSorted('ar').map((c) => c.ar).toList();
    // «ال» and the hamza forms of alif are ignored when sorting
    expect(ar.indexOf('أذربيجان'), lessThan(ar.indexOf('الأرجنتين')));
    expect(ar.indexOf('الأرجنتين'), lessThan(ar.indexOf('إسبانيا')));
    expect(ar.indexOf('الصين'), greaterThan(ar.indexOf('سوريا')));
    expect(ar.last, 'اليونان');
  });

  testWidgets('item page: the ship button only with the switch on', (t) async {
    SharedPreferences.setMockInitialValues({});
    await open(t, const ItemScreen(code: '090111000000'));
    expect(find.byKey(const ValueKey('ship-this')), findsNothing);

    AppConfig.shipRequests = true;
    await open(t, const ItemScreen(code: '090111000000'));
    expect(find.byKey(const ValueKey('ship-this')), findsOneWidget);
    expect(find.text('اشحن هذه البضاعة'), findsOneWidget);
    expect(find.text('اسأل ميرا عن هذا البند'), findsOneWidget);
  });

  testWidgets('form: send waits for the origin; a failed send keeps the form, the retry reuses the key', (t) async {
    SharedPreferences.setMockInitialValues({});
    final bodies = <Map<String, dynamic>>[];
    var calls = 0;
    final mock = MockClient((req) async {
      if (!req.url.path.endsWith('/handoff')) return http.Response('{}', 200);
      bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      calls++;
      if (calls == 1) return http.Response('{"error":"busy"}', 503);
      return http.Response(jsonEncode({'data': {'request_number': 'MIR-77', 'any_online': true}}), 200);
    });
    await open(
        t,
        ShipRequestScreen(
          code: '090111000000',
          requests: ShipRequests(client: MiraClient(client: mock)),
          signedInAs: (_) => account,
          idToken: () async => 'tok-1',
        ));
    await t.pump();

    expect(find.byType(AdSlot), findsNothing, reason: 'no ads on the request form');
    FilledButton send() => t.widget<FilledButton>(find.byKey(const ValueKey('ship-send')));
    expect(send().onPressed, isNull, reason: 'no country yet');
    expect(find.text('الإمارات العربية المتحدة'), findsOneWidget, reason: 'the UAE is the default GCC state');
    expect(find.textContaining('سنتواصل معك على'), findsOneWidget, reason: 'the account is not asked anything');
    expect(find.byKey(const ValueKey('ship-sign-in')), findsNothing);

    // import (the default): from anywhere → a GCC state
    await t.tap(find.byKey(const ValueKey('ship-other')));
    await t.pumpAndSettle();
    expect(find.text('أذربيجان'), findsOneWidget, reason: 'the world list, A→Z');
    expect(find.text('الإمارات العربية المتحدة'), findsOneWidget, reason: 'the chosen GCC state is not offered again');
    await t.enterText(find.byType(TextField).last, 'الصين');
    await t.pumpAndSettle();
    await t.tap(find.text('الصين').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ship-gcc')));
    await t.pumpAndSettle();
    await t.tap(find.text('السعودية').last);
    await t.pumpAndSettle();
    expect(send().onPressed, isNotNull);

    // a second container type: a drop-down line, removable
    expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(2), reason: 'the GCC state + one container line');
    await t.tap(find.byKey(const ValueKey('ship-type-add')));
    await t.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(3));
    await t.tap(find.byType(DropdownButtonFormField<String>).last);
    await t.pumpAndSettle();
    await t.tap(find.text('20 قدم مبرّدة').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ship-type-add')));
    await t.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(4));
    await t.tap(find.byKey(const ValueKey('ship-type-remove-2')));
    await t.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(3));

    send().onPressed!();
    await t.pumpAndSettle();
    expect(find.text('تعذّر الإرسال، حاول مرة أخرى.'), findsOneWidget);
    expect(send().onPressed, isNotNull, reason: 'the button is free again');
    expect(find.text('الصين'), findsOneWidget, reason: 'the answers stay');

    send().onPressed!();
    await t.pumpAndSettle();
    expect(bodies, hasLength(2));
    expect(bodies[1]['request_key'], bodies[0]['request_key']);
    expect(bodies[1]['kind'], 'shipment_quote');
    expect(bodies[1]['app'], 'tariff_gcc');
    expect(bodies[1]['id_token'], 'tok-1', reason: 'the server checks who asks');
    expect(bodies[1]['visitor_id'], 'acct-u1');
    expect((bodies[1]['quote'] as Map)['hs_code'], '090111000000');
    expect((bodies[1]['quote'] as Map)['direction'], 'import');
    expect((bodies[1]['quote'] as Map)['origin_country'], 'CN');
    expect((bodies[1]['quote'] as Map)['destination_country'], 'SA');
    expect((bodies[1]['quote'] as Map)['containers'], [{'type': '40HC', 'count': 1}, {'type': '20RF', 'count': 1}]);
    expect(bodies[1]['visitor'], {'name': 'A', 'email': 'a@b.co', 'phone': '+971500000000'});

    expect(find.text('MIR-77'), findsOneWidget);
    expect(find.text('وصل طلبك'), findsWidgets);
    expect(find.text('MIDTRANS Operations Team'), findsOneWidget);
    expect(find.byType(AdSlot), findsNothing, reason: 'no ads on the confirmation');
    expect(Ads.quiet, isTrue, reason: 'no ads for 30 days after a request');
    final sent = await ShipHistory.load();
    expect(sent.single.number, 'MIR-77');
    expect(sent.single.code, '090111000000');
    expect((await SharedPreferences.getInstance()).getString('ship_last_route'), 'import|SA|CN');
  });

  testWidgets('only a signed-in account sends: a guest is asked to sign in, nothing is sent', (t) async {
    SharedPreferences.setMockInitialValues({'ship_last_route': 'export|QA|TR'});
    var calls = 0;
    final mock = MockClient((req) async {
      if (req.url.path.endsWith('/handoff')) calls++;
      return http.Response('{}', 200);
    });
    await open(t, ShipRequestScreen(code: '090111000000', requests: ShipRequests(client: MiraClient(client: mock))));
    await t.pumpAndSettle();
    expect(find.text('تركيا'), findsOneWidget, reason: 'the last route is remembered');
    expect(find.text('قطر'), findsOneWidget);
    final export = t.widget<ChoiceChip>(find.ancestor(of: find.text('تصدير من الخليج'), matching: find.byType(ChoiceChip)));
    expect(export.selected, isTrue);
    expect(find.byKey(const ValueKey('ship-send')), findsNothing);
    expect(find.byKey(const ValueKey('ship-sign-in')), findsOneWidget);
    expect(find.textContaining('سجّل الدخول بحسابك في Google أو Apple أو Facebook'), findsOneWidget);
    expect(find.text('الاسم'), findsNothing, reason: 'no guest contact form any more');
    expect(calls, 0);
  });

  testWidgets('an account without a phone completes its profile first', (t) async {
    SharedPreferences.setMockInitialValues({});
    await open(
        t,
        ShipRequestScreen(
          code: '090111000000',
          signedInAs: (_) => const MiraLead(name: 'A', email: 'a@b.co', visitorId: 'acct-u2'),
          idToken: () async => 'tok',
        ));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('ship-send')), findsNothing);
    expect(find.text(S('ar').completeProfile), findsOneWidget);
  });

  test('a request from the chat may have no tariff code', () {
    final q = ShipQuote(publishedFee: '', direction: ShipDirection.import, gccCountry: 'AE', otherCountry: 'CN', mode: ShipMode.air, weightKg: 200);
    expect(q.complete, isTrue);
    expect(q.toJson('ar')['hs_code'], isNull);
  });

  testWidgets('MIRA: «أريد عرض سعر لشحن بضاعتي من أو إلى الخليج» opens the request form, the code optional', (t) async {
    SharedPreferences.setMockInitialValues({});
    AppConfig.shipRequests = true;
    await open(t, const MiraScreen(standalone: true));
    expect(find.text('أريد عرض سعر لشحن بضاعتي من أو إلى الخليج'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('mira-ship-quote')));
    await t.pumpAndSettle();
    expect(find.byType(ShipRequestScreen), findsOneWidget);
    expect(find.text('البند الجمركي (اختياري)'), findsOneWidget);
    expect(find.byKey(const ValueKey('ship-pick-code')), findsOneWidget);
  });

  testWidgets('home button: from a code page back to the first page', (t) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState()..useForTest(data);
    var homes = 0;
    state.homeSignal.addListener(() => homes++);
    await t.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => const ItemScreen(code: '090111000000'))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ItemScreen), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('home-button')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ItemScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(homes, 1, reason: 'the shell is told to show the search tab');
  });

  test('a price line becomes a prefilled route', () {
    final pre = ShipPrefill.fromRate('China', 'Saudi Arabia', '20RF');
    expect(pre.origin, 'CN');
    expect(pre.destination, 'SA');
    expect(pre.container, '20RF');
    expect(ShipPrefill.fromRate('UAE', 'Turkey', '40HQ').origin, 'AE');
    expect(ShipPrefill.fromRate('UAE', 'Turkey', '40HQ').container, '40HC');
    expect(ShipPrefill.fromRate('Atlantis', 'Turkey', 'odd').origin, isNull);
    expect(ShipPrefill.fromRate('Atlantis', 'Turkey', 'odd').container, isNull);
  });

  testWidgets('the form opens with the price line\'s route and container', (t) async {
    SharedPreferences.setMockInitialValues({});
    await open(t, ShipRequestScreen(prefill: ShipPrefill.fromRate('China', 'Saudi Arabia', '20RF'), signedInAs: (_) => account, idToken: () async => 'tok'));
    await t.pumpAndSettle();
    expect(find.text('الصين'), findsOneWidget);
    expect(find.text('السعودية'), findsOneWidget);
    expect(find.text('20 قدم مبرّدة'), findsOneWidget);
  });

  testWidgets('About: «تواصل معنا» with a quote, an expert, WhatsApp and email', (t) async {
    SharedPreferences.setMockInitialValues({});
    AppConfig.shipRequests = true;
    await open(t, const AboutScreen());
    expect(find.byType(ContactUsCard), findsOneWidget);
    expect(find.text('تواصل معنا'), findsOneWidget);
    expect(find.textContaining('MIDTRANS SHIPPING AND SERVICES'), findsWidgets);
    expect(find.text(S('ar').requestQuote), findsOneWidget);
    expect(find.text('التحدث مع خبير جمركي'), findsOneWidget);
    expect(find.text('info@mid-trans.com'), findsOneWidget);
    expect(find.text('واتساب'), findsOneWidget);
  });

  testWidgets('a code that is not in the tariff offers a customs expert', (t) async {
    SharedPreferences.setMockInitialValues({});
    // the test font is far wider than the app's: room for the GCC title
    await open(t, const SearchScreen(), width: 2400);
    await t.enterText(find.byType(TextField).first, '9999999999');
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(find.byType(ExpertHelp), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'zzqqxx');
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(find.byType(ExpertHelp), findsOneWidget, reason: 'no results by word too');
  });

  test('a description longer than MIRA takes is cut at 600 characters', () {
    final long = TariffRow({'hs_code': '090111000000', 'description_ar': 'ب' * 700});
    final q = ShipQuote(row: long, publishedFee: '', direction: ShipDirection.import, gccCountry: 'AE', otherCountry: 'CN', mode: ShipMode.air, weightKg: 10);
    expect((q.toJson('ar')['description'] as String).length, 600);
  });

  testWidgets('after a failure: the same form keeps its key, a changed one gets a new key', (t) async {
    SharedPreferences.setMockInitialValues({});
    final keys = <String>[];
    final mock = MockClient((req) async {
      if (!req.url.path.endsWith('/handoff')) return http.Response('{}', 200);
      keys.add((jsonDecode(req.body) as Map)['request_key'] as String);
      return http.Response('{"ok":false,"error":"ship_quote_upstream"}', 502);
    });
    await open(
        t,
        ShipRequestScreen(
          code: '090111000000',
          prefill: const ShipPrefill(origin: 'CN', destination: 'AE', container: '40HC'),
          requests: ShipRequests(client: MiraClient(client: mock)),
          signedInAs: (_) => account,
          idToken: () async => 'tok-1',
        ));
    await t.pumpAndSettle();
    FilledButton send() => t.widget<FilledButton>(find.byKey(const ValueKey('ship-send')));
    send().onPressed!();
    await t.pumpAndSettle();
    send().onPressed!();
    await t.pumpAndSettle();
    expect(keys, hasLength(2));
    expect(keys[1], keys[0], reason: 'unchanged: the same request');
    await t.enterText(find.byType(TextField).first, '3');
    await t.pumpAndSettle();
    send().onPressed!();
    await t.pumpAndSettle();
    expect(keys, hasLength(3));
    expect(keys[2], isNot(keys[1]), reason: 'changed: a new request, not a clash on the platform');
  });

  test('reply time: MIRA''s code is never shown as is', () {
    for (final lang in ['ar', 'en']) {
      final s = S(lang);
      for (final by in ['hour', 'this_morning', 'tomorrow', 'saturday', null]) {
        final line = s.replyLine(by);
        expect(line, s.replySoon);
        if (by != null) expect(line.contains(by), isFalse);
      }
      expect(s.replyLine('online'), isNot(s.replySoon));
    }
  });

  test('push topics belong to this app only (one app can be left out of a broadcast)', () {
    expect(Push.appTopic(), 'broadcast_gcc');
    expect(Push.langTopic('ar'), 'broadcast_gcc_ar');
    expect(Push.langTopic('en'), 'broadcast_gcc_en');
    expect(Push.legacyTopics, ['news_ar', 'news_en']);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:midtrans_tariff/app_state.dart';
import 'package:midtrans_tariff/ui/contact_card.dart';
import 'package:midtrans_tariff/ui/mira_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «التحدث مع فريق ميدترانس»: MIRA asks for the details (name, phone, optional email)
/// in the app's design, then files the request and says the one closing message.
/// The test has no network, so the server's number is absent: the message says so honestly.
void main() {
  testWidgets('team button asks the contact details, then files the request', (t) async {
    SharedPreferences.setMockInitialValues({});
    deviceCountryForTest = 'SY';
    final state = AppState();
    t.view.physicalSize = const Size(1206, 2622);
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(AppScope(
      state: state,
      child: const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: MiraScreen(standalone: true))),
    ));
    await t.pump();
    await t.tap(find.text('التحدث مع فريق ميدترانس'));
    await t.pump();
    expect(find.text('قبل أن أرسل طلبك إلى فريق ميدترانس، أحتاج بعض بياناتك بسرعة:'), findsOneWidget);
    expect(find.text('إرسال الطلب'), findsOneWidget);
    void send() => t.widget<FilledButton>(find.ancestor(of: find.text('إرسال الطلب'), matching: find.byType(FilledButton))).onPressed!();

    // a missing name is refused
    send();
    await t.pump();
    expect(find.text('اكتب اسمك لو سمحت.'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'الاسم'), 'خالد');
    await t.enterText(find.widgetWithText(TextField, 'رقم واتساب (مستحسن) أو موبايل'), '0930 123 456');
    send();
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    expect(find.text('خالد\n+963930123456'), findsOneWidget);
    expect(find.textContaining('سيرد عليك أحد زملائنا بأقرب وقت.'), findsOneWidget);
    expect(find.text('مراسلتنا على واتساب'), findsOneWidget);
    final saved = (await SharedPreferences.getInstance()).getString('mira_lead');
    expect(saved, contains('+963930123456'));
    await t.pump(const Duration(seconds: 5));
  });
}

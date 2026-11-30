import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:midtrans_tariff/app_state.dart';
import 'package:midtrans_tariff/data/account.dart';
import 'package:midtrans_tariff/ui/sign_in_gate.dart';

Widget _app(AppState state) => AppScope(
      state: state,
      child: const MaterialApp(home: SignInGate(child: Text('TARIFF'))),
    );

void main() {
  test('who gets in: nobody is locked out when Firebase is down; Android needs an account', () {
    final a = Account();
    expect(a.letIn, isTrue, reason: 'Firebase not started');
    a.available = true;
    expect(a.letIn, isFalse);
    expect(a.needsAccount, isTrue);
    // the test host is not an iPhone: no guest way in
    expect(Account.mustSignIn, isTrue);
    a.browseAsGuest();
    expect(a.guest, isFalse);
    expect(a.letIn, isFalse);
  });

  testWidgets('the gate waits for the stored sign-in, then shows sign-in before the tariff', (t) async {
    final state = AppState();
    await t.pumpWidget(_app(state));
    expect(find.text('TARIFF'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    state.account
      ..available = true
      ..ready = true
      ..notifyListeners();
    await t.pump();
    expect(find.text('TARIFF'), findsNothing);
    expect(find.text(state.s.gateTitle), findsOneWidget);
    expect(find.text(state.s.browseAsGuest), findsNothing, reason: 'Android and Huawei: required');
  });

  testWidgets('without Firebase the tariff opens', (t) async {
    final state = AppState();
    state.account.ready = true;
    await t.pumpWidget(_app(state));
    expect(find.text('TARIFF'), findsOneWidget);
  });
}

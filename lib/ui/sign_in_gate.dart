import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/account.dart';
import 'account_screen.dart';
import 'theme.dart';

/// The way into the app (owner 2026-11-30): sign in with Google, Apple, Facebook or
/// email before the tariff opens, then complete name, email and phone. Android and
/// Huawei require it; iPhone also offers «browse without an account» (App Store rule
/// 5.1.1(v)), and asks again for saving, MIRA and quotes ([AccountRequired]).
class SignInGate extends StatelessWidget {
  const SignInGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final acc = app.account;
    return ListenableBuilder(
      listenable: acc,
      builder: (context, _) {
        if (!acc.ready) {
          return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppColors.gold)));
        }
        if (acc.letIn) return child;
        final s = app.s;
        final guest = Account.mustSignIn
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 14),
                child: TextButton(
                  onPressed: acc.browseAsGuest,
                  child: Text(s.browseAsGuest, style: const TextStyle(color: AppColors.muted, decoration: TextDecoration.underline)),
                ),
              );
        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text(acc.signedIn ? s.gateComplete : s.appName),
            actions: [IconButton(tooltip: s.language, icon: const Icon(Icons.translate), onPressed: app.toggleLang)],
          ),
          body: acc.signedIn
              ? _Complete(guest: guest)
              : SignInPanel(
                  title: s.gateTitle,
                  why: s.gateWhy,
                  footer: Column(children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(s.gateFirstOnline, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, height: 1.6, color: AppColors.muted)),
                    ),
                    ?guest,
                  ]),
                ),
        );
      },
    );
  }
}

/// Signed in without a phone (Google, Apple and Facebook give none): the profile form,
/// with the app opening by itself once it is saved complete.
class _Complete extends StatelessWidget {
  const _Complete({this.guest});
  final Widget? guest;

  @override
  Widget build(BuildContext context) => Column(children: [
        const Expanded(child: ProfilePanel()),
        if (guest != null) SafeArea(top: false, child: guest!),
      ]);
}

/// Shows [child] to a signed-in person; an iPhone guest sees the sign-in buttons with
/// [why] instead (MIRA). Elsewhere everyone is already signed in at the gate.
class AccountRequired extends StatelessWidget {
  const AccountRequired({super.key, required this.child, required this.why, this.standalone = false});
  final Widget child;
  final String Function(AppState app) why;
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app.account,
      builder: (context, _) => !app.account.needsAccount
          ? child
          : Scaffold(
              appBar: standalone ? AppBar(title: Text(app.s.signInTitle)) : null,
              body: SafeArea(child: SignInPanel(why: why(app))),
            ),
    );
  }
}

/// Before saving a code: an iPhone guest is sent to sign in first. True when the
/// person is (now) signed in.
Future<bool> ensureAccount(BuildContext context, String why) async {
  final acc = AppScope.of(context).account;
  if (!acc.needsAccount) return true;
  await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
            appBar: AppBar(),
            body: _PopWhenSignedIn(child: SignInPanel(why: why)),
          )));
  return !acc.needsAccount;
}

class _PopWhenSignedIn extends StatefulWidget {
  const _PopWhenSignedIn({required this.child});
  final Widget child;

  @override
  State<_PopWhenSignedIn> createState() => _PopWhenSignedInState();
}

class _PopWhenSignedInState extends State<_PopWhenSignedIn> {
  Account? _acc;

  void _check() {
    if (mounted && _acc != null && _acc!.signedIn) Navigator.of(context).maybePop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _acc ??= AppScope.of(context).account..addListener(_check);
  }

  @override
  void dispose() {
    _acc?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ads/ad_slot.dart';
import '../app_state.dart';
import '../config.dart';
import '../data/dial_codes.dart';
import '../data/fee_text.dart';
import '../data/funnel.dart';
import '../data/mira_client.dart';
import '../data/money.dart';
import '../data/rates.dart';
import '../data/ship_request.dart';
import '../data/tariff_models.dart';
import '../l10n.dart';
import 'account_screen.dart';
import 'contact_card.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens the request form for [code]; [entry] says where from (item / mira / favorites).
void openShipRequest(BuildContext context, String code, {required String entry}) {
  Funnel.shipTap(entry);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => ShipRequestScreen(code: code)));
}

/// «طلب عرض سعر شحن»: four required answers, the code and its published fee filled in.
/// No ads here (spec §3.2). A signed-in visitor is never asked for contact details; a
/// guest gives them once, as in MIRA (every field required, owner 2026-11-10).
class ShipRequestScreen extends StatefulWidget {
  const ShipRequestScreen({super.key, required this.code, this.requests, this.rates});
  final String code;

  /// Injected by tests.
  final ShipRequests? requests;
  final RatesSource? rates;

  @override
  State<ShipRequestScreen> createState() => _ShipRequestScreenState();
}

class _ShipRequestScreenState extends State<ShipRequestScreen> {
  late final ShipRequests _requests = widget.requests ?? ShipRequests();
  late String _code = widget.code;

  String _origin = '';
  ShipMode _mode = ShipMode.seaFcl;
  ShipDestination _dest = ShipDestination.unknown;
  String _size = '40HC';
  Incoterm _incoterm = Incoterm.unknown;
  bool _clearance = true;
  final _count = TextEditingController(text: '1');
  final _weight = TextEditingController();
  final _volume = TextEditingController();
  final _value = TextEditingController();
  final _notes = TextEditingController();

  MiraLead? _savedLead;
  bool _askContact = false;
  bool _busy = false;
  bool _failed = false;

  /// One key per form: a retry after a failure gets the same request number.
  String? _requestKey;
  List<ShippingRate> _rates = const [];

  static const _lastOriginKey = 'ship_last_origin';

  @override
  void initState() {
    super.initState();
    for (final c in [_count, _weight, _volume, _value, _notes]) {
      c.addListener(_changed);
    }
    _requests.client.savedLead().then((l) {
      if (mounted) setState(() => _savedLead = l);
    });
    _loadLastOrigin();
    if (AppConfig.shipPriceHint) {
      (widget.rates ?? RatesSource()).load().then((r) {
        if (mounted) setState(() => _rates = r);
      }).catchError((_) {});
    }
  }

  Future<void> _loadLastOrigin() async {
    final p = await SharedPreferences.getInstance();
    final o = p.getString(_lastOriginKey) ?? '';
    if (o.isNotEmpty && mounted && _origin.isEmpty) setState(() => _origin = o);
  }

  void _changed() {
    if (mounted) setState(() => _failed = false);
  }

  @override
  void dispose() {
    for (final c in [_count, _weight, _volume, _value, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  MiraLead? _accountLead(AppState app) {
    final account = app.account;
    if (!account.signedIn) return null;
    final p = account.profile;
    return MiraLead(
      name: p.name.isNotEmpty ? p.name : (account.user?.displayName ?? ''),
      phone: p.phone,
      whatsapp: p.phone,
      email: p.email.isNotEmpty ? p.email : (account.user?.email ?? ''),
      visitorId: 'acct-${account.user!.uid}',
    );
  }

  ShipQuote? _quote(AppState app) {
    final row = app.byCode(_code);
    if (row == null) return null;
    final count = parseAmount(_count.text);
    return ShipQuote(
      row: row,
      publishedFee: feeSummary(row, app.lang).headline,
      originCountry: _origin,
      mode: _mode,
      destination: _dest,
      containerSize: _size,
      containerCount: count == null || count != count.truncate() ? null : count.toInt(),
      weightKg: parseAmount(_weight.text),
      volumeCbm: parseAmount(_volume.text),
      goodsValueUsd: parseAmount(_value.text),
      incoterm: _incoterm,
      clearance: _clearance,
      notes: _notes.text.trim(),
    );
  }

  Future<void> _send() async {
    final app = AppScope.of(context);
    final quote = _quote(app);
    if (quote == null || !quote.complete || _busy) return;
    final who = _accountLead(app) ?? _savedLead;
    if (who == null) {
      setState(() => _askContact = true);
      return;
    }
    await _submit(quote, who);
  }

  Future<void> _contactGiven(MiraLead lead) async {
    final app = AppScope.of(context);
    final known = lead.withVisitorId(_savedLead?.visitorId.isNotEmpty == true ? _savedLead!.visitorId : MiraClient.newRequestKey());
    await _requests.client.saveLead(known);
    unawaited(_requests.client.upsertVisitor(known, lang: app.lang));
    if (!mounted) return;
    setState(() {
      _savedLead = known;
      _askContact = false;
    });
    final quote = _quote(app);
    if (quote != null && quote.complete) await _submit(quote, known);
  }

  Future<void> _submit(ShipQuote quote, MiraLead who) async {
    final app = AppScope.of(context);
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _failed = false;
    });
    _requestKey ??= MiraClient.newRequestKey();
    Funnel.shipSubmit(mode: quote.mode.wire, origin: quote.originCountry, signedIn: who.account);
    ShipSendResult? r;
    String reason = 'no_number';
    try {
      r = await _requests.send(quote, who, lang: app.lang, requestKey: _requestKey!).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      reason = 'timeout';
    } catch (_) {
      reason = 'http';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (r == null || !r.ok) {
      Funnel.shipFail(reason);
      if (mounted) setState(() => _failed = true);
      return;
    }
    Funnel.shipOk(quote.mode.wire);
    final p = await SharedPreferences.getInstance();
    await p.setString(_lastOriginKey, quote.originCountry);
    await ShipHistory.add(SentShipRequest(number: r.number, code: quote.row.code, displayCode: quote.row.displayCode, at: DateTime.now()));
    if (!r.isTest) Ads.quietUntil = DateTime.now().add(const Duration(days: AppConfig.shipQuietDays));
    if (!mounted) return;
    nav.pushReplacement(MaterialPageRoute(builder: (_) => ShipSentScreen(result: r!, displayCode: quote.row.displayCode)));
  }

  Future<void> _pickOrigin(S s, bool ar) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _CountryPicker(ar: ar, hint: s.shipFromPick),
    );
    if (picked != null) setState(() => _origin = picked);
  }

  Future<void> _changeCode() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => const _CodePicker(),
    );
    if (picked != null) setState(() => _code = picked);
  }

  String? _priceHint(S s, bool ar) {
    if (!AppConfig.shipPriceHint || _mode != ShipMode.seaFcl || _origin.isEmpty) return null;
    final country = dialCodes.where((c) => c.code == _origin).firstOrNull;
    if (country == null) return null;
    String norm(String v) => v.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
    final match = _rates
        .where((r) => r.toSyria && r.originCountry.toLowerCase() == country.en.toLowerCase() && norm(r.container) == norm(_size))
        .toList()
      ..sort((a, b) => a.priceUsd.compareTo(b.priceUsd));
    if (match.isEmpty) return null;
    return s.priceHint(ar ? country.ar : country.en, _size, usd(match.first.priceUsd));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.s;
    final ar = app.lang == 'ar';
    final row = app.byCode(_code);
    if (row == null) return Scaffold(appBar: AppBar(), body: Center(child: Text(s.noResults)));
    final quote = _quote(app);
    final ready = quote != null && quote.complete;
    final account = _accountLead(app);
    final known = account ?? _savedLead;
    final origin = dialCodes.where((c) => c.code == _origin).firstOrNull;
    final hint = _priceHint(s, ar);

    InputDecoration deco(String label, {String? prefix}) => InputDecoration(
          labelText: label,
          prefixText: prefix,
          isDense: true,
          border: const OutlineInputBorder(),
        );

    Widget chips<T>(List<(T, String)> options, T selected, ValueChanged<T> on) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, label) in options)
            ChoiceChip(
              label: Text(label),
              selected: v == selected,
              onSelected: _busy ? null : (_) => setState(() => on(v)),
              selectedColor: AppColors.gold,
              labelStyle: TextStyle(color: v == selected ? AppColors.ground : AppColors.text),
            ),
        ]);

    Widget number(TextEditingController c, String label, {String? prefix}) => TextField(
          controller: c,
          enabled: !_busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textDirection: TextDirection.ltr,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹.,٫]'))],
          decoration: deco(label, prefix: prefix),
        );

    return Scaffold(
      appBar: AppBar(title: Text(s.shipFormTitle)),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FittedBox(fit: BoxFit.scaleDown, child: CodeText(row.displayCode, size: 20)),
                    ),
                  ),
                  TextButton(onPressed: _busy ? null : _changeCode, child: Text(s.changeCode, style: const TextStyle(color: AppColors.goldText))),
                ]),
                const SizedBox(height: 4),
                Text(row.description(app.lang), style: const TextStyle(fontSize: 14, height: 1.5)),
                const SizedBox(height: 6),
                Text(feeSummary(row, app.lang).headline, style: const TextStyle(fontSize: 13, color: AppColors.goldText)),
              ]),
            ),
          ),
          GoldHeading(s.shipFrom),
          OutlinedButton(
            key: const ValueKey('ship-origin'),
            onPressed: _busy ? null : () => _pickOrigin(s, ar),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), alignment: AlignmentDirectional.centerStart),
            child: Text(origin == null ? s.shipFromPick : (ar ? origin.ar : origin.en),
                style: TextStyle(color: origin == null ? AppColors.muted : AppColors.text)),
          ),
          GoldHeading(s.shipMode),
          chips([(ShipMode.seaFcl, s.modeFcl), (ShipMode.seaLcl, s.modeLcl), (ShipMode.air, s.modeAir), (ShipMode.land, s.modeLand)], _mode,
              (v) => _mode = v),
          GoldHeading(s.shipQty),
          if (_mode == ShipMode.seaFcl) ...[
            number(_count, s.containerCount),
            const SizedBox(height: 10),
            Text(s.containerSize, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 6),
            chips([for (final c in containerSizes) (c, c == '40HC' ? "\u206640′ HC\u2069" : '$c′')], _size, (v) => _size = v),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(hint, style: const TextStyle(fontSize: 12.5, color: AppColors.goldText, height: 1.6)),
              ),
          ] else ...[
            number(_weight, s.weightKg),
            if (_mode == ShipMode.seaLcl || _mode == ShipMode.air) ...[
              const SizedBox(height: 10),
              number(_volume, s.volumeCbm),
            ],
          ],
          GoldHeading(s.shipTo),
          chips([
            (ShipDestination.unknown, s.destUnknown),
            (ShipDestination.latakia, s.destLatakia),
            (ShipDestination.tartus, s.destTartus),
            (ShipDestination.damascus, s.destDamascus),
            (ShipDestination.aleppo, s.destAleppo),
            (ShipDestination.other, s.destOther),
          ], _dest, (v) => _dest = v),
          const SizedBox(height: 12),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(s.moreDetails, style: const TextStyle(fontSize: 14, color: AppColors.goldText)),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                number(_value, s.goodsValue, prefix: 'USD '),
                const SizedBox(height: 12),
                Align(alignment: AlignmentDirectional.centerStart, child: Text(s.incoterm, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: chips([for (final i in Incoterm.values) (i, i == Incoterm.unknown ? s.incotermUnknown : i.wire)], _incoterm, (v) => _incoterm = v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.clearance),
                  value: _clearance,
                  onChanged: _busy ? null : (v) => setState(() => _clearance = v),
                ),
                TextField(
                  controller: _notes,
                  enabled: !_busy,
                  maxLength: 500,
                  minLines: 2,
                  maxLines: 5,
                  decoration: deco(s.shipNotes),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (_askContact && known == null) ...[
            Text(s.shipContactIntro, style: const TextStyle(fontSize: 13.5, height: 1.6)),
            const SizedBox(height: 8),
            ContactCard(initial: null, busy: _busy, onDone: _contactGiven, submitLabel: s.sendRequest),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountScreen())),
                child: Text(s.orSignIn, style: const TextStyle(color: AppColors.goldText)),
              ),
            ),
          ] else ...[
            if (known != null)
              Row(children: [
                Expanded(
                  child: Text(s.shipContactAs([known.name, if (known.whatsapp.isNotEmpty) known.whatsapp].where((e) => e.isNotEmpty).join(' · ')),
                      style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6)),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => account != null
                          ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountScreen()))
                          : setState(() {
                              _savedLead = null;
                              _askContact = true;
                            }),
                  child: Text(s.edit, style: const TextStyle(color: AppColors.goldText)),
                ),
              ]),
            if (_failed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(s.sendFailed, style: const TextStyle(color: AppColors.warn, fontSize: 13)),
              ),
            Pressable(
              child: FilledButton(
                key: const ValueKey('ship-send'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: AppColors.ground,
                  disabledBackgroundColor: AppColors.line,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: ready && !_busy ? _send : null,
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ground))
                    : Text(s.sendRequest, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(s.shipByLine, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
      ),
    );
  }
}

/// «وصل طلبك»: the number, when the team replies, WhatsApp. No ads.
class ShipSentScreen extends StatelessWidget {
  const ShipSentScreen({super.key, required this.result, required this.displayCode});
  final ShipSendResult result;
  final String displayCode;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).s;
    final number = result.number ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(s.requestReceived), automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.fromLTRB(24, 32, 24, 24), children: [
        const Icon(Icons.check_circle_outline, size: 56, color: AppColors.gold),
        const SizedBox(height: 16),
        Text(s.requestReceived, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        GestureDetector(
          onLongPress: () async {
            await Clipboard.setData(ClipboardData(text: number));
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.copied(number))));
          },
          child: Text(number, textAlign: TextAlign.center, textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AppColors.goldText, letterSpacing: 1)),
        ),
        const SizedBox(height: 12),
        Text(result.replyBy != null ? s.replyBefore(result.replyBy!) : s.replySoon,
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.6, color: AppColors.muted)),
        const SizedBox(height: 28),
        Pressable(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: AppColors.ground, minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.chat),
            label: Text(s.followWhatsapp, style: const TextStyle(fontWeight: FontWeight.w700)),
            onPressed: () {
              Funnel.whatsappTap();
              final url = Uri.parse(AppConfig.whatsappUrl).replace(queryParameters: {'text': s.whatsappText(number, displayCode)});
              launchUrl(url, mode: LaunchMode.externalApplication);
            },
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.backToCode),
        ),
        const SizedBox(height: 32),
        Text(s.signature, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ]),
    );
  }
}

/// «طلباتي»: what was sent from this phone (live status comes with phase 3).
class MyShipRequests extends StatelessWidget {
  const MyShipRequests({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).s;
    return FutureBuilder<List<SentShipRequest>>(
      future: ShipHistory.load(),
      builder: (context, snap) {
        final list = snap.data ?? const <SentShipRequest>[];
        if (list.isEmpty) return const SizedBox.shrink();
        String day(DateTime d) {
          final l = d.toLocal();
          return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GoldHeading(s.myRequests),
          for (final r in list.take(10))
            ListTile(
              leading: const Icon(Icons.local_shipping_outlined, color: AppColors.gold),
              title: Text(r.number ?? '—', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
              subtitle: Text('${r.displayCode} · ${day(r.at)}', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
            ),
        ]);
      },
    );
  }
}

class _CountryPicker extends StatefulWidget {
  const _CountryPicker({required this.ar, required this.hint});
  final bool ar;
  final String hint;

  @override
  State<_CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends State<_CountryPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = dialCodes.where((c) => c.code != 'SY').where((c) => q.isEmpty || c.ar.contains(q) || c.en.toLowerCase().contains(q)).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              autofocus: false,
              decoration: InputDecoration(hintText: widget.hint, prefixIcon: const Icon(Icons.search), isDense: true, border: const OutlineInputBorder()),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: ListView(children: [
              for (final c in list) ListTile(title: Text(widget.ar ? c.ar : c.en), onTap: () => Navigator.of(context).pop(c.code)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CodePicker extends StatefulWidget {
  const _CodePicker();

  @override
  State<_CodePicker> createState() => _CodePickerState();
}

class _CodePickerState extends State<_CodePicker> {
  List<TariffRow> _rows = const [];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(hintText: app.s.searchHint, prefixIcon: const Icon(Icons.search), isDense: true, border: const OutlineInputBorder()),
              onChanged: (v) => setState(() => _rows = app.search(v).take(40).toList()),
            ),
          ),
          Expanded(
            child: ListView(children: [
              for (final r in _rows)
                ListTile(
                  title: Text(r.displayCode, textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                  subtitle: Text(r.description(app.lang), maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.of(context).pop(r.code),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

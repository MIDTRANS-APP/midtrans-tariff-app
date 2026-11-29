import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ads/ad_slot.dart';
import '../app_state.dart';
import '../config.dart';
import '../data/countries.dart';
import '../data/fee_text.dart';
import '../data/funnel.dart';
import '../data/mira_client.dart';
import '../data/money.dart';
import '../data/rates.dart';
import '../data/ship_request.dart';
import '../data/tariff_models.dart';
import '../l10n.dart';
import 'home_button.dart';
import 'account_screen.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens the request form for [code]; [entry] says where from (item / mira / favorites).
void openShipRequest(BuildContext context, String? code, {required String entry}) {
  Funnel.shipTap(entry);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => ShipRequestScreen(code: code)));
}

/// «طلب عرض سعر شحن»: four required answers, the code and its published fee filled in.
/// No ads here (spec §3.2). Only a signed-in account (Google, Apple or Facebook) sends a
/// request (owner 2026-11-29): the platform makes them a customer and welcomes them, as
/// MIRA's customers are welcomed in the ERP; the account's token proves who asks.
class ShipRequestScreen extends StatefulWidget {
  const ShipRequestScreen({super.key, this.code, this.requests, this.rates, this.signedInAs, this.idToken, this.prefill});
  /// Null when the request starts from MIRA's chat: the code is then optional.
  final String? code;

  /// From the freight prices strip: route and container chosen.
  final ShipPrefill? prefill;

  /// Injected by tests.
  final ShipRequests? requests;
  final RatesSource? rates;
  final MiraLead? Function(AppState app)? signedInAs;
  final Future<String?> Function()? idToken;

  @override
  State<ShipRequestScreen> createState() => _ShipRequestScreenState();
}

class _ShipRequestScreenState extends State<ShipRequestScreen> {
  late final ShipRequests _requests = widget.requests ?? ShipRequests();
  late String? _code = widget.code;

  ShipDirection _direction = ShipDirection.import;
  String _gcc = 'AE';
  String _other = '';
  ShipMode _mode = ShipMode.seaFcl;
  final _lines = <_ContainerLine>[_ContainerLine('40HC', '1')];
  Incoterm _incoterm = Incoterm.unknown;
  bool _clearance = true;
  final _weight = TextEditingController();
  final _volume = TextEditingController();
  final _value = TextEditingController();
  final _notes = TextEditingController();

  bool _busy = false;
  bool _failed = false;

  /// One key per form: a retry after a failure gets the same request number.
  String? _requestKey;
  String? _lastSig;
  List<ShippingRate> _rates = const [];

  /// The last route sent: «direction|gcc|other».
  static const _lastRouteKey = 'ship_last_route';

  @override
  void initState() {
    super.initState();
    for (final c in [_weight, _volume, _value, _notes, for (final l in _lines) l.count]) {
      c.addListener(_changed);
    }
    final pre = widget.prefill;
    if (pre != null) {
      final o = pre.origin, d = pre.destination;
      if (d != null && isGcc(d) && o != null && o != d) {
        _direction = ShipDirection.import;
        _gcc = d;
        _other = o;
      } else if (o != null && isGcc(o) && d != null && o != d) {
        _direction = ShipDirection.export;
        _gcc = o;
        _other = d;
      }
      if (pre.container != null) _lines.first.type = pre.container!;
    }
    _loadLastOrigin();
    if (AppConfig.shipPriceHint) {
      (widget.rates ?? RatesSource()).load().then((r) {
        if (mounted) setState(() => _rates = r);
      }).catchError((_) {});
    }
  }

  Future<void> _loadLastOrigin() async {
    final p = await SharedPreferences.getInstance();
    final parts = (p.getString(_lastRouteKey) ?? '').split('|');
    if (parts.length != 3 || !mounted || _other.isNotEmpty) return;
    setState(() {
      _direction = parts[0] == 'export' ? ShipDirection.export : ShipDirection.import;
      if (isGcc(parts[1])) _gcc = parts[1];
      if (countryByCode(parts[2]) != null && parts[2] != _gcc) _other = parts[2];
    });
  }

  void _changed() {
    if (mounted) setState(() => _failed = false);
  }

  @override
  void dispose() {
    for (final c in [_weight, _volume, _value, _notes, for (final l in _lines) l.count]) {
      c.dispose();
    }
    super.dispose();
  }

  MiraLead? _accountLead(AppState app) {
    if (widget.signedInAs != null) return widget.signedInAs!(app);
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
    final row = _code == null ? null : app.byCode(_code!);
    return ShipQuote(
      row: row,
      publishedFee: row == null ? '' : feeSummary(row, app.lang).headline,
      direction: _direction,
      gccCountry: _gcc,
      otherCountry: _other,
      mode: _mode,
      containers: [
        for (final l in _lines)
          ShipContainer(l.type, switch (parseAmount(l.count.text)) { final n? when n == n.truncate() => n.toInt(), _ => null }),
      ],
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
    final who = _accountLead(app);
    if (quote == null || !quote.complete || _busy || who == null || who.phone.isEmpty) return;
    await _submit(quote, who);
  }

  Future<String?> _token(AppState app) async {
    if (widget.idToken != null) return widget.idToken!();
    try {
      return await app.account.user?.getIdToken();
    } catch (_) {
      return null;
    }
  }

  Future<void> _openAccount() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountScreen()));
    if (mounted) setState(() {});
  }

  Future<void> _submit(ShipQuote quote, MiraLead who) async {
    final app = AppScope.of(context);
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _failed = false;
    });
    // the same request on a retry keeps its key (same MIR number); a request changed
    // after a failure is a new one, or the platform would refuse it as a key clash
    final sig = jsonEncode(quote.toJson(app.lang));
    if (_requestKey == null || sig != _lastSig) {
      _requestKey = MiraClient.newRequestKey();
      _lastSig = sig;
    }
    Funnel.shipSubmit(mode: quote.mode.wire, origin: quote.originCountry, signedIn: who.account);
    ShipSendResult? r;
    String reason = 'no_number';
    try {
      final token = await _token(app);
      if (token == null) throw StateError('no_token');
      r = await _requests.send(quote, who, lang: app.lang, requestKey: _requestKey!, idToken: token).timeout(const Duration(seconds: 20));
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
    await p.setString(_lastRouteKey, '${quote.direction.wire}|${quote.gccCountry}|${quote.otherCountry}');
    await ShipHistory.add(SentShipRequest(number: r.number, code: quote.row?.code ?? '', displayCode: quote.row?.displayCode ?? '', at: DateTime.now()));
    if (!r.isTest) Ads.quietUntil = DateTime.now().add(const Duration(days: AppConfig.shipQuietDays));
    if (!mounted) return;
    nav.pushReplacement(MaterialPageRoute(builder: (_) => ShipSentScreen(result: r!, displayCode: quote.row?.displayCode ?? '')));
  }

  Future<void> _pickOther(S s, String lang) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _CountryPicker(lang: lang, hint: s.shipFromPick, exclude: _gcc, landOnly: _mode == ShipMode.land),
    );
    if (picked != null) setState(() => _other = picked);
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
    // a guide price only for sea imports into the Gulf, from the public list
    if (!AppConfig.shipPriceHint || _mode != ShipMode.seaFcl || _direction != ShipDirection.import || _other.isEmpty) return null;
    final country = countryByCode(_other);
    if (country == null) return null;
    final first = containerType(_lines.first.type);
    final rateKey = first?.rateKey;
    if (rateKey == null) return null;
    String norm(String v) => v.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
    final match = _rates
        .where((r) => r.toGulf && r.originCountry.toLowerCase() == country.en.toLowerCase() && norm(r.container) == norm(rateKey))
        .toList()
      ..sort((a, b) => a.priceUsd.compareTo(b.priceUsd));
    if (match.isEmpty) return null;
    return s.priceHint(country.name(ar ? 'ar' : 'en'), first!.label(ar ? 'ar' : 'en'), usd(match.first.priceUsd));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.s;
    final ar = app.lang == 'ar';
    final row = _code == null ? null : app.byCode(_code!);
    final quote = _quote(app);
    final ready = quote != null && quote.complete;
    final known = _accountLead(app);
    final other = countryByCode(_other);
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
      appBar: AppBar(title: Text(s.shipFormTitle), actions: const [HomeButton()]),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: row == null
                  // from MIRA's chat: the code is optional
                  ? Row(children: [
                      Expanded(child: Text(s.codeOptional, style: const TextStyle(fontSize: 14, color: AppColors.muted))),
                      TextButton(
                        key: const ValueKey('ship-pick-code'),
                        onPressed: _busy ? null : _changeCode,
                        child: Text(s.pickCode, style: const TextStyle(color: AppColors.goldText)),
                      ),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
          // the method first (owner 2026-11-29): land narrows the countries on offer
          GoldHeading(s.shipMode),
          chips([(ShipMode.seaFcl, s.modeFcl), (ShipMode.seaLcl, s.modeLcl), (ShipMode.air, s.modeAir), (ShipMode.land, s.modeLand)], _mode, (v) {
            _mode = v;
            if (v == ShipMode.land && _other.isNotEmpty && !landCountries.contains(_other)) _other = '';
          }),
          if (_mode == ShipMode.land)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(s.landNote, style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6)),
            ),
          GoldHeading(s.shipDirection),
          chips([(ShipDirection.import, s.dirImport), (ShipDirection.export, s.dirExport)], _direction, (v) => _direction = v),
          const SizedBox(height: 14),
          // import: from anywhere → a GCC state; export: a GCC state → anywhere
          for (final (isGccField, label) in _direction == ShipDirection.import
              ? [(false, s.fromLabel), (true, s.toLabel)]
              : [(true, s.fromLabel), (false, s.toLabel)]) ...[
            if (isGccField)
              DropdownButtonFormField<String>(
              key: const ValueKey('ship-gcc'),
              initialValue: _gcc,
              isExpanded: true,
              decoration: deco(label),
              items: [
                for (final c in gccCountries) DropdownMenuItem(value: c.code, child: Text(c.name(app.lang), overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _busy
                  ? null
                  : (v) => setState(() {
                        _gcc = v ?? _gcc;
                        if (_other == _gcc) _other = '';
                      }),
            )
            else
              InkWell(
                key: const ValueKey('ship-other'),
                borderRadius: BorderRadius.circular(4),
                onTap: _busy ? null : () => _pickOther(s, app.lang),
                child: InputDecorator(
                  decoration: deco(label).copyWith(suffixIcon: const Icon(Icons.arrow_drop_down)),
                  child: Text(other?.name(app.lang) ?? s.shipFromPick,
                      style: TextStyle(color: other == null ? AppColors.muted : AppColors.text), overflow: TextOverflow.ellipsis),
                ),
              ),
            const SizedBox(height: 12),
          ],
          GoldHeading(s.shipQty),
          if (_mode == ShipMode.seaFcl) ...[
            for (var i = 0; i < _lines.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              Row(key: ObjectKey(_lines[i]), crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('ship-type-$i'),
                    initialValue: _lines[i].type,
                    isExpanded: true,
                    decoration: deco(s.containerType),
                    items: [
                      for (final c in containerTypes)
                        DropdownMenuItem(value: c.code, child: Text(c.label(app.lang), overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: _busy ? null : (v) => setState(() => _lines[i].type = v ?? _lines[i].type),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(width: 84, child: number(_lines[i].count, s.containerCount)),
                if (_lines.length > 1)
                  IconButton(
                    key: ValueKey('ship-type-remove-$i'),
                    tooltip: s.removeContainerType,
                    icon: const Icon(Icons.close, color: AppColors.muted),
                    onPressed: _busy
                        ? null
                        : () {
                            final gone = _lines[i];
                            setState(() => _lines.remove(gone));
                            WidgetsBinding.instance.addPostFrameCallback((_) => gone.count.dispose());
                          },
                  ),
              ]),
            ],
            if (_lines.length < 6)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('ship-type-add'),
                  icon: const Icon(Icons.add, color: AppColors.gold, size: 18),
                  label: Text(s.addContainerType, style: const TextStyle(color: AppColors.goldText)),
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            final used = {for (final l in _lines) l.type};
                            final next = containerTypes.firstWhere((c) => !used.contains(c.code), orElse: () => containerTypes.last).code;
                            _lines.add(_ContainerLine(next, '1')..count.addListener(_changed));
                          }),
                ),
              ),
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
          if (known == null || known.phone.isEmpty) ...[
            // a request needs an account (owner 2026-11-29); a profile without a phone is completed first
            Text(known == null ? s.shipSignInNeeded : s.completeProfile, style: const TextStyle(fontSize: 13.5, height: 1.6)),
            const SizedBox(height: 10),
            Pressable(
              child: FilledButton.icon(
                key: const ValueKey('ship-sign-in'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: AppColors.ground,
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.person),
                label: Text(known == null ? s.shipSignIn : s.edit, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                onPressed: _openAccount,
              ),
            ),
          ] else ...[
            Row(children: [
              Expanded(
                child: Text(s.shipContactAs([known.name, known.phone].where((e) => e.isNotEmpty).join(' · ')),
                    style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6)),
              ),
              TextButton(
                onPressed: _busy ? null : _openAccount,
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

class _ContainerLine {
  _ContainerLine(this.type, String count) : count = TextEditingController(text: count);
  String type;
  final TextEditingController count;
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
      appBar: AppBar(title: Text(s.requestReceived), automaticallyImplyLeading: false, actions: const [HomeButton()]),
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
              subtitle: Text([if (r.displayCode.isNotEmpty) r.displayCode, day(r.at)].join(' · '), textDirection: TextDirection.ltr, textAlign: TextAlign.start),
            ),
        ]);
      },
    );
  }
}

class _CountryPicker extends StatefulWidget {
  const _CountryPicker({required this.lang, required this.hint, required this.exclude, this.landOnly = false});

  /// Land freight: only the countries trucks serve (owner 2026-11-29).
  final bool landOnly;
  final String lang;
  final String hint;

  /// The GCC state already chosen on the other end.
  final String exclude;

  @override
  State<_CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends State<_CountryPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = countriesSorted(widget.lang)
        .where((c) => c.code != widget.exclude)
        .where((c) => !widget.landOnly || landCountries.contains(c.code))
        .where((c) => q.isEmpty || c.ar.contains(q) || c.en.toLowerCase().contains(q))
        .toList();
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
              for (final c in list) ListTile(title: Text(c.name(widget.lang)), onTap: () => Navigator.of(context).pop(c.code)),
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

import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/dial_codes.dart';
import '../data/mira_client.dart';
import 'motion.dart';
import 'theme.dart';

/// Name, WhatsApp or mobile with its country, and an optional email: the one contact
/// step of MIRA's web chat, drawn in the app's design.
@visibleForTesting
String? deviceCountryForTest;

class ContactCard extends StatefulWidget {
  const ContactCard({super.key, required this.initial, required this.busy, required this.onDone, this.submitLabel});

  /// The button's words (the news popup's own; MIRA's «إرسال الطلب» otherwise).
  final String? submitLabel;
  final MiraLead? initial;
  final bool busy;
  final ValueChanged<MiraLead> onDone;

  @override
  State<ContactCard> createState() => _ContactCardState();
}

class _ContactCardState extends State<ContactCard> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _phone = TextEditingController();
  late final _email = TextEditingController(text: widget.initial?.email ?? '');
  String? _country;
  String? _error;

  @override
  void initState() {
    super.initState();
    // a known international number keeps its country; otherwise Syria, as the website's fallback
    final raw = (widget.initial?.phone ?? '').replaceAll(RegExp(r'[^\d+]'), '');
    if (raw.startsWith('+') || raw.startsWith('00')) {
      final digits = raw.replaceFirst(RegExp(r'^(\+|00)'), '');
      final match = (dialCodes.toList()..sort((a, b) => b.dial.length.compareTo(a.dial.length)))
          .where((c) => digits.startsWith(c.dial))
          .firstOrNull;
      if (match != null) {
        _country = widget.initial?.country.isNotEmpty == true ? widget.initial!.country : match.code;
        _phone.text = digits.substring(match.dial.length);
      } else {
        _phone.text = digits;
      }
    } else {
      _phone.text = raw;
    }
    _country ??= _deviceCountry() ?? 'SY';
  }

  /// The phone's region (ar_AE → AE), as the website takes the visitor's country from
  /// where they browse; Syria when the region is unknown, as the website does.
  static String? _deviceCountry() {
    if (deviceCountryForTest != null) return deviceCountryForTest;
    try {
      final m = RegExp(r'[_-]([A-Z]{2})\b').firstMatch(Platform.localeName);
      final cc = m?.group(1);
      return dialCodes.any((c) => c.code == cc) ? cc : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final s = AppScope.of(context).s;
    final name = _name.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final meta = dialCodes.where((c) => c.code == _country).firstOrNull;
    final digits = asciiDigitsOnly(_phone.text);
    final email = _email.text.trim();
    String? err;
    if (name.length < 2) {
      err = s.contactNoName;
    } else if (meta == null) {
      err = s.contactNoCountry;
    } else if (digits.length < 6) {
      err = s.contactBadPhone;
    } else if (email.isNotEmpty && !RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$').hasMatch(email)) {
      err = s.contactBadEmail;
    }
    setState(() => _error = err);
    if (err != null) return;
    final local = digits.replaceFirst(RegExp('^${meta!.dial}'), '').replaceFirst(RegExp(r'^0+'), '');
    FocusScope.of(context).unfocus();
    widget.onDone(MiraLead(name: name, phone: '+${meta.dial}$local', country: meta.code, email: email));
  }

  /// Arabic-Indic and Persian digits typed on an Arabic keyboard count as digits.
  static String asciiDigitsOnly(String v) {
    final b = StringBuffer();
    for (final r in v.runes) {
      if (r >= 0x30 && r <= 0x39) {
        b.writeCharCode(r);
      } else if (r >= 0x660 && r <= 0x669) {
        b.writeCharCode(r - 0x660 + 0x30);
      } else if (r >= 0x6F0 && r <= 0x6F9) {
        b.writeCharCode(r - 0x6F0 + 0x30);
      }
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.s;
    final ar = app.lang != 'en';
    InputDecoration deco(String label) => InputDecoration(labelText: label, isDense: true, filled: true, fillColor: AppColors.ground);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: _name, textInputAction: TextInputAction.next, decoration: deco(s.contactName), enabled: !widget.busy),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _country,
          isExpanded: true,
          decoration: deco(s.contactCountry),
          items: [
            for (final c in dialCodes)
              DropdownMenuItem(
                value: c.code,
                child: Text(ar ? '${c.ar}  \u2066+${c.dial}\u2069' : '${c.en} (+${c.dial})', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: widget.busy ? null : (v) => setState(() => _country = v),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          textInputAction: TextInputAction.next,
          decoration: deco(s.contactPhone),
          enabled: !widget.busy,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          decoration: deco(s.contactEmail),
          enabled: !widget.busy,
        ),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: AppColors.warn, fontSize: 12.5))),
        const SizedBox(height: 10),
        Pressable(child: FilledButton(onPressed: widget.busy ? null : _submit, child: Text(widget.submitLabel ?? s.contactSend))),
        const SizedBox(height: 6),
        Text(s.contactSaved, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      ]),
    );
  }
}

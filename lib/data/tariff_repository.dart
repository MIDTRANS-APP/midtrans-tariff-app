import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart' show GZipDecoder;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'tariff_models.dart';

/// Loads the GCC unified tariff: the last copy downloaded from mid-trans.com if there is
/// one, else the snapshot bundled in the app; then checks the website for a newer
/// file in the background. The file is read as published — never edited here.
class TariffRepository {
  TariffRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _cacheFile = 'gcc-customs-tariff.json';
  static const _etagKey = 'tariff_etag';
  static const _checkedKey = 'tariff_checked_at';

  /// A downloaded file replaces the saved copy only if it has about the size of the
  /// tariff, as many lines as it declares, and a code on every line.
  static bool looksComplete(TariffData d) {
    final declared = d.declaredCount;
    return d.rows.length >= AppConfig.minTariffRows &&
        (declared == null || declared == d.rows.length) &&
        d.rows.every((r) => r.code.isNotEmpty);
  }

  Future<File> _cachePath() async => File('${(await getApplicationSupportDirectory()).path}/$_cacheFile');

  /// Bundled search helpers; the app works without them if they fail to load.
  Future<void> loadContext() async {
    try {
      final bytes = await rootBundle.load(AppConfig.hsContextAsset);
      final text = utf8.decode(GZipDecoder().decodeBytes(bytes.buffer.asUint8List()));
      HsContext.current = HsContext.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      HsContext.current = HsContext.empty;
    }
  }

  /// True when the last [refresh] could not reach the website or got a bad file
  /// (so «no update» is not claimed when nothing was checked).
  bool lastCheckFailed = false;

  Future<TariffData> loadLocal() async {
    if (identical(HsContext.current, HsContext.empty)) await loadContext();
    try {
      final f = await _cachePath();
      if (await f.exists()) {
        final data = await compute(_parse, (await f.readAsString(), 'cache'));
        // a copy older than the snapshot shipped in this build gives way to the snapshot
        if (data.rows.isNotEmpty && data.reviewedOn.compareTo(AppConfig.bundledReviewedOn) >= 0) return data;
      }
    } catch (_) {
      // a damaged cache falls back to the bundled snapshot
    }
    // no usable saved copy: forget its ETag, or the website would answer 304 and never resend the file
    try {
      (await SharedPreferences.getInstance()).remove(_etagKey);
    } catch (_) {}
    final bytes = await rootBundle.load(AppConfig.bundledTariffAsset);
    // pure-Dart gunzip: same result on every platform (dart:io's zlib is native-only)
    final text = utf8.decode(GZipDecoder().decodeBytes(bytes.buffer.asUint8List()));
    return compute(_parse, (text, 'bundle'));
  }

  /// Downloads the website's file when it changed. Returns the new data, or null
  /// when nothing changed, the check is not due yet, or the website is unreachable.
  Future<TariffData?> refresh({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final last = DateTime.tryParse(prefs.getString(_checkedKey) ?? '');
    if (!force && last != null && DateTime.now().difference(last) < AppConfig.refreshEvery) return null;
    lastCheckFailed = false;
    try {
      final etag = prefs.getString(_etagKey);
      final res = await _client
          .get(Uri.parse(AppConfig.tariffUrl), headers: {'If-None-Match': ?etag})
          .timeout(const Duration(seconds: 20));
      await prefs.setString(_checkedKey, DateTime.now().toIso8601String());
      if (res.statusCode == 304) return null;
      if (res.statusCode != 200) {
        lastCheckFailed = true;
        return null;
      }
      final text = utf8.decode(res.bodyBytes);
      final data = await compute(_parse, (text, 'network'));
      if (!looksComplete(data)) {
        lastCheckFailed = true;
        return null; // never replace a good copy with a damaged one
      }
      // write then rename: an app closed mid-write never leaves a half file as the cache
      final dest = await _cachePath();
      final tmp = File('${dest.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(dest.path);
      final newTag = res.headers['etag'];
      if (newTag != null) await prefs.setString(_etagKey, newTag);
      return data;
    } catch (_) {
      lastCheckFailed = true;
      return null;
    }
  }
}

TariffData _parse((String, String) input) =>
    TariffData.fromJson(jsonDecode(input.$1) as Map<String, dynamic>, input.$2);

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/config/app_version.dart';
import '../core/config/env.dart';

/// A newer Android build published on the website.
class AppUpdate {
  const AppUpdate({required this.version, required this.build, required this.apkUrl, this.notes = ''});

  final String version;
  final int build;
  final String apkUrl;
  final String notes;

  /// Reads the published manifest; null when it isn't newer than this build.
  static AppUpdate? fromManifest(Map<String, dynamic> j, {int currentBuild = appBuild, Uri? base}) {
    final build = (j['build'] as num?)?.toInt() ?? 0;
    final apk = j['apk'] as String?;
    if (build <= currentBuild || apk == null || apk.isEmpty) return null;
    final url = (base ?? Uri.parse(updateManifestUrl)).resolve(apk).toString();
    return AppUpdate(version: '${j['version'] ?? ''}', build: build, apkUrl: url, notes: '${j['notes'] ?? ''}');
  }
}

/// Only the installed Android app checks; the website is always current.
bool get _shouldCheck => Env.hasBackend && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

final appUpdateProvider = FutureProvider<AppUpdate?>((ref) async {
  if (!_shouldCheck) return null;
  try {
    final res = await http
        .get(Uri.parse(updateManifestUrl), headers: {'cache-control': 'no-cache'})
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    return AppUpdate.fromManifest(jsonDecode(res.body) as Map<String, dynamic>);
  } catch (_) {
    return null; // offline or no manifest yet: try again next launch
  }
});

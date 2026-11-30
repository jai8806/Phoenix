import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/core/config/app_version.dart';
import 'package:phoenix/data/app_update.dart';

void main() {
  test('app_version.dart matches pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.trim(), 'version: $appVersion+$appBuild');
  });

  test('a newer build is offered with the APK link resolved against the site', () {
    final u = AppUpdate.fromManifest(
        {'version': '9.0.0', 'build': appBuild + 1, 'apk': 'Phoenix.apk', 'notes': 'Fixes'});
    expect(u, isNotNull);
    expect(u!.apkUrl, 'https://phoenix-rvce.vercel.app/app/Phoenix.apk');
    expect(u.notes, 'Fixes');
  });

  test('the same or an older build is not offered', () {
    expect(AppUpdate.fromManifest({'version': appVersion, 'build': appBuild, 'apk': 'Phoenix.apk'}), isNull);
    expect(AppUpdate.fromManifest({'version': '0.1.0', 'build': 1, 'apk': 'Phoenix.apk'}), isNull);
    expect(AppUpdate.fromManifest({'build': appBuild + 5}), isNull);
  });
}

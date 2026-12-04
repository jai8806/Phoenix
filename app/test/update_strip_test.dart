import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phoenix/app.dart';
import 'package:phoenix/core/router/app_router.dart';
import 'package:phoenix/data/app_update.dart';
import 'package:phoenix/data/models/user.dart';
import 'package:phoenix/data/precis_pack.dart';
import 'package:phoenix/data/providers.dart';

import 'live_mode_test.dart' show FakeUnitRepo, LiveAuth, cadet, now;

void main() {
  Future<(ProviderContainer, List<int>)> pump(WidgetTester tester, AppUser user) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final checks = <int>[];
    final c = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(LiveAuth(user)),
      initialUserProvider.overrideWithValue(user),
      unitRepositoryFactoryProvider.overrideWithValue((_) => FakeUnitRepo()),
      clockProvider.overrideWithValue(() => now),
      precisPackStoreProvider.overrideWithValue(MemoryPrecisPackStore()),
      appUpdateProvider.overrideWith((ref) async {
        checks.add(checks.length);
        return const AppUpdate(version: '9.9.9', build: 999, apkUrl: 'https://example.com/Phoenix.apk');
      }),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const PhoenixApp()));
    await tester.pumpAndSettle();
    return (c, checks);
  }

  testWidgets('a cadet stuck before the home screen still sees the update', (tester) async {
    await pump(tester, const AppUser(id: 'n1', fullName: 'New Cadet', role: AppRole.cadet));
    expect(find.text('Join your unit'), findsOneWidget);
    expect(find.text('Phoenix 9.9.9 is available'), findsOneWidget);
  });

  testWidgets('no update strip during an exam; it comes back after', (tester) async {
    final (c, _) = await pump(tester, cadet);
    expect(find.text('Phoenix 9.9.9 is available'), findsOneWidget);
    c.read(routerProvider).push(Routes.quiz('practice'));
    await tester.pumpAndSettle();
    expect(find.text('Phoenix 9.9.9 is available'), findsNothing);
    c.read(routerProvider).pop();
    await tester.pumpAndSettle();
    expect(find.text('Phoenix 9.9.9 is available'), findsOneWidget);
  });

  testWidgets('coming back to the app checks for updates again', (tester) async {
    final (_, checks) = await pump(tester, cadet);
    final before = checks.length;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(checks.length, greaterThan(before));
  });
}

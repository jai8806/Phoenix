// Phone screenshots of the main screens, for a design review:
//   PREVIEW=1 flutter test test/preview/app_tour_test.dart
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable, Offset, ThemeMode;
import 'package:phoenix/app.dart';
import 'package:phoenix/core/router/app_router.dart';
import 'package:phoenix/data/models/cadet_record.dart';
import 'package:phoenix/data/models/comms.dart';
import 'package:phoenix/data/models/user.dart';
import 'package:phoenix/data/precis_pack.dart';
import 'package:phoenix/data/providers.dart';

import '../live_mode_test.dart' show FakeUnitRepo, LiveAuth, cadet, now;

Future<void> _font(String family, String path) async {
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
  await loader.load();
}

const csuo = AppUser(id: 'u5', fullName: 'Rohan Das', role: AppRole.seniorCadet, appointment: Appointment.csuo, rank: 'CSUO',
    unitName: 'NCC RVCE · 2/2 Coy, 6 Kar Sig Regt', unitId: 'unit-1');

FakeUnitRepo _repo() {
  final r = FakeUnitRepo();
  r.eventsList.addAll([
    CalendarEvent(id: 'e1', title: 'Saturday parade', kind: EventKind.parade, startsAt: now.add(const Duration(days: 2)),
        location: 'RVCE ground', needsResponse: true, respondBy: now.add(const Duration(days: 1))),
    CalendarEvent(id: 'e2', title: 'B Cert mock 3', kind: EventKind.exam, startsAt: now.add(const Duration(days: 9))),
    CalendarEvent(id: 'e3', title: 'ATC Mysuru', kind: EventKind.camp, startsAt: now.add(const Duration(days: 20)), endsAt: now.add(const Duration(days: 30))),
  ]);
  for (var i = 0; i < 12; i++) {
    r.records.add(CadetRecord(id: 'c$i', data: {'regt_no': 'KA202${4 + i % 3}SDIA99900$i', 'name': 'CADET NUMBER $i', 'wing': i.isEven ? 'SD' : 'SW', 'enrol_year': 2024 + i % 3, 'rank': 'CDT'}));
  }
  return r;
}

void main() {
  final on = Platform.environment['PREVIEW'] == '1';
  Future<ProviderContainer> start(WidgetTester tester, AppUser user) async {
    await tester.runAsync(() async {
      await _font('Inter', 'assets/fonts/Inter.ttf');
      await _font('BarlowCondensed', 'assets/fonts/BarlowCondensed-Bold.ttf');
      await _font('MaterialIcons', '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    });
    tester.view.physicalSize = const Size(1179, 2556); // a common phone, 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = _repo();
    final c = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(LiveAuth(user)),
      initialUserProvider.overrideWithValue(user),
      unitRepositoryFactoryProvider.overrideWithValue((_) => repo),
      clockProvider.overrideWithValue(() => now),
      precisPackStoreProvider.overrideWithValue(MemoryPrecisPackStore()),
      figureFileStoreProvider.overrideWithValue(MemoryFigureFileStore()),
      figureDownloaderProvider.overrideWithValue((_) async => null),
    ]);
    addTearDown(c.dispose);
    if (Platform.environment['PREVIEW_DARK'] == '1') c.read(themeModeProvider.notifier).set(ThemeMode.dark);
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const PhoenixApp()));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(PhoenixApp), matchesGoldenFile('out/tour_$name${Platform.environment['PREVIEW_DARK'] == '1' ? '_dark' : ''}.png'));
  }

  testWidgets('cadet tour', (tester) async {
    final c = await start(tester, cadet);
    await shot(tester, 'cadet_today');
    c.read(routerProvider).go(Routes.learn);
    await shot(tester, 'cadet_learn');
    c.read(routerProvider).go(Routes.me);
    await shot(tester, 'cadet_me');
    c.read(routerProvider).go(Routes.ustaad);
    await shot(tester, 'cadet_ustaad');
  }, skip: !on);

  testWidgets('csuo tour', (tester) async {
    final c = await start(tester, csuo);
    await shot(tester, 'csuo_overview');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await shot(tester, 'csuo_drawer');
    c.read(routerProvider).go(Routes.today);
    await shot(tester, 'csuo_today');
    c.read(routerProvider).go(Routes.cadets);
    await shot(tester, 'csuo_cadets');
    c.read(routerProvider).go(Routes.tests);
    await shot(tester, 'csuo_tests');
  }, skip: !on);
}

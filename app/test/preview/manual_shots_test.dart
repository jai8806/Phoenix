// Screenshots for the user manual, on a phone with made-up cadets and data:
//   MANUAL=1 flutter test test/preview/manual_shots_test.dart --update-goldens
// Optional: MANUAL_HEADER / MANUAL_FOOTER = paths of letterhead images.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phoenix/app.dart';
import 'package:phoenix/core/router/app_router.dart';
import 'package:phoenix/data/models/cadet_record.dart';
import 'package:phoenix/data/models/comms.dart';
import 'package:phoenix/data/models/diary.dart';
import 'package:phoenix/data/models/sign_up_roster.dart';
import 'package:phoenix/data/models/test.dart';
import 'package:phoenix/data/models/user.dart';
import 'package:phoenix/data/precis_pack.dart';
import 'package:phoenix/data/providers.dart';
import 'package:phoenix/domain/event_report.dart';
import 'package:phoenix/domain/parade_state.dart';
import 'package:phoenix/domain/precis_search.dart';

import '../live_mode_test.dart' show FakeUnitRepo, LiveAuth, now;

Future<void> _font(String family, String path) async {
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
  await loader.load();
}

const unit = 'NCC RVCE · 6 KAR BN NCC';
const cadetUser = AppUser(id: 'u1', fullName: 'Meera Nair', role: AppRole.cadet, wing: Wing.army, division: Division.sw,
    rank: 'CDT', regimentalNo: 'KA2025SWIA0000012', unitName: unit, unitId: 'unit-1', trainingYear: 2);
const suoUser = AppUser(id: 'u5', fullName: 'Rohan Das', role: AppRole.seniorCadet, appointment: Appointment.suo, rank: 'SUO',
    wing: Wing.army, division: Division.sd, unitName: unit, unitId: 'unit-1');

const _names = [
  'ARJUN RAO', 'MEERA NAIR', 'KIRAN KUMAR', 'DIVYA SHETTY', 'RAHUL GOWDA', 'SNEHA PATIL', 'VIKRAM SINGH', 'ANANYA RAO',
  'SURESH M', 'POOJA K', 'ADITYA JOSHI', 'KAVYA HEGDE', 'MANOJ B', 'RIYA DESAI', 'NIKHIL S', 'TANVI KULKARNI',
  'PRADEEP N', 'LAKSHMI V', 'SANJAY R', 'NEHA GUPTA', 'ROHAN DAS', 'ISHA MENON', 'ABHISHEK P', 'SHRUTI BHAT',
];

Question q(String id, String label, String prompt, List<String> o, int a, {bool checked = true}) =>
    Question(id: id, subject: label, prompt: prompt, options: o, correctIndex: a, checked: checked);

final _bank = [
  q('m1', 'Map Reading (MR)', 'How many cardinal points are there?', ['Two', 'Four', 'Eight', 'Sixteen'], 1),
  q('m2', 'MR II', 'A spur is', ['A ridge projecting from high ground', 'A river bend', 'A flat plain', 'A valley'], 0),
  q('m3', 'Map Reading', 'Grid north is shown by', ['The compass needle', 'The vertical grid lines', 'The pole star', 'The sun'], 1),
  q('m4', 'Map Reading (MR)', 'A six-figure grid reference locates a point to within', ['1 km', '100 m', '10 m', '1 m'], 1),
  q('m5', 'MR III', 'Magnetic north is shown by', ['The compass needle', 'The grid lines', 'The map edge', 'The legend'], 0, checked: false),
  q('a1', 'Armed Forces', 'Who is the Supreme Commander of the Armed Forces?', ['Prime Minister', 'President', 'CDS', 'Defence Minister'], 1),
  q('a2', 'AF III', 'Which is the highest gallantry award in war?', ['Param Vir Chakra', 'Vir Chakra', 'Ashoka Chakra', 'Sena Medal'], 0),
  q('n1', 'NCC General', 'The motto of the NCC is', ['Unity and Discipline', 'Service before Self', 'Duty and Honour', 'Courage'], 0),
  q('n2', 'NCC General', 'How many Directorates are there in the NCC?', ['15', '17', '19', '21'], 1),
  q('w1', 'Weapon Training', 'The effective range of the 5.56 mm INSAS rifle is', ['200 m', '300 m', '400 m', '500 m'], 2),
  q('h1', 'Health and Hygiene', 'The first aid for a snake bite is to', ['Make the victim lie still and keep the limb below the heart',
    'Suck out the poison', 'Apply ice', 'Make the victim run'], 0),
  q('p1', 'Personality Development', 'The ability to understand others\' feelings is', ['Sympathy', 'Empathy', 'Apathy', 'Antipathy'], 1),
];

const _passages = [
  PrecisPassage(id: 1, title: 'Special Subject (Army) SD/SW (Oct 2025)', heading: 'MR III · Types of North', page: 187,
      content: 'There are three types of north. (a) True North is the direction of the North Pole. '
          '(b) Magnetic North is the direction in which the compass needle points. '
          '(c) Grid North is the direction of the vertical grid lines on a map.'),
  PrecisPassage(id: 2, title: 'NB & CP SD/SW (Oct 2025)', heading: 'NCC I · Organisation', page: 5,
      content: 'The NCC is headed by the Director General. Each battalion consists of companies that are commanded by '
          'the Associate NCC Officers (ANO) of the rank of Lieutenant, Captain, or Major.'),
];

FakeUnitRepo _repo() {
  final r = FakeUnitRepo();
  r.bank.addAll(_bank);
  r.diaryList.addAll([
    DiaryEntry(id: 'd1', type: SessionType.drill, date: now.subtract(const Duration(days: 1)), durationMinutes: 90,
        wentWell: 'Slow march stayed in step', toImprove: 'Arm swing to shoulder height'),
    DiaryEntry(id: 'd2', type: SessionType.pt, date: now.subtract(const Duration(days: 3)), durationMinutes: 45, wentWell: '2.4 km in 11 min'),
    DiaryEntry(id: 'd3', type: SessionType.mapReading, date: now.subtract(const Duration(days: 6)), durationMinutes: 60,
        wentWell: 'Six-figure grid references', toImprove: 'Setting the map with a compass'),
  ]);
  r.announcementsList
    ..clear()
    ..add(Announcement(id: 'x1', title: 'ATC Mysuru: names by Friday', body: 'Cadets going to ATC give your names to the CQMS by Friday.',
        author: 'SUO Rohan Das', createdAt: now.subtract(const Duration(hours: 5))));
  r.eventsList.addAll([
    CalendarEvent(id: 'e1', title: 'Saturday parade', kind: EventKind.parade, startsAt: now.add(const Duration(days: 2)),
        location: 'RVCE parade ground', needsResponse: true, respondBy: now.add(const Duration(days: 1)), details: 'Report 0700 in full uniform.'),
    CalendarEvent(id: 'e2', title: 'B Cert mock 3', kind: EventKind.exam, startsAt: now.add(const Duration(days: 9))),
    CalendarEvent(id: 'e3', title: 'ATC Mysuru', kind: EventKind.camp, startsAt: now.add(const Duration(days: 20)), endsAt: now.add(const Duration(days: 30))),
    for (var d = 1; d <= 4; d++)
      CalendarEvent(id: 'p$d', title: d.isEven ? 'IDSSC training' : 'Parade', kind: d.isEven ? EventKind.training : EventKind.parade,
          trainingType: d.isEven ? 'IDSSC training' : null, forYears: d.isEven ? const [2, 3] : null,
          startsAt: now.subtract(Duration(days: d * 3)), location: 'RVCE parade ground'),
  ]);
  for (final (i, n) in _names.indexed) {
    r.records.add(CadetRecord(id: 'c$i', data: {
      'regt_no': 'KA202${4 + i % 3}${i.isEven ? 'SD' : 'SW'}IA00000${(10 + i).toString()}',
      'name': n,
      'wing': i.isEven ? 'SD' : 'SW',
      'enrol_year': 2024 + i % 3,
      'rank': i == 20 ? 'SUO' : (i == 0 ? 'CSUO' : (i < 4 ? 'SGT' : 'CDT')),
    }));
  }
  for (var d = 1; d <= 4; d++) {
    r.marksByEvent['p$d'] = {
      for (final (i, _) in _names.indexed) 'c$i': i % 7 == 3 ? Mark.absent : (i % 11 == 5 && d == 2 ? Mark.excused : Mark.present),
    };
  }
  r.myMarks = [
    for (var d = 1; d <= 4; d++) (r.eventsList.firstWhere((e) => e.id == 'p$d'), d == 3 ? Mark.absent : Mark.present),
  ];
  final report = ReportData(
    activityName: 'Rashtriya Ekta Diwas', coverTitle: 'Rashtriya Ekta Diwas Celebrations', dateFrom: DateTime(2026, 10, 31),
    purpose: 'To promote national unity, create awareness about Sardar Patel and instil discipline',
    reportingTime: '0830', startTime: '0930', endTime: '1030', activities: 'Cadets ran around the campus as the Run for Unity and took the unity pledge',
    addressedBy: 'The ANO', participants: [
      for (final (i, n) in _names.take(6).indexed) ReportParticipant(rank: i == 0 ? 'CSUO' : 'CDT', name: titleCaseName(n), regtNo: 'KA2025SDIA00000${10 + i}'),
    ],
  );
  writeReportText(report);
  r.reportsList.add(EventReport(id: 'rep1', title: 'Rashtriya Ekta Diwas', data: report, createdBy: 'u5'));
  final h = Platform.environment['MANUAL_HEADER'], f = Platform.environment['MANUAL_FOOTER'];
  if (h != null) r.files['letterhead/header.jpg'] = File(h).readAsBytesSync();
  if (f != null) r.files['letterhead/footer.jpg'] = File(f).readAsBytesSync();
  return r;
}

void main() {
  final on = Platform.environment['MANUAL'] == '1';

  Future<(ProviderContainer, FakeUnitRepo)> start(WidgetTester tester, AppUser user) async {
    await tester.runAsync(() async {
      await _font('Inter', 'assets/fonts/Inter.ttf');
      await _font('BarlowCondensed', 'assets/fonts/BarlowCondensed-Bold.ttf');
      await _font('MaterialIcons', '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    });
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = _repo();
    final store = MemoryPrecisPackStore()..saved = _passages;
    final c = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(LiveAuth(user)),
      initialUserProvider.overrideWithValue(user),
      unitRepositoryFactoryProvider.overrideWithValue((_) => repo),
      clockProvider.overrideWithValue(() => now),
      precisPackStoreProvider.overrideWithValue(store),
      figureFileStoreProvider.overrideWithValue(MemoryFigureFileStore()),
      figureDownloaderProvider.overrideWithValue((_) async => null),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const PhoenixApp()));
    await tester.pumpAndSettle();
    return (c, repo);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(PhoenixApp), matchesGoldenFile('manual/$name.png'));
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Future<void> ask(WidgetTester tester, String text) async {
    await tester.enterText(find.widgetWithText(TextField, 'Ask a question'), text);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
  }

  testWidgets('start', (tester) async {
    await tester.runAsync(() async {
      await _font('Inter', 'assets/fonts/Inter.ttf');
      await _font('BarlowCondensed', 'assets/fonts/BarlowCondensed-Bold.ttf');
      await _font('MaterialIcons', '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    });
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final (name, user) in [('01_sign_in', null), ('02_join_unit', const AppUser(id: 'u9', fullName: 'New Cadet', role: AppRole.cadet))]) {
      final c = ProviderContainer(overrides: [
        authRepositoryProvider.overrideWithValue(_RosterAuth(user ?? cadetUser)),
        initialUserProvider.overrideWithValue(user),
        unitRepositoryFactoryProvider.overrideWithValue((_) => _repo()),
        clockProvider.overrideWithValue(() => now),
      ]);
      await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const PhoenixApp()));
      await tester.pumpAndSettle();
      // Let the NCC emblem decode before the picture is taken.
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pumpAndSettle();
      await shot(tester, name);
      if (user != null) {
        await tester.enterText(find.byType(TextField), 'ABCD1234');
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await shot(tester, '02b_pick_name');
        await tester.tap(find.text('Kiran Rao'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('SGT'));
        await tester.pumpAndSettle();
        await shot(tester, '02c_confirm_name');
      }
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }
  }, skip: !on);

  testWidgets('cadet', (tester) async {
    final (c, _) = await start(tester, cadetUser);
    c.read(practiceProgressProvider.notifier)
      ..record('m1', true)
      ..record('m2', true)
      ..record('m4', false);
    await shot(tester, '03_today');
    c.read(routerProvider).go(Routes.learn);
    await shot(tester, '04_learn');
    c.read(routerProvider).push(Routes.subject('Map Reading'));
    await shot(tester, '05_subject');
    c.read(routerProvider).push(Routes.practice('subject:Map Reading'));
    await tester.pumpAndSettle();
    await shot(tester, '06_practice_question');
    await tap(tester, find.text('B')); // pick option B of whichever question comes up
    await shot(tester, '07_practice_answered');
    c.read(routerProvider).go(Routes.ustaad);
    await tester.pumpAndSettle();
    await ask(tester, 'who is the head of ncc at college level');
    await shot(tester, '08_ustaad_fact');
    await ask(tester, 'how many directorates are there in ncc');
    await shot(tester, '09_ustaad_bank');
    c.read(routerProvider).go(Routes.diary);
    await shot(tester, '10_diary');
    c.read(routerProvider).go(Routes.me);
    await shot(tester, '11_me');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await shot(tester, '12_me_paperwork');
    c.read(routerProvider).push(Routes.event('e1'));
    await shot(tester, '13_event_rollcall');
    c.read(routerProvider).pop();
    c.read(routerProvider).push(Routes.askSeniors);
    await shot(tester, '14_ask_seniors');
  }, skip: !on);

  testWidgets('senior', (tester) async {
    final (c, _) = await start(tester, suoUser);
    await shot(tester, '20_command_home');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -650));
    await shot(tester, '21_command_home_more');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 650));
    await tap(tester, find.text('Training session'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'IDSSC training'));
    await tap(tester, find.widgetWithText(FilterChip, '2nd years'));
    await shot(tester, '22_training_pick');
    await tap(tester, find.text('Take attendance'));
    await tap(tester, find.textContaining('Mark the other'));
    await shot(tester, '23_training_attendance');
    await tester.pageBack();
    await tester.pumpAndSettle();
    if (find.text('Discard').evaluate().isNotEmpty) await tap(tester, find.text('Discard'));
    await tap(tester, find.text('Parade state'));
    if (find.text('Start').evaluate().isNotEmpty) await tap(tester, find.text('Start'));
    await tap(tester, find.textContaining('Mark the other'));
    await shot(tester, '24_parade_state');
    await tester.pageBack();
    await tester.pumpAndSettle();
    if (find.text('Discard').evaluate().isNotEmpty) await tap(tester, find.text('Discard'));
    await tap(tester, find.text('Attendance monitor'));
    await shot(tester, '25_attendance_monitor');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Event timeline'));
    await shot(tester, '26_timeline');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Nominal roll'));
    await tap(tester, find.text('Tick all shown'));
    await shot(tester, '27_nominal_roll');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Event report'));
    await shot(tester, '28_reports');
    await tap(tester, find.text('Rashtriya Ekta Diwas'));
    await shot(tester, '29_report_editor');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2600));
    await shot(tester, '30_report_text');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Letterhead'));
    await shot(tester, '31_letterhead');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    c.read(routerProvider).go(Routes.tests);
    await shot(tester, '32_tests');
    c.read(routerProvider).go(Routes.cadets);
    await shot(tester, '33_cadets');
    c.read(routerProvider).go(Routes.commandCalendar);
    await shot(tester, '34_calendar');
  }, skip: !on);
}

/// Sample nominal roll for the sign-up screenshots (made-up names).
class _RosterAuth extends LiveAuth {
  _RosterAuth(super.user);

  @override
  Future<List<RosterChoice>> rosterChoices({String? code}) async => const [
        RosterChoice(id: 'a', fullName: 'Aarav Sharma', division: Division.sd, trainingYear: 3, rank: 'CSUO', appointment: Appointment.csuo),
        RosterChoice(id: 'b', fullName: 'Diya Menon', division: Division.sw, trainingYear: 3, rank: 'JUO', appointment: Appointment.juo),
        RosterChoice(id: 'c', fullName: 'Kiran Rao', division: Division.sd, trainingYear: 3),
        RosterChoice(id: 'd', fullName: 'Meera Nair', division: Division.sw, trainingYear: 2),
        RosterChoice(id: 'e', fullName: 'Rohan Gowda', division: Division.sd, trainingYear: 2),
        RosterChoice(id: 'f', fullName: 'Ananya Iyer', division: Division.sw, trainingYear: 1),
        RosterChoice(id: 'g', fullName: 'Vikram Patil', division: Division.sd, trainingYear: 1),
      ];
}

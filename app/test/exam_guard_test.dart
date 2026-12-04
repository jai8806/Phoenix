import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phoenix/data/models/user.dart';
import 'package:phoenix/data/providers.dart';
import 'package:phoenix/features/shared/exam_guard.dart';

import 'live_mode_test.dart' show FakeExamSecurity, LiveAuth;

const _me = AppUser(id: 'g1', fullName: 'Test Cadet', role: AppRole.cadet, rank: 'CDT', unitName: 'Unit', unitId: 'u');

Future<(ExamSession, void Function(Duration))> pumpGuard(WidgetTester tester, ExamSecurity security) async {
  var now = DateTime(2026, 12, 4, 9);
  final session = ExamSession.load(null, userId: 'g1', testId: 't${DateTime.now().microsecondsSinceEpoch}');
  await tester.pumpWidget(ProviderScope(
    overrides: [
      examSecurityProvider.overrideWithValue(security),
      clockProvider.overrideWithValue(() => now),
      authRepositoryProvider.overrideWithValue(LiveAuth(_me)),
      initialUserProvider.overrideWithValue(_me),
    ],
    child: MaterialApp(home: Scaffold(body: ExamGuard(session: session, child: const Text('QUESTION 1')))),
  ));
  await tester.pump(const Duration(seconds: 1));
  return (session, (Duration d) => now = now.add(d));
}

void main() {
  testWidgets('an Android phone on the website is sent to the app; the paper never shows', (tester) async {
    await pumpGuard(tester, const BasicExamSecurity(mustUseApp: true));
    expect(find.text('Use the Phoenix app'), findsOneWidget);
    expect(find.text('QUESTION 1'), findsNothing);
  });

  testWidgets('on the website any loss of focus hides the paper, counts, and adds up the time away', (tester) async {
    final (session, advance) = await pumpGuard(tester, const BasicExamSecurity());
    expect(find.text('QUESTION 1'), findsOneWidget);
    expect(session.startedAt, isNotNull);

    // An overlay or another window takes focus (no tab switch).
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('QUESTION 1'), findsNothing);
    expect(find.text('The paper is hidden'), findsOneWidget);
    expect(session.leftApp, 1);

    advance(const Duration(seconds: 40));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('QUESTION 1'), findsOneWidget);
    expect(session.awaySeconds, 40);
  });

  testWidgets('in the Android app the notification shade is not counted, leaving the app is', (tester) async {
    final security = FakeExamSecurity()..online = false;
    final (session, advance) = await pumpGuard(tester, security);
    expect(find.text('QUESTION 1'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(session.leftApp, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    advance(const Duration(minutes: 2, seconds: 5));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(session.leftApp, 1);
    expect(session.awaySeconds, 125);
  });

  testWidgets('the paper carries the cadet\'s name as a watermark', (tester) async {
    await pumpGuard(tester, const BasicExamSecurity());
    final marks = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_Watermark');
    expect(marks, findsOneWidget);
    final painter = tester.widget<CustomPaint>(marks).painter!;
    expect((painter as dynamic).text as String, startsWith('CDT Test Cadet · 4/12 09:00'));
  });
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phoenix/app.dart';
import 'package:phoenix/core/router/app_router.dart';
import 'package:phoenix/data/auth_repository.dart';
import 'package:phoenix/data/models/sign_up_roster.dart';
import 'package:phoenix/data/models/user.dart';
import 'package:phoenix/data/providers.dart';

/// Stands in for Supabase: accounts start without a unit, "UNIT1234" is the only valid code.
class FakeBackend implements AuthRepository {
  FakeBackend({this.confirmEmail = false, this.roster = const []});

  final bool confirmEmail;

  /// The unit's nominal roll; empty = a unit that joins with the code alone.
  final List<RosterChoice> roster;
  final claimed = <String>{};
  String? claimedRank;
  AppUser? _user;
  final links = StreamController<AppUser>.broadcast();

  @override
  Stream<AppUser> get externalSignIns => links.stream;

  @override
  bool get isDemo => false;

  @override
  Future<AppUser?> restoreSession() async => null;

  @override
  Future<AppUser> signInAs(AppRole role) => throw UnsupportedError('demo only');

  @override
  Future<AppUser> signInWithPassword({required String email, required String password}) async {
    if (_user == null) throw const AuthFailure('No account');
    return _user!;
  }

  @override
  Future<AppUser?> signUp({required String email, required String password, required String fullName}) async {
    _user = AppUser(id: 'u1', fullName: fullName, role: AppRole.cadet);
    return confirmEmail ? null : _user;
  }

  @override
  Future<AppUser> joinUnit(String code) async {
    if (code != 'UNIT1234') throw const AuthFailure("That code doesn't match a unit.");
    return _user = AppUser(id: 'u1', fullName: _user!.fullName, role: AppRole.cadet, unitName: 'Test Unit');
  }

  @override
  Future<List<RosterChoice>> rosterChoices({String? code}) async {
    if (code != null && code != 'UNIT1234') throw const AuthFailure("That code doesn't match a unit.");
    return [for (final r in roster) if (!claimed.contains(r.id)) r];
  }

  @override
  Future<AppUser> claimRoster({String? code, required String entryId, String? rank}) async {
    final r = roster.firstWhere((r) => r.id == entryId);
    claimed.add(entryId);
    claimedRank = rank;
    return _user = AppUser(
        id: 'u1', fullName: r.fullName, role: AppRole.cadet, unitName: 'Test Unit', rank: r.rank ?? rank, trainingYear: r.trainingYear);
  }

  void needsToPick() => _user = AppUser(id: 'u1', fullName: 'Old Account', role: AppRole.cadet, unitName: 'Test Unit', unitId: 'unit', needsRoster: true);

  @override
  Future<AppUser> updateProfile(AppUser updated) async => _user = updated;

  @override
  Future<void> signOut() async => _user = null;
}

Future<ProviderContainer> pump(WidgetTester tester, AuthRepository repo) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = ProviderContainer(overrides: [
    authRepositoryProvider.overrideWithValue(repo),
    clockProvider.overrideWithValue(() => DateTime(2026, 11, 26, 9)),
  ]);
  addTearDown(c.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const PhoenixApp()));
  await tester.pumpAndSettle();
  return c;
}

Future<void> createAccount(WidgetTester tester) async {
  await tester.tap(find.text('New here? Create an account'));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, 'Full name'), 'Meera Nair');
  await tester.enterText(find.widgetWithText(TextField, 'Email'), 'meera@example.com');
  await tester.enterText(find.widgetWithText(TextField, 'Password'), 'longpassword1');
  await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
  await tester.pumpAndSettle();
}

String loc(ProviderContainer c) => c.read(routerProvider).state.matchedLocation;

void main() {
  testWidgets('new account must join a unit before reaching the app', (tester) async {
    final c = await pump(tester, FakeBackend());
    expect(find.text('Demo mode'), findsNothing);
    await createAccount(tester);
    expect(loc(c), Routes.joinUnit);
    expect(find.text('Join your unit'), findsOneWidget);

    // Can't wander off before joining.
    c.read(routerProvider).go(Routes.today);
    await tester.pumpAndSettle();
    expect(loc(c), Routes.joinUnit);

    await tester.enterText(find.widgetWithText(TextField, 'Unit code'), 'WRONG123');
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    expect(find.text("That code doesn't match a unit."), findsOneWidget);
    expect(loc(c), Routes.joinUnit);

    await tester.enterText(find.widgetWithText(TextField, 'Unit code'), 'UNIT1234');
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    expect(loc(c), Routes.today);
    expect(find.text('Good morning, Meera'), findsOneWidget);
  });

  testWidgets('sign-up that needs email confirmation explains the next step', (tester) async {
    final c = await pump(tester, FakeBackend(confirmEmail: true));
    await createAccount(tester);
    expect(loc(c), Routes.signIn);
    expect(find.textContaining('Open the confirmation link we emailed to meera@example.com'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('sign-up without a name asks for it', (tester) async {
    final c = await pump(tester, FakeBackend());
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your full name as it appears on your NCC records.'), findsOneWidget);
    expect(c.read(authControllerProvider), isNull);
  });

  testWidgets('live mode still lets visitors explore with sample data', (tester) async {
    final c = await pump(tester, FakeBackend());
    await tester.tap(find.text('Explore with sample data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue as Cadet'));
    await tester.pumpAndSettle();
    expect(loc(c), Routes.today);
    expect(find.text('Good morning, Aarav'), findsOneWidget);
  });

  testWidgets('opening the confirmation link signs the user in and asks for the unit code', (tester) async {
    final backend = FakeBackend(confirmEmail: true);
    final c = await pump(tester, backend);
    await createAccount(tester);
    expect(loc(c), Routes.signIn);
    backend.links.add(const AppUser(id: 'u1', fullName: 'Meera Nair', role: AppRole.cadet));
    await tester.pumpAndSettle();
    expect(loc(c), Routes.joinUnit);
    expect(find.text('Join your unit'), findsOneWidget);
  });

  const roll = [
    RosterChoice(id: 'r1', fullName: 'Test Suo', division: Division.sd, trainingYear: 3, rank: 'SUO', appointment: Appointment.suo),
    RosterChoice(id: 'r2', fullName: 'Test Third', division: Division.sw, trainingYear: 3),
    RosterChoice(id: 'r3', fullName: 'Meera Nair', division: Division.sd, trainingYear: 1),
  ];

  testWidgets('with a nominal roll, a new cadet picks their own name after the code', (tester) async {
    final backend = FakeBackend(roster: roll);
    final c = await pump(tester, backend);
    await createAccount(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Unit code'), 'UNIT1234');
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    expect(find.text('Pick your name'), findsOneWidget);
    expect(find.text('3RD YEAR'), findsOneWidget);
    expect(find.text('1ST YEAR'), findsOneWidget);
    expect(find.text('SUO'), findsOneWidget);
    expect(loc(c), Routes.joinUnit);

    await tester.enterText(find.widgetWithText(TextField, 'Search your name'), 'nair meera');
    await tester.pumpAndSettle();
    expect(find.text('Test Suo'), findsNothing);
    await tester.tap(find.text('Meera Nair'));
    await tester.pumpAndSettle();
    expect(find.text('Is this you?'), findsOneWidget);
    expect(find.text('Your rank'), findsNothing); // 1st years have no rank
    await tester.tap(find.text("Yes, that's me"));
    await tester.pumpAndSettle();
    expect(backend.claimed, {'r3'});
    expect(backend.claimedRank, isNull);
    expect(loc(c), Routes.today);
  });

  testWidgets('a 3rd year without an appointment chooses a rank', (tester) async {
    final backend = FakeBackend(roster: roll);
    await pump(tester, backend);
    await createAccount(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Unit code'), 'UNIT1234');
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Third'));
    await tester.pumpAndSettle();
    expect(find.text('Your rank'), findsOneWidget);
    final yes = find.widgetWithText(FilledButton, "Yes, that's me");
    expect(tester.widget<FilledButton>(yes).onPressed, isNull); // rank first
    await tester.tap(find.text('SGT'));
    await tester.pumpAndSettle();
    await tester.tap(yes);
    await tester.pumpAndSettle();
    expect(backend.claimedRank, 'SGT');
  });

  testWidgets('a member who joined before the roll picks their name without the code', (tester) async {
    final backend = FakeBackend(roster: roll)..needsToPick();
    final c = await pump(tester, backend);
    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'old@example.com');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'longpassword1');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(loc(c), Routes.joinUnit);
    expect(find.text('Pick your name'), findsOneWidget);
    expect(find.textContaining('only for cadets on the NCC RVCE nominal roll'), findsOneWidget);
    await tester.tap(find.text('Test Suo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Yes, that's me"));
    await tester.pumpAndSettle();
    expect(loc(c), Routes.today);
    expect(c.read(authControllerProvider)!.rank, 'SUO');
  });
}

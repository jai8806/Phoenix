import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/diary_stats.dart';
import '../domain/eligibility.dart';
import '../domain/hosted_tests.dart';
import '../domain/omr/progress.dart';
import '../domain/bank_answers.dart';
import '../domain/parade_state.dart' show Mark;
import '../domain/practice.dart' show PracticeAnswer, mergePractice;
import 'auth_repository.dart';
import 'demo/demo_data.dart';
import 'models/cadet_record.dart';
import 'models/comms.dart';
import 'models/queries.dart';
import 'models/diary.dart';
import 'models/roster.dart';
import 'models/test.dart';
import 'models/user.dart';
import 'exam/exam_data.dart';
import 'models/figure.dart';
import 'precis_pack.dart';
import 'unit_repository.dart';
import '../domain/precis_search.dart';

/// Overridden in main() and in tests.
final authRepositoryProvider = Provider<AuthRepository>((ref) => DemoAuthRepository());
final initialUserProvider = Provider<AppUser?>((ref) => null);
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

/// The clock, injectable so tests can freeze time.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// ---------------------------------------------------------------------------
// Session
// ---------------------------------------------------------------------------
final authControllerProvider = NotifierProvider<AuthController, AppUser?>(AuthController.new);

class AuthController extends Notifier<AppUser?> {
  @override
  AppUser? build() {
    // Opening the confirmation link signs the user in behind the scenes.
    final sub = ref.read(authRepositoryProvider).externalSignIns.listen(
      (user) {
        if (state?.id != user.id) state = user;
      },
      onError: (_) {}, // the sign-in screen still works if this fails
    );
    ref.onDispose(sub.cancel);
    return ref.read(initialUserProvider);
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<void> signInAs(AppRole role) async => state = await _repo.signInAs(role);

  /// Look around with sample data, even when a backend is configured.
  void exploreDemo(AppRole role) => state = DemoData.forRole(role);

  Future<void> signInWithPassword(String email, String password) async =>
      state = await _repo.signInWithPassword(email: email, password: password);

  /// Returns false when the account needs its email confirmed before signing in.
  Future<bool> signUp(String email, String password, String fullName) async {
    final user = await _repo.signUp(email: email, password: password, fullName: fullName);
    if (user != null) state = user;
    return user != null;
  }

  Future<void> joinUnit(String code) async => state = await _repo.joinUnit(code);

  Future<void> claimRoster({String? code, required String entryId, String? rank}) async =>
      state = await _repo.claimRoster(code: code, entryId: entryId, rank: rank);

  /// Sample users edit a local copy; live members save to the backend.
  Future<void> updateProfile(AppUser updated) async =>
      state = updated.isSample ? updated : await _repo.updateProfile(updated);

  Future<void> signOut() async {
    try {
      await _repo.signOut();
    } finally {
      state = null;
      // The précis saved for offline use belongs to the signed-in member only.
      try {
        await ref.read(precisPackStoreProvider).clear();
      } catch (_) {}
      // And the précis pictures saved on the phone.
      try {
        await ref.read(savedFiguresProvider.notifier).clear();
      } catch (_) {}
      // So does the list of anonymous query tickets: someone else signing in
      // on this phone must not be able to read them.
      await ref.read(queryTicketsProvider.notifier).clear();
    }
  }
}

// ---------------------------------------------------------------------------
// Appearance
// ---------------------------------------------------------------------------
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  ThemeMode build() {
    final saved = ref.read(sharedPreferencesProvider)?.getString(_key);
    return ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
  }

  void set(ThemeMode mode) {
    state = mode;
    ref.read(sharedPreferencesProvider)?.setString(_key, mode.name);
  }
}

// ---------------------------------------------------------------------------
// Live data
// ---------------------------------------------------------------------------

/// Builds the live repository for a signed-in member. Overridden in main()
/// when a backend is configured, and in tests with a fake.
final unitRepositoryFactoryProvider = Provider<UnitRepository Function(AppUser user)?>((ref) => null);

/// The live repository, or null in sample mode (demo build, "Explore with
/// sample data", or a member who hasn't joined a unit yet).
final unitRepositoryProvider = Provider<UnitRepository?>((ref) {
  final factory = ref.watch(unitRepositoryFactoryProvider);
  final user = ref.watch(authControllerProvider);
  if (factory == null || user == null || user.isSample || user.unitId == null) return null;
  return factory(user);
});

/// True when the screens show the unit's real data.
final isLiveProvider = Provider<bool>((ref) => ref.watch(unitRepositoryProvider) != null);

/// The latest problem loading live data, shown as a banner until it clears.
final syncIssueProvider = NotifierProvider<SyncIssueController, String?>(SyncIssueController.new);

class SyncIssueController extends Notifier<String?> {
  @override
  String? build() => null;

  void report(Object error) => state = error is UnitDataFailure ? error.message : 'Some data could not be loaded.';
  void clear() => state = null;
}

/// Shared shape for lists that come from demo data or from Supabase.
abstract class LiveListController<T> extends Notifier<List<T>> {
  List<T> demo();
  Future<List<T>> fetch(UnitRepository repo);

  UnitRepository? get repo => ref.read(unitRepositoryProvider);

  @override
  List<T> build() {
    final live = ref.watch(unitRepositoryProvider);
    if (live == null) return demo();
    Future.microtask(() => reload(live));
    return const [];
  }

  Future<void> reload([UnitRepository? r]) async {
    final live = r ?? repo;
    if (live == null) return;
    try {
      final items = await fetch(live);
      if (ref.mounted) state = items;
    } catch (e) {
      if (ref.mounted) ref.read(syncIssueProvider.notifier).report(e);
    }
  }
}

// ---------------------------------------------------------------------------
// Unit content
// ---------------------------------------------------------------------------
final announcementsProvider =
    NotifierProvider<AnnouncementsController, List<Announcement>>(AnnouncementsController.new);

class AnnouncementsController extends LiveListController<Announcement> {
  @override
  List<Announcement> demo() => DemoData.announcements(ref.read(clockProvider)());

  @override
  Future<List<Announcement>> fetch(UnitRepository repo) => repo.announcements();

  Future<void> edit(Announcement a, {required String title, required String body, required bool pinned}) async {
    final live = repo;
    if (live != null) {
      await live.updateAnnouncement(a.id, title: title, body: body, pinned: pinned);
      await reload(live);
      return;
    }
    state = [
      for (final x in state)
        x.id == a.id
            ? Announcement(id: a.id, title: title, body: body, author: a.author, createdAt: a.createdAt, pinned: pinned)
            : x,
    ];
  }

  Future<void> remove(String id) async {
    final live = repo;
    if (live != null) {
      await live.deleteAnnouncement(id);
      await reload(live);
      return;
    }
    state = [for (final x in state) if (x.id != id) x];
  }

  /// Posts to the unit (live) or adds locally (sample). Throws [UnitDataFailure] on failure.
  Future<void> post({required String title, required String body, required String author, bool pinned = false}) async {
    final live = repo;
    if (live != null) {
      await live.postAnnouncement(title: title, body: body, pinned: pinned);
      await reload(live);
      return;
    }
    state = [
      Announcement(
        id: 'a${DateTime.now().microsecondsSinceEpoch}',
        title: title,
        body: body,
        author: author,
        createdAt: ref.read(clockProvider)(),
        pinned: pinned,
      ),
      ...state,
    ];
  }
}

final eventsProvider = NotifierProvider<EventsController, List<CalendarEvent>>(EventsController.new);

class EventsController extends LiveListController<CalendarEvent> {
  @override
  List<CalendarEvent> demo() => DemoData.events(ref.read(clockProvider)());

  @override
  Future<List<CalendarEvent>> fetch(UnitRepository repo) => repo.events();

  Future<void> add(CalendarEvent e) async {
    final live = repo;
    if (live != null) {
      await live.addEvent(e);
      await reload(live);
      return;
    }
    state = [...state, e]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Future<void> edit(CalendarEvent e) async {
    final live = repo;
    if (live != null) {
      await live.updateEvent(e);
      await reload(live);
      return;
    }
    state = [for (final x in state) x.id == e.id ? e : x]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Future<void> remove(String id) async {
    final live = repo;
    if (live != null) {
      await live.deleteEvent(id);
      await reload(live);
      return;
    }
    state = [for (final x in state) if (x.id != id) x];
  }
}

/// The member's own roll-call replies, by event id.
final myResponsesProvider = NotifierProvider<MyResponsesController, List<EventResponse>>(MyResponsesController.new);

class MyResponsesController extends LiveListController<EventResponse> {
  @override
  List<EventResponse> demo() => const [];

  @override
  Future<List<EventResponse>> fetch(UnitRepository repo) => repo.myResponses();

  EventResponse? forEvent(String id) {
    for (final r in state) {
      if (r.eventId == id) return r;
    }
    return null;
  }

  /// Sends a reply (kept on the phone in sample mode). Throws UnitDataFailure.
  Future<void> respond(String eventId, Attendance status, {String? reason}) async {
    await repo?.respondToEvent(eventId, status, reason: reason);
    final me = ref.read(authControllerProvider);
    final reply = EventResponse(
      eventId: eventId,
      cadetId: me?.id ?? '',
      cadetName: me?.displayName ?? '',
      status: status,
      reason: status == Attendance.absent ? reason?.trim() : null,
      respondedAt: ref.read(clockProvider)(),
    );
    state = [for (final r in state) if (r.eventId != eventId) r, reply];
  }
}

/// Upcoming roll-calls the member hasn't answered yet, soonest first.
final pendingRollCallsProvider = Provider<List<CalendarEvent>>((ref) {
  final now = ref.watch(clockProvider)();
  final replied = {for (final r in ref.watch(myResponsesProvider)) r.eventId};
  return [
    for (final e in ref.watch(upcomingEventsProvider))
      if (e.repliesOpen(now) && !replied.contains(e.id)) e,
  ];
});

/// Upcoming events, soonest first.
final upcomingEventsProvider = Provider<List<CalendarEvent>>((ref) {
  final now = ref.watch(clockProvider)();
  return ref.watch(eventsProvider).where((e) => !e.startsAt.isBefore(now)).toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
});

final nextExamProvider = Provider<CalendarEvent?>((ref) {
  for (final e in ref.watch(upcomingEventsProvider)) {
    if (e.kind == EventKind.exam) return e;
  }
  return null;
});

/// Questions cadets practise with: the starter set in sample mode, the
/// unit's approved questions when live.
final questionBankProvider =
    NotifierProvider<QuestionBankController, List<Question>>(QuestionBankController.new);

class QuestionBankController extends LiveListController<Question> {
  @override
  List<Question> demo() => DemoData.questions;

  @override
  Future<List<Question>> fetch(UnitRepository repo) => repo.approvedQuestions();
}

/// Tests hosted by the unit: sample tests in sample mode, the unit's when live.
final testsProvider = NotifierProvider<TestsController, List<TestDefinition>>(TestsController.new);

class TestsController extends LiveListController<TestDefinition> {
  @override
  List<TestDefinition> demo() => DemoData.tests(ref.read(clockProvider)());

  @override
  Future<List<TestDefinition>> fetch(UnitRepository repo) => repo.tests();

  /// Hosts a test and returns its id. Throws [UnitDataFailure] with a message to show.
  Future<String> create(NewTest t) async {
    final live = repo;
    if (live == null) {
      final id = 't${DateTime.now().microsecondsSinceEpoch}';
      state = [
        TestDefinition(
          id: id,
          isDraft: t.draft,
          title: t.title,
          description: t.description,
          durationMinutes: t.durationMinutes,
          marking: t.marking,
          questionIds: t.questionIds,
          opensAt: t.opensAt,
          closesAt: t.closesAt,
          mode: t.mode,
          pattern: t.pattern,
          sheetCode: t.sheetCode,
          uploadMinutes: t.uploadMinutes,
          setSeed: t.setSeed,
          numbers: t.numbers ?? const [],
        ),
        ...state,
      ];
      return id;
    }
    final id = await live.createTest(t);
    await reload(live);
    return id;
  }

  /// Saves a draft's questions (sheet number -> question id).
  Future<void> setQuestions(String id, Map<int, String> byNumber) async {
    final entries = byNumber.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    final numbers = [for (final e in entries) e.key];
    final qids = [for (final e in entries) e.value];
    await repo?.setTestQuestions(id, numbers, qids);
    state = [for (final t in state) t.id == id ? t.copyWith(questionIds: qids, numbers: numbers) : t];
  }

  /// Publishes a draft so cadets see it.
  Future<void> publish(String id, {DateTime? scheduledFor, String? title}) async {
    await repo?.publishTest(id, scheduledFor: scheduledFor, title: title);
    state = [
      for (final t in state)
        t.id == id ? t.copyWith(isDraft: false, opensAt: scheduledFor, title: title) : t,
    ];
  }

  Future<void> delete(String id) async {
    await repo?.deleteTest(id);
    state = [for (final t in state) if (t.id != id) t];
  }

  /// Starts an OMR mock now (sample mode starts it locally).
  Future<void> start(TestDefinition t) async {
    final live = repo;
    final now = ref.read(clockProvider)();
    final started = live == null
        ? t.copyWith(startedAt: now, opensAt: now, closesAt: now.add(Duration(minutes: t.durationMinutes + t.uploadMinutes)))
        : await live.startTest(t);
    state = [for (final x in state) x.id == t.id ? started : x];
  }

  /// Records the cadet's score after they submit.
  void markTaken(String id, double score) =>
      state = [for (final t in state) t.id == id ? t.withMyScore(score) : t];
}

/// The member's own submitted attempts, with every answer.
final myHistoryProvider = NotifierProvider<MyHistoryController, List<AttemptHistory>>(MyHistoryController.new);

class MyHistoryController extends LiveListController<AttemptHistory> {
  @override
  List<AttemptHistory> demo() => const [];

  @override
  Future<List<AttemptHistory>> fetch(UnitRepository repo) => repo.attemptHistory();
}

/// Every attempt in the unit (admins).
final unitHistoryProvider = NotifierProvider<UnitHistoryController, List<AttemptHistory>>(UnitHistoryController.new);

class UnitHistoryController extends LiveListController<AttemptHistory> {
  @override
  List<AttemptHistory> demo() => const [];

  @override
  Future<List<AttemptHistory>> fetch(UnitRepository repo) => repo.attemptHistory(wholeUnit: true);
}

/// Sample records with attendance and camp, used only in sample mode.
final rosterProvider = Provider<List<RosterCadet>>(
    (ref) => ref.watch(isLiveProvider) ? const [] : DemoData.roster());

/// Everyone in the unit.
final membersProvider = NotifierProvider<MembersController, List<AppUser>>(MembersController.new);

class MembersController extends LiveListController<AppUser> {
  @override
  List<AppUser> demo() => [for (final r in DemoData.roster()) r.user];

  @override
  Future<List<AppUser>> fetch(UnitRepository repo) => repo.members();

  /// ANO, CSUO or SUO. Sample mode changes the local list.
  Future<void> updateMember(AppUser m, {required AppRole role, String? rank, Appointment? appointment}) async {
    final appt = role == AppRole.seniorCadet ? appointment : null;
    await repo?.updateMember(m.id, role: role, rank: rank, appointment: appt);
    state = [
      for (final u in state) u.id == m.id ? u.copyWith(role: role, rank: () => rank, appointment: () => appt) : u,
    ];
  }

  /// Frees the name [m] picked; they pick again next time they open the app.
  Future<void> unlinkRosterName(AppUser m) async => repo?.unlinkRosterName(m.id);

  Future<void> addRosterName({required String fullName, required Division division, required int trainingYear}) async =>
      repo?.addRosterName(fullName: fullName, division: division, trainingYear: trainingYear);
}

/// Every test score in the unit (admins see all, cadets their own).
final unitScoresProvider = NotifierProvider<UnitScoresController, List<ScoreRow>>(UnitScoresController.new);

class UnitScoresController extends LiveListController<ScoreRow> {
  @override
  List<ScoreRow> demo() => const [];

  @override
  Future<List<ScoreRow>> fetch(UnitRepository repo) => repo.unitScores();
}

/// Average test percentage per cadet id.
final testAveragesProvider = Provider<Map<String, double>>(
    (ref) => averagePercentByCadet(ref.watch(unitScoresProvider), ref.watch(testsProvider)));

final documentsProvider =
    NotifierProvider<DocumentsController, List<KnowledgeDocument>>(DocumentsController.new);

class DocumentsController extends LiveListController<KnowledgeDocument> {
  @override
  List<KnowledgeDocument> demo() => DemoData.documents();

  @override
  Future<List<KnowledgeDocument>> fetch(UnitRepository repo) => repo.documents();
}

/// The signed-in cadet's own record, if they are on the roster.
final myRecordProvider = Provider<RosterCadet?>((ref) {
  final me = ref.watch(authControllerProvider);
  if (me == null) return null;
  for (final r in ref.watch(rosterProvider)) {
    if (r.user.id == me.id) return r;
  }
  return null;
});

final myEligibilityProvider = Provider<EligibilityStatus?>((ref) => ref.watch(myRecordProvider)?.eligibility);

// ---------------------------------------------------------------------------
// Training diary
// ---------------------------------------------------------------------------
final diaryProvider = NotifierProvider<DiaryController, List<DiaryEntry>>(DiaryController.new);

class DiaryController extends LiveListController<DiaryEntry> {
  @override
  List<DiaryEntry> demo() => DemoData.diary(ref.read(clockProvider)())..sort((a, b) => b.date.compareTo(a.date));

  @override
  Future<List<DiaryEntry>> fetch(UnitRepository repo) => repo.diary();

  Future<void> add(DiaryEntry e) async {
    final live = repo;
    if (live != null) {
      await live.addDiaryEntry(e);
      await reload(live);
      return;
    }
    state = [e, ...state]..sort((a, b) => b.date.compareTo(a.date));
  }
}

final diaryStatsProvider = Provider<DiaryStats>(
  (ref) => computeDiaryStats(ref.watch(diaryProvider), today: ref.watch(clockProvider)()),
);

// ---------------------------------------------------------------------------
// Offline précis for Ustaad
// ---------------------------------------------------------------------------
final precisPackStoreProvider = Provider<PrecisPackStore>((ref) => MemoryPrecisPackStore());

enum PrecisStatus { sample, loading, ready, error }

class PrecisState {
  const PrecisState(this.status, {this.search, this.error, this.refreshing = false, this.figures = const []});

  final PrecisStatus status;
  final PrecisSearch? search;

  /// Figures from the précis, by chapter and page.
  final List<PrecisFigure> figures;

  /// Figures for a chapter of [book] (chapter codes repeat across books, e.g. "AF I").
  List<PrecisFigure> figuresFor(String chapterCode, {String? book, int? fromPage, int? toPage}) => [
        for (final f in figures)
          if (f.chapterCode == chapterCode &&
              (book == null || f.title == book) &&
              (fromPage == null || (f.page != null && f.page! >= fromPage && f.page! <= (toPage ?? fromPage))))
            f,
      ];
  final String? error;

  /// A newer copy is downloading while the saved one is in use.
  final bool refreshing;

  int get passageCount => search?.passages.length ?? 0;

  /// Books in the downloaded précis, in the order they were loaded.
  List<String> get books => {for (final p in search?.passages ?? const <PrecisPassage>[]) p.title}.toList();

  /// (code, title, passage count) for each chapter of [book], in book order.
  List<(String, String, int)> chaptersOf(String book) {
    final out = <String, (String, int)>{};
    for (final p in search?.passages ?? const <PrecisPassage>[]) {
      if (p.title != book) continue;
      final parts = p.heading.split(' · ');
      final (title, n) = out[parts.first] ?? (parts.length > 1 ? parts[1] : parts.first, 0);
      out[parts.first] = (title, n + 1);
    }
    return [for (final e in out.entries) (e.key, e.value.$1, e.value.$2)];
  }
}

/// Downloads the précis once, keeps it on the phone, and refreshes it in the
/// background, so Ustaad can answer instantly and offline without any AI.
final precisProvider = NotifierProvider<PrecisController, PrecisState>(PrecisController.new);

class PrecisController extends Notifier<PrecisState> {
  @override
  PrecisState build() {
    final repo = ref.watch(unitRepositoryProvider);
    if (repo == null) return const PrecisState(PrecisStatus.sample);
    Future.microtask(() => _start(repo));
    return const PrecisState(PrecisStatus.loading);
  }

  Future<void> _start(UnitRepository repo) async {
    final store = ref.read(precisPackStoreProvider);
    final saved = await store.load();
    final savedFigures = await store.loadFigures();
    if (!ref.mounted) return;
    if (saved != null && saved.isNotEmpty) {
      state = PrecisState(PrecisStatus.ready, search: PrecisSearch(saved), refreshing: true, figures: savedFigures);
    }
    await refresh(repo);
  }

  Future<void> refresh([UnitRepository? r]) async {
    final repo = r ?? ref.read(unitRepositoryProvider);
    if (repo == null) return;
    try {
      final passages = await repo.precisPassages();
      // Figures are optional: the précis still works if they can't load.
      List<PrecisFigure> figures;
      try {
        figures = await repo.figures();
      } catch (_) {
        figures = state.figures;
      }
      if (!ref.mounted) return;
      if (passages.isEmpty && state.search != null) {
        state = PrecisState(PrecisStatus.ready, search: state.search, figures: figures);
        return;
      }
      final store = ref.read(precisPackStoreProvider);
      await store.save(passages);
      await store.saveFigures(figures);
      if (!ref.mounted) return;
      state = PrecisState(PrecisStatus.ready, search: PrecisSearch(passages), figures: figures);
    } catch (e) {
      if (!ref.mounted) return;
      // Offline with a saved copy: keep answering from it.
      state = state.search != null
          ? PrecisState(PrecisStatus.ready, search: state.search, figures: state.figures)
          : PrecisState(PrecisStatus.error,
              error: e is UnitDataFailure ? e.message : "Couldn't download the study material.");
    }
  }
}

// ---------------------------------------------------------------------------
// Exam prep: track, exam date and study-plan progress (saved on the phone)
// ---------------------------------------------------------------------------
final certTrackProvider = NotifierProvider<CertTrackController, CertTrack>(CertTrackController.new);

class CertTrackController extends Notifier<CertTrack> {
  static const _key = 'cert_track';

  @override
  CertTrack build() {
    final saved = ref.read(sharedPreferencesProvider)?.getString(_key);
    if (saved != null) return CertTrack.values.firstWhere((t) => t.name == saved, orElse: () => CertTrack.b);
    final user = ref.read(authControllerProvider);
    return (user?.trainingYear ?? 2) >= 3 ? CertTrack.c : CertTrack.b;
  }

  void set(CertTrack t) {
    state = t;
    ref.read(sharedPreferencesProvider)?.setString(_key, t.name);
  }
}

/// The exam date the cadet plans for: their own choice, else the next exam on
/// the unit calendar, else null.
final examDateProvider = NotifierProvider<ExamDateController, DateTime?>(ExamDateController.new);

class ExamDateController extends Notifier<DateTime?> {
  static const _key = 'exam_date';

  @override
  DateTime? build() {
    final saved = ref.read(sharedPreferencesProvider)?.getString(_key);
    if (saved != null) return DateTime.tryParse(saved);
    return ref.watch(nextExamProvider)?.startsAt;
  }

  void set(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    state = day;
    ref.read(sharedPreferencesProvider)?.setString(_key, day.toIso8601String());
  }
}

/// Plan items ticked off, keyed "yyyy-mm-dd|item".
/// Chapters the cadet has marked as studied ("book|code"), kept on the phone.
final studiedChaptersProvider = NotifierProvider<StudiedChaptersController, Set<String>>(StudiedChaptersController.new);

class StudiedChaptersController extends Notifier<Set<String>> {
  static const _key = 'chapters_studied';

  @override
  Set<String> build() => (ref.read(sharedPreferencesProvider)?.getStringList(_key) ?? const []).toSet();

  void toggle(String id) {
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    state = next;
    ref.read(sharedPreferencesProvider)?.setStringList(_key, next.toList());
  }
}

final planProgressProvider = NotifierProvider<PlanProgressController, Set<String>>(PlanProgressController.new);

class PlanProgressController extends Notifier<Set<String>> {
  static const _key = 'plan_done';

  @override
  Set<String> build() => (ref.read(sharedPreferencesProvider)?.getStringList(_key) ?? const []).toSet();

  void toggle(String id) {
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    state = next;
    ref.read(sharedPreferencesProvider)?.setStringList(_key, next.toList());
  }
}

/// Signed links to figure files, fetched in batches and kept for the session.
/// Where précis pictures are saved on the phone (on disk in the app).
final figureFileStoreProvider = Provider<FigureFileStore>((ref) => MemoryFigureFileStore());

/// Downloads one picture; null if it fails. Replaced in tests.
final figureDownloaderProvider = Provider<Future<Uint8List?> Function(String url)>((ref) => _download);

Future<Uint8List?> _download(String url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final res = await (await client.getUrl(Uri.parse(url))).close();
    if (res.statusCode != 200) return null;
    final b = BytesBuilder(copy: false);
    await for (final chunk in res) {
      b.add(chunk);
    }
    return b.takeBytes();
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Paths of the pictures already saved on this phone.
final savedFiguresProvider = NotifierProvider<SavedFiguresController, Set<String>>(SavedFiguresController.new);

class SavedFiguresController extends Notifier<Set<String>> {
  /// Done once the phone's saved pictures are known.
  late Future<void> loaded;

  @override
  Set<String> build() {
    loaded = ref.read(figureFileStoreProvider).list().then((found) {
      if (ref.mounted && found.isNotEmpty) state = {...state, ...found};
    }).catchError((_) {});
    return const {};
  }

  void add(String path) => state = {...state, path};

  Future<void> clear() async {
    state = const {};
    await ref.read(figureFileStoreProvider).clear();
  }
}

/// Short-lived links to pictures not yet on the phone. Each one is then
/// downloaded and saved, so the chapter works offline next time.
final figureUrlsProvider = NotifierProvider<FigureUrlsController, Map<String, String>>(FigureUrlsController.new);

class FigureUrlsController extends Notifier<Map<String, String>> {
  final _pending = <String>{};
  final _queue = <(String, String)>[];
  int _running = 0;

  @override
  Map<String, String> build() {
    ref.watch(unitRepositoryProvider);
    return const {};
  }

  Future<void> ensure(List<String> paths) async {
    final repo = ref.read(unitRepositoryProvider);
    ref.read(savedFiguresProvider);
    await ref.read(savedFiguresProvider.notifier).loaded;
    if (!ref.mounted) return;
    final saved = ref.read(savedFiguresProvider);
    final missing = [
      for (final p in paths)
        if (!saved.contains(p) && !state.containsKey(p) && !_pending.contains(p)) p,
    ];
    if (repo == null || missing.isEmpty) return;
    _pending.addAll(missing);
    try {
      final urls = await repo.figureUrls(missing);
      if (!ref.mounted) return;
      state = {...state, ...urls};
      _queue.addAll([for (final e in urls.entries) (e.key, e.value)]);
      _pump();
    } catch (_) {
      // Leave them missing; they show once there is a connection.
    } finally {
      _pending.removeAll(missing);
    }
  }

  // Saves up to four pictures at a time.
  void _pump() {
    while (_running < 4 && _queue.isNotEmpty) {
      final (path, url) = _queue.removeAt(0);
      _running++;
      _save(path, url).whenComplete(() {
        _running--;
        if (ref.mounted) _pump();
      });
    }
  }

  Future<void> _save(String path, String url) async {
    final bytes = await ref.read(figureDownloaderProvider)(url);
    if (bytes == null || bytes.isEmpty || !ref.mounted) return;
    try {
      await ref.read(figureFileStoreProvider).write(path, bytes);
      if (ref.mounted) ref.read(savedFiguresProvider.notifier).add(path);
    } catch (_) {}
  }
}

// ---------------------------------------------------------------------------
// Anonymous queries
// ---------------------------------------------------------------------------
const _ticketsKey = 'anon_query_tickets';

/// The private ticket codes of queries asked from this phone.
final queryTicketsProvider = NotifierProvider<QueryTicketsController, List<String>>(QueryTicketsController.new);

class QueryTicketsController extends Notifier<List<String>> {
  @override
  List<String> build() => ref.read(sharedPreferencesProvider)?.getStringList(_ticketsKey) ?? const [];

  Future<void> add(String code) async {
    if (state.contains(code)) return;
    state = [code, ...state];
    await ref.read(sharedPreferencesProvider)?.setStringList(_ticketsKey, state);
  }

  Future<void> clear() async {
    state = const [];
    await ref.read(sharedPreferencesProvider)?.remove(_ticketsKey);
  }
}

/// The member's own queries (found by the tickets on this phone).
final myQueriesProvider = FutureProvider.autoDispose<List<AnonQuery>>((ref) async {
  final repo = ref.watch(unitRepositoryProvider);
  final tickets = ref.watch(queryTicketsProvider);
  if (repo == null) return const [];
  return repo.myQueries(tickets);
});

/// CSUO / SUO (and JUO / CSM / CQMS for queries opened to them).
final queryInboxProvider = FutureProvider.autoDispose<List<AnonQuery>>((ref) async {
  final repo = ref.watch(unitRepositoryProvider);
  final me = ref.watch(authControllerProvider);
  if (repo == null || me == null || !me.canHandleQueries(toAllSeniors: true)) return const [];
  return repo.queryInbox();
});


// ---------------------------------------------------------------------------
// Cadet records (nominal rolls)
// ---------------------------------------------------------------------------
final cadetRecordsProvider = NotifierProvider<CadetRecordsController, AsyncValue<List<CadetRecord>>>(CadetRecordsController.new);

class CadetRecordsController extends Notifier<AsyncValue<List<CadetRecord>>> {
  @override
  AsyncValue<List<CadetRecord>> build() {
    final repo = ref.watch(unitRepositoryProvider);
    final me = ref.watch(authControllerProvider);
    // Every member of the unit may read the records (the unit's decision); only command edits them.
    if (repo == null || me == null || me.unitId == null) return const AsyncData([]);
    repo.cadetRecords().then((v) {
      if (ref.mounted) state = AsyncData(v);
    }, onError: (Object e, StackTrace st) {
      if (ref.mounted) state = AsyncError(e, st);
    });
    return const AsyncLoading();
  }

  Future<void> reload() async {
    final repo = ref.read(unitRepositoryProvider);
    if (repo == null) return;
    state = AsyncData(await repo.cadetRecords());
  }

  Future<CadetRecord> save(String? id, Map<String, Object?> changes) async {
    final repo = ref.read(unitRepositoryProvider)!;
    final saved = await repo.saveCadetRecord(id, changes);
    final list = state.value ?? const <CadetRecord>[];
    state = AsyncData([for (final c in list) if (c.id != saved.id) c, saved]);
    return saved;
  }

  Future<void> remove(String id) async {
    await ref.read(unitRepositoryProvider)?.deleteCadetRecord(id);
    state = AsyncData([for (final c in state.value ?? const <CadetRecord>[]) if (c.id != id) c]);
  }
}

// ---------------------------------------------------------------------------
// Training sessions and attendance monitoring
// ---------------------------------------------------------------------------

/// The unit's cadets on record (name, rank, regimental no, wing, year only).
final unitCadetListProvider = FutureProvider.autoDispose<List<CadetRecord>>((ref) async {
  final repo = ref.watch(unitRepositoryProvider);
  return repo == null ? const [] : repo.unitCadetList();
});

/// Every attendance mark in the unit: event id -> cadet record id -> mark.
final allAttendanceProvider = FutureProvider.autoDispose<Map<String, Map<String, Mark>>>((ref) async {
  final repo = ref.watch(unitRepositoryProvider);
  return repo == null ? const {} : repo.allAttendance();
});

/// The signed-in cadet's own attendance marks, newest first.
final myAttendanceProvider = FutureProvider.autoDispose<List<(CalendarEvent, Mark)>>((ref) async {
  final repo = ref.watch(unitRepositoryProvider);
  if (repo == null) return const [];
  try {
    return await repo.myAttendance();
  } catch (_) {
    return const []; // setup 53 not run yet, or not on the unit's records
  }
});

// ---------------------------------------------------------------------------
// Practice progress (on this device)
// ---------------------------------------------------------------------------

/// Question id -> whether the cadet's latest answer was right. Kept on the
/// device (works offline) and synced with the cadet's account, so a subject
/// started on the phone can be finished on a laptop. Latest answer wins.
final practiceProgressProvider =
    NotifierProvider<PracticeProgressController, Map<String, bool>>(PracticeProgressController.new);

class PracticeProgressController extends Notifier<Map<String, bool>> {
  static const _key = 'practice_progress_v2';
  static const _oldKey = 'practice_progress_v1';
  static const _resetsKey = 'practice_resets_v1';

  Map<String, PracticeAnswer> _answers = {};
  Map<String, DateTime> _resets = {};
  Future<void>? _syncing;

  @override
  Map<String, bool> build() {
    final repo = ref.watch(unitRepositoryProvider);
    _load();
    if (repo != null) Future.microtask(sync);
    return _view();
  }

  Map<String, bool> _view() => {for (final e in _answers.entries) e.key: e.value.correct};
  DateTime _now() => ref.read(clockProvider)();

  void _load() {
    final prefs = ref.read(sharedPreferencesProvider);
    _answers = {};
    _resets = {};
    try {
      final raw = prefs?.getString(_key);
      if (raw != null) {
        for (final e in (jsonDecode(raw) as Map).entries) {
          final v = e.value as List;
          _answers[e.key as String] = PracticeAnswer(v[0] as bool, DateTime.fromMillisecondsSinceEpoch((v[1] as num).toInt()));
        }
      } else {
        // Progress saved before syncing existed: keep it, as the oldest answers.
        final old = prefs?.getString(_oldKey);
        if (old != null) {
          for (final e in (jsonDecode(old) as Map).entries) {
            _answers[e.key as String] = PracticeAnswer(e.value as bool, DateTime(2026));
          }
        }
      }
      final resets = prefs?.getString(_resetsKey);
      if (resets != null) {
        for (final e in (jsonDecode(resets) as Map).entries) {
          _resets[e.key as String] = DateTime.fromMillisecondsSinceEpoch((e.value as num).toInt());
        }
      }
    } catch (_) {
      _answers = {};
    }
  }

  void _save() {
    final prefs = ref.read(sharedPreferencesProvider);
    prefs?.setString(_key, jsonEncode({
      for (final e in _answers.entries) e.key: [e.value.correct, e.value.at.millisecondsSinceEpoch],
    }));
    prefs?.setString(_resetsKey, jsonEncode({for (final e in _resets.entries) e.key: e.value.millisecondsSinceEpoch}));
  }

  /// Merge with the account: take newer answers from it, send newer ones to it.
  Future<void> sync() => _syncing ??= _sync().whenComplete(() => _syncing = null);

  Future<void> _sync() async {
    final repo = ref.read(unitRepositoryProvider);
    if (repo == null) return;
    try {
      final server = await repo.practiceAnswers();
      final m = mergePractice(local: _answers, server: server, resets: _resets);
      _answers = m.merged;
      state = _view();
      _save();
      if (m.push.isNotEmpty) await repo.savePracticeAnswers(m.push);
      if (m.delete.isNotEmpty) await repo.deletePracticeAnswers(m.delete);
    } catch (_) {
      // Offline or setup 54 not run yet: the device copy still works; try next time.
    }
  }

  void record(String questionId, bool right) {
    final a = PracticeAnswer(right, _now());
    _answers = {..._answers, questionId: a};
    _resets.remove(questionId);
    state = _view();
    _save();
    ref.read(unitRepositoryProvider)?.savePracticeAnswers({questionId: a}).then((_) {}, onError: (_) {});
  }

  /// Start a set again: forget these questions here and on the account.
  void reset(Iterable<String> questionIds) {
    final drop = questionIds.toSet();
    final now = _now();
    _answers = {for (final e in _answers.entries) if (!drop.contains(e.key)) e.key: e.value};
    for (final id in drop) {
      _resets[id] = now;
    }
    state = _view();
    _save();
    ref.read(unitRepositoryProvider)?.deletePracticeAnswers(drop).then((_) {}, onError: (_) {});
  }
}

/// The answered bank and past-paper questions, indexed for Ustaad (offline).
final bankIndexProvider = Provider<BankIndex>((ref) => BankIndex(ref.watch(questionBankProvider)));

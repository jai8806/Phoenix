import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/cadet_record.dart';
import 'models/comms.dart';
import 'models/queries.dart';
import 'models/diary.dart';
import 'models/figure.dart';
import 'models/test.dart';
import 'models/user.dart';
import 'models/ustaad.dart';
import '../domain/event_report.dart';
import '../domain/omr/progress.dart';
import '../domain/parade_state.dart';
import '../domain/practice.dart' show PracticeAnswer;
import '../domain/precis_search.dart';

/// Everything a signed-in member reads or writes for their unit.
abstract interface class UnitRepository {
  Future<List<Announcement>> announcements();
  Future<void> postAnnouncement({required String title, required String body, bool pinned = false});

  /// Seniors and the ANO: change or remove a notice.
  Future<void> updateAnnouncement(String id, {required String title, required String body, required bool pinned});
  Future<void> deleteAnnouncement(String id);

  Future<List<CalendarEvent>> events();
  Future<void> addEvent(CalendarEvent event);

  /// Saves changes to an event or training session.
  Future<void> updateEvent(CalendarEvent event);

  /// Deletes an event or training session, with its replies and attendance.
  Future<void> deleteEvent(String eventId);

  /// Replaces an event's details (a training session's "taken by" and work done).
  Future<void> updateEventDetails(String eventId, String? details);

  /// The member's own replies to roll-calls.
  Future<List<EventResponse>> myResponses();

  /// Coming, or absent with a reason. Can be changed until replies close.
  Future<void> respondToEvent(String eventId, Attendance status, {String? reason});

  /// Everyone's replies to one event (admins).
  Future<List<EventResponse>> eventResponses(String eventId);

  /// Admins: whether a cadet actually came.
  Future<void> markAttendance(String eventId, String cadetId, bool attended);

  Future<List<DiaryEntry>> diary();
  Future<void> addDiaryEntry(DiaryEntry entry);

  /// Approved questions the cadet can practise with (unit bank and shared approved ones).
  Future<List<Question>> approvedQuestions();
  Future<List<ReviewItem>> reviewQueue();
  /// Confirms or corrects a question for the unit; returns the id cadets now get
  /// (a shared question becomes the unit's own copy).
  Future<String> approveQuestion(String id, int answer, {String? prompt, List<String>? options});

  Future<List<KnowledgeDocument>> documents();

  /// The AI's plain explanation. [chunkIds] are the précis passages the app
  /// already found and [facts] any checked quick fact, so both answers agree.
  ///
  /// [mode] 'answer' writes Ustaad's main answer; 'simple' explains it more simply.
  Future<UstaadReply> askUstaad(String question,
      {List<int> chunkIds = const [], List<String> facts = const [], String mode = 'simple'});

  /// Every précis passage this member may read, for offline search.
  Future<List<PrecisPassage>> precisPassages();

  /// Figures (maps, signs, badges, diagrams) with their chapter and page.
  Future<List<PrecisFigure>> figures();

  /// Short-lived links to figure files, keyed by storage path.
  Future<Map<String, String>> figureUrls(List<String> paths);

  // Hosted tests ------------------------------------------------------------

  /// The unit's tests, newest first, with the member's own score on each.
  Future<List<TestDefinition>> tests();
  Future<List<Question>> testQuestions(String testId);
  /// Returns the new test's id.
  Future<String> createTest(NewTest test);
  Future<void> deleteTest(String testId);

  /// Replaces a draft's questions: [questionIds][i] goes at sheet number [numbers][i].
  Future<void> setTestQuestions(String testId, List<int> numbers, List<String> questionIds);

  /// Publishes a draft (ANO / CSUO / SUO), optionally scheduled for [scheduledFor].
  Future<void> publishTest(String testId, {DateTime? scheduledFor, String? title});

  /// Saves a question written or corrected by the unit (approved for the unit).
  Future<Question> addUnitQuestion(Question q);

  // Cadet records (nominal rolls): ANO, CSUO, SUO only -----------------------
  Future<List<CadetRecord>> cadetRecords();

  /// Saves [changes] to a record, or adds a cadet when [id] is null. Returns it.
  Future<CadetRecord> saveCadetRecord(String? id, Map<String, Object?> changes);

  /// A cadet who left NCC: their details are deleted.
  Future<void> deleteCadetRecord(String id);

  // Parade state -------------------------------------------------------------
  /// All cadets on record with name, rank, regt no, wing and batch only (any admin).
  Future<List<CadetRecord>> unitCadetList();
  Future<Map<String, Mark>> attendanceMarks(String eventId);
  Future<void> saveAttendance(String eventId, Map<String, Mark> marks);

  /// Every attendance mark in the unit: event id -> cadet record id -> mark.
  Future<Map<String, Map<String, Mark>>> allAttendance();

  /// The signed-in cadet's own marks, newest first (matched by regimental number).
  Future<List<(CalendarEvent, Mark)>> myAttendance();

  // Event reports ------------------------------------------------------------

  Future<List<EventReport>> reports();

  /// Saves a report; returns its id (new reports get one).
  Future<String> saveReport(String? id, String title, ReportData data);
  Future<void> deleteReport(String id);

  /// The unit's private files (letterhead, report photos), by path inside
  /// the unit's folder, e.g. "letterhead/header.jpg".
  Future<void> uploadUnitFile(String path, Uint8List bytes, String contentType);
  Future<Uint8List?> downloadUnitFile(String path);
  Future<void> deleteUnitFile(String path);

  /// Deletes the signed-in member's own account and profile.
  Future<void> deleteMyAccount();

  /// The AI's rewrite of a report draft: introduction, objectives, conduct,
  /// outcome, conclusion and itinerary.
  Future<Map<String, dynamic>> polishReport(Map<String, Object?> report);

  /// The signed-in cadet's practice answers, by question id.
  Future<Map<String, PracticeAnswer>> practiceAnswers();
  Future<void> savePracticeAnswers(Map<String, PracticeAnswer> answers);
  Future<void> deletePracticeAnswers(Iterable<String> questionIds);

  // Anonymous queries -------------------------------------------------------
  /// Sends a query; nothing that names the asker is stored.
  Future<void> askQuery(String token, {required String subject, required String body, required QueryCategory category, required bool toAllSeniors});

  /// The asker's own queries, by their ticket codes.
  Future<List<AnonQuery>> myQueries(List<String> tokens);

  /// Seniors who may read queries: the unit's queries they can see.
  Future<List<AnonQuery>> queryInbox();

  /// A reply: with [token] it is the asker's, otherwise a senior's.
  Future<void> replyToQuery(String queryId, String body, {String? token});
  Future<void> setQueryStatus(String queryId, QueryStatus status, {String? token});

  /// Marked on the server; returns the score. A cadet can submit once.
  /// For an OMR mock, pass the uploaded sheet photo and how it was read.
  Future<double> submitAttempt(String testId, Map<String, int> answers,
      {int focusLost = 0,
      int wentOnline = 0,
      int awaySeconds = 0,
      String? sheetPath,
      String? setLabel,
      int scanFlags = 0,
      int corrected = 0});

  /// Senior / ANO: extra time for everyone. An OMR mock gets more paper time
  /// and/or upload time; a test in the app a later deadline. Returns the new close.
  Future<DateTime?> extendTest(String testId, {int paperMinutes = 0, int uploadMinutes = 0});

  /// Senior / ANO: removes a cadet's OMR attempt so they can scan their sheet
  /// again for the next [minutes], even after the upload window. Returns until when.
  Future<DateTime> allowRescan(String testId, String cadetId, {int minutes = 30});

  /// ANO / senior cadet: starts an OMR mock now; it closes after the paper and the upload window.
  Future<TestDefinition> startTest(TestDefinition test);

  /// Uploads the cadet's sheet photo; returns its storage path.
  Future<String> uploadSheet(String testId, Uint8List jpeg);

  /// Short-lived link to a sheet photo.
  Future<String?> sheetUrl(String path);

  /// Submitted attempts with every answer and its question: the member's own,
  /// or the whole unit's for admins.
  Future<List<AttemptHistory>> attemptHistory({bool wholeUnit = false});

  /// The member's own answers to a test they took.
  Future<Map<String, int?>> myAnswers(String testId);

  /// Every attempt at a test (admins).
  Future<List<AttemptRecord>> testAttempts(String testId);

  /// Every score in the unit (admins), for averages.
  Future<List<ScoreRow>> unitScores();

  // Roster ------------------------------------------------------------------

  Future<List<AppUser>> members();

  /// ANO only: change a member's role or rank.
  Future<void> updateMember(String id, {required AppRole role, String? rank, Appointment? appointment});

  /// CSUO / SUO / ANO: free a name someone picked by mistake. They pick again.
  Future<void> unlinkRosterName(String memberId);

  /// CSUO / SUO / ANO: add a cadet missing from the sign-up nominal roll.
  Future<void> addRosterName({required String fullName, required Division division, required int trainingYear});
}

/// Thrown with a message that is safe to show.
class UnitDataFailure implements Exception {
  const UnitDataFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

class SupabaseUnitRepository implements UnitRepository {
  SupabaseUnitRepository(this._client, this._user);

  final SupabaseClient _client;
  final AppUser _user;

  String get _unitId => _user.unitId!;

  /// "column … does not exist": the database is behind the app.
  static bool _missingColumn(PostgrestException e) =>
      e.code == '42703' || e.code == 'PGRST204' || e.message.contains('does not exist');

  Future<T> _guard<T>(Future<T> Function() run, String doing) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw UnitDataFailure(e.message.contains('row-level security')
          ? "You don't have permission to $doing."
          : "Couldn't $doing. Check your connection and try again.");
    } on UnitDataFailure {
      rethrow;
    } catch (_) {
      throw UnitDataFailure("Couldn't $doing. Check your connection and try again.");
    }
  }

  @override
  Future<List<Announcement>> announcements() => _guard(() async {
        final rows = await _client
            .from('announcements')
            .select('id, title, body, pinned, created_at, author:profiles(full_name, rank)')
            .order('created_at', ascending: false)
            .limit(100);
        return [for (final r in rows) announcementFromRow(r)];
      }, 'load announcements');

  @override
  Future<void> updateAnnouncement(String id, {required String title, required String body, required bool pinned}) =>
      _guard(() async {
        final rows = await _client
            .from('announcements')
            .update({'title': title, 'body': body, 'pinned': pinned})
            .eq('id', id)
            .select('id');
        if (rows.isEmpty) throw const UnitDataFailure("You don't have permission to edit this announcement.");
      }, 'save the announcement');

  @override
  Future<void> deleteAnnouncement(String id) => _guard(() async {
        final rows = await _client.from('announcements').delete().eq('id', id).select('id');
        if (rows.isEmpty) throw const UnitDataFailure("You don't have permission to delete this announcement.");
      }, 'delete the announcement');

  @override
  Future<void> postAnnouncement({required String title, required String body, bool pinned = false}) =>
      _guard(() async {
        await _client.from('announcements').insert({
          'unit_id': _unitId,
          'author_id': _user.id,
          'title': title,
          'body': body,
          'pinned': pinned,
        });
      }, 'post the announcement');

  @override
  Future<List<CalendarEvent>> events() => _guard(() async {
        final rows = await _client.from('calendar_events').select().order('starts_at').limit(500);
        return [for (final r in rows) eventFromRow(r)];
      }, 'load the calendar');

  @override
  Future<void> updateEvent(CalendarEvent e) => _guard(() async {
        final row = {
          'title': e.title,
          'kind': e.kind.name,
          'starts_at': e.startsAt.toUtc().toIso8601String(),
          'ends_at': e.endsAt?.toUtc().toIso8601String(),
          'location': e.location,
          'details': e.details,
          'needs_response': e.needsResponse,
          'respond_by': e.respondBy?.toUtc().toIso8601String(),
          'training_type': e.kind == EventKind.training ? e.trainingType : null,
          'for_years': e.forAllYears ? null : e.forYears,
        };
        List<dynamic> rows;
        try {
          rows = await _client.from('calendar_events').update(row).eq('id', e.id).select('id');
        } on PostgrestException catch (err) {
          if (!_missingColumn(err)) rethrow;
          // A database without the training columns: keep them in the details.
          final legacy = {...row}..remove('training_type')..remove('for_years');
          if (e.kind == EventKind.training) {
            legacy['kind'] = EventKind.event.name;
            legacy['details'] = e.details == null ? trainingMarker(e) : '${trainingMarker(e)}\n${e.details}';
          }
          rows = await _client.from('calendar_events').update(legacy).eq('id', e.id).select('id');
        }
        if (rows.isEmpty) throw const UnitDataFailure("You don't have permission to edit this.");
      }, 'save the changes');

  @override
  Future<void> deleteEvent(String eventId) => _guard(() async {
        final rows = await _client.from('calendar_events').delete().eq('id', eventId).select('id');
        if (rows.isEmpty) {
          throw const UnitDataFailure('Only a senior, or the cadet who started this session, can delete it.');
        }
      }, 'delete it');

  @override
  Future<void> updateEventDetails(String eventId, String? details) => _guard(() async {
        // Keep the "[training: …]" line of a session saved on an older database.
        final row = await _client.from('calendar_events').select('details').eq('id', eventId).single();
        final old = row['details'] as String? ?? '';
        final marker = RegExp(r'^\[training: .+?\]').firstMatch(old)?.group(0);
        final next = marker == null ? details : (details == null ? marker : '$marker\n$details');
        final rows = await _client.from('calendar_events').update({'details': next}).eq('id', eventId).select('id');
        if (rows.isEmpty) throw const UnitDataFailure("You don't have permission to edit this session.");
      }, 'save the session notes');

  @override
  Future<void> addEvent(CalendarEvent e) => _guard(() async {
        final row = {
          'unit_id': _unitId,
          'title': e.title,
          'kind': e.kind.name,
          'starts_at': e.startsAt.toUtc().toIso8601String(),
          'ends_at': e.endsAt?.toUtc().toIso8601String(),
          'location': e.location,
          'created_by': _user.id,
          'details': e.details,
          'needs_response': e.needsResponse,
          'respond_by': e.respondBy?.toUtc().toIso8601String(),
          if (e.trainingType != null) 'training_type': e.trainingType,
          if (!e.forAllYears) 'for_years': e.forYears,
        };
        try {
          await _client.from('calendar_events').insert(row);
        } on PostgrestException catch (err) {
          // A database without setup 53 (no training kind or columns): save it as
          // an event and keep the training type and years in its details.
          final behind = e.kind == EventKind.training &&
              (_missingColumn(err) || err.code == '23514' || err.message.contains('kind_check'));
          if (!behind) rethrow;
          await _client.from('calendar_events').insert({
            ...row..remove('training_type')..remove('for_years'),
            'kind': EventKind.event.name,
            'details': [trainingMarker(e), if ((e.details ?? '').trim().isNotEmpty) e.details!.trim()].join('\n'),
          });
        }
      }, 'add the event');

  @override
  Future<List<EventResponse>> myResponses() => _guard(() async {
        final rows = await _client
            .from('event_responses')
            .select('event_id, cadet_id, status, reason, responded_at, attended')
            .eq('cadet_id', _user.id);
        return [for (final r in rows) responseFromRow(r)];
      }, 'load your replies');

  @override
  Future<void> respondToEvent(String eventId, Attendance status, {String? reason}) async {
    try {
      await _client.rpc('respond_to_event', params: {'eid': eventId, 'status': status.name, 'reason': reason});
    } on PostgrestException catch (e) {
      const known = ['closed', 'reason', 'not found', 'does not ask'];
      throw UnitDataFailure(known.any(e.message.contains) ? '${e.message}.' : "Couldn't send your reply. Check your connection and try again.");
    } catch (_) {
      throw const UnitDataFailure("Couldn't send your reply. Check your connection and try again.");
    }
  }

  @override
  Future<List<EventResponse>> eventResponses(String eventId) => _guard(() async {
        final rows = await _client
            .from('event_responses')
            .select('event_id, cadet_id, status, reason, responded_at, attended, profiles!event_responses_cadet_id_fkey(full_name, rank)')
            .eq('event_id', eventId);
        return [for (final r in rows) responseFromRow(r)];
      }, 'load the replies');

  @override
  Future<void> markAttendance(String eventId, String cadetId, bool attended) => _guard(() async {
        final mark = {'attended': attended, 'marked_by': _user.id, 'marked_at': DateTime.now().toUtc().toIso8601String()};
        final updated = await _client
            .from('event_responses')
            .update(mark)
            .eq('event_id', eventId)
            .eq('cadet_id', cadetId)
            .select('cadet_id');
        // Came without replying: record them as coming.
        if (updated.isEmpty) {
          await _client.from('event_responses').insert({'event_id': eventId, 'cadet_id': cadetId, 'status': 'coming', ...mark});
        }
      }, 'mark attendance');

  @override
  Future<List<DiaryEntry>> diary() => _guard(() async {
        final rows = await _client
            .from('diary_entries')
            .select()
            .eq('cadet_id', _user.id)
            .order('happened_on', ascending: false)
            .order('created_at', ascending: false)
            .limit(500);
        return [for (final r in rows) diaryFromRow(r)];
      }, 'load your diary');

  @override
  Future<void> addDiaryEntry(DiaryEntry e) => _guard(() async {
        await _client.from('diary_entries').insert({...diaryToRow(e), 'cadet_id': _user.id});
      }, 'save the session');

  @override
  Future<List<Question>> approvedQuestions() => _guard(() async {
        // Supabase returns at most 1,000 rows per request: read the bank page by page.
        Future<List<Map<String, dynamic>>> all(String columns) async {
          final out = <Map<String, dynamic>>[];
          const page = 1000;
          for (var from = 0;; from += page) {
            final rows = await _client
                .from('questions')
                .select(columns)
                .eq('status', 'approved')
                .order('id')
                .range(from, from + page - 1);
            out.addAll(rows);
            if (rows.length < page) return out;
          }
        }

        List<Map<String, dynamic>> rows;
        try {
          rows = await all('id, unit_id, subject, prompt, options, correct_index, explanation, answer_checked, answer_note, adopted_from');
        } on PostgrestException catch (e) {
          // A database without the newer columns (setup files 13 / 45 not run yet): load the basics.
          if (!_missingColumn(e)) rethrow;
          rows = await all('id, unit_id, subject, prompt, options, correct_index, explanation');
        }
        // A shared question the unit corrected is replaced by its own copy.
        final adopted = {for (final r in rows) if (r['adopted_from'] != null) r['adopted_from']};
        return [for (final r in rows) if (!adopted.contains(r['id'])) questionFromRow(r)];
      }, 'load practice questions');

  @override
  Future<List<ReviewItem>> reviewQueue() => _guard(() async {
        final rows = await _client.rpc('review_queue', params: {'max_rows': 100}) as List;
        return [for (final r in rows) reviewItemFromRow(r as Map<String, dynamic>)];
      }, 'load questions to review');

  @override
  Future<String> approveQuestion(String id, int answer, {String? prompt, List<String>? options}) => _guard(() async {
        final newId = await _client.rpc('adopt_question', params: {
          'qid': id,
          'answer': answer,
          'new_prompt': ?prompt,
          'new_options': ?options,
        });
        return newId as String;
      }, 'save the answer');

  @override
  Future<List<KnowledgeDocument>> documents() => _guard(() async {
        final rows = await _client
            .from('documents')
            .select('id, title, wing, division_level, unit_id, storage_path')
            .order('title');
        return [
          for (final r in rows)
            KnowledgeDocument(
              id: r['id'] as String,
              title: r['title'] as String,
              scope: [
                r['unit_id'] == null ? 'Official syllabus' : 'Unit upload',
                if (r['wing'] != null) (r['wing'] as String)[0].toUpperCase() + (r['wing'] as String).substring(1),
                if (r['division_level'] != null) r['division_level'] == 'junior' ? 'JD/JW' : 'SD/SW',
                (r['storage_path'] as String).split('/').last,
              ].join(' · '),
              status: DocumentStatus.ready,
            ),
        ];
      }, 'load the knowledge base');

  @override
  Future<List<PrecisPassage>> precisPassages() => _guard(() async {
        const pageSize = 1000;
        final out = <PrecisPassage>[];
        for (var from = 0;; from += pageSize) {
          final rows = await _client
              .from('document_chunks')
              .select('id, page, page_end, heading, content, documents(title)')
              .order('id')
              .range(from, from + pageSize - 1);
          for (final r in rows) {
            out.add(PrecisPassage(
              id: (r['id'] as num).toInt(),
              title: (r['documents'] as Map<String, dynamic>?)?['title'] as String? ?? 'Précis',
              heading: r['heading'] as String? ?? '',
              content: r['content'] as String,
              page: (r['page'] as num?)?.toInt(),
              pageEnd: (r['page_end'] as num?)?.toInt(),
            ));
          }
          if (rows.length < pageSize) break;
        }
        return out;
      }, 'download the study material');

  @override
  Future<List<PrecisFigure>> figures() => _guard(() async {
        final out = <PrecisFigure>[];
        const pageSize = 1000;
        for (var from = 0;; from += pageSize) {
          final rows = await _client
              .from('figures')
              .select('id, document_title, chapter_code, page, storage_path, width, height')
              .order('chapter_code')
              .order('page')
              .range(from, from + pageSize - 1);
          for (final r in rows) {
            out.add(PrecisFigure(
              id: r['id'] as String,
              title: r['document_title'] as String,
              chapterCode: r['chapter_code'] as String,
              page: (r['page'] as num?)?.toInt(),
              path: r['storage_path'] as String,
              width: (r['width'] as num?)?.toInt(),
              height: (r['height'] as num?)?.toInt(),
            ));
          }
          if (rows.length < pageSize) break;
        }
        return out;
      }, 'load the figures');

  @override
  Future<Map<String, String>> figureUrls(List<String> paths) => _guard(() async {
        if (paths.isEmpty) return const {};
        final results = await _client.storage.from('precis-figures').createSignedUrlsResult(paths, 60 * 60 * 12);
        // Files not uploaded yet come back as failures and simply show a placeholder.
        return {for (final r in results.whereType<SignedUrlSuccess>()) r.path: r.signedUrl};
      }, 'load the figures');

  @override
  Future<List<TestDefinition>> tests() => _guard(() async {
        const cols = 'id, title, description, duration_minutes, marks_correct, marks_wrong, opens_at, closes_at, '
            'mode, pattern, sheet_code, started_at, upload_minutes, set_seed, is_draft, '
            'test_questions(question_id, position), test_attempts(count)';
        List<Map<String, dynamic>> rows;
        try {
          rows = await _client
              .from('tests')
              .select('$cols, test_rescans(cadet_id, until)')
              .order('created_at', ascending: false)
              .limit(200);
        } on PostgrestException catch (e) {
          // A database without re-scans (setup 66).
          if (e.code != 'PGRST200' && !e.message.contains('test_rescans')) rethrow;
          rows = await _client.from('tests').select(cols).order('created_at', ascending: false).limit(200);
        }
        final mine = await _client.from('test_attempts').select('test_id, score').eq('cadet_id', _user.id);
        final scores = {for (final r in mine) r['test_id'] as String: (r['score'] as num?)?.toDouble() ?? 0};
        DateTime? rescan(Map<String, dynamic> r) {
          for (final x in (r['test_rescans'] as List?) ?? const []) {
            final m = x as Map<String, dynamic>;
            if (m['cadet_id'] == _user.id && m['until'] != null) return _time(m['until']);
          }
          return null;
        }
        return [for (final r in rows) testFromRow(r, myScore: scores[r['id']], rescanUntil: rescan(r))];
      }, 'load tests');

  @override
  Future<List<Question>> testQuestions(String testId) => _guard(() async {
        List<Map<String, dynamic>> rows;
        try {
          rows = await _client
              .from('test_questions')
              .select('position, questions(id, unit_id, subject, prompt, options, correct_index, explanation, answer_checked, answer_note)')
              .eq('test_id', testId)
              .order('position');
        } on PostgrestException catch (e) {
          if (!_missingColumn(e)) rethrow;
          rows = await _client
              .from('test_questions')
              .select('position, questions(id, unit_id, subject, prompt, options, correct_index, explanation)')
              .eq('test_id', testId)
              .order('position');
        }
        return [
          for (final r in rows)
            if (r['questions'] != null) questionFromRow(r['questions'] as Map<String, dynamic>),
        ];
      }, 'load the test');

  @override
  Future<String> createTest(NewTest t) => _guard(() async {
        final row = await _client
            .from('tests')
            .insert({
              'unit_id': _unitId,
              'title': t.title,
              'description': t.description,
              'duration_minutes': t.durationMinutes,
              'marks_correct': t.marking.correct,
              'marks_wrong': t.marking.wrong,
              'opens_at': t.opensAt?.toUtc().toIso8601String(),
              'closes_at': t.closesAt?.toUtc().toIso8601String(),
              'created_by': _user.id,
              'mode': t.mode.name,
              'pattern': t.pattern,
              'sheet_code': t.sheetCode,
              'upload_minutes': t.uploadMinutes,
              'set_seed': t.setSeed,
              'is_draft': t.draft,
            })
            .select('id')
            .single();
        final id = row['id'] as String;
        try {
          await _client.from('test_questions').insert([
            for (var i = 0; i < t.questionIds.length; i++)
              {'test_id': id, 'question_id': t.questionIds[i], 'position': t.numbers?[i] ?? i + 1},
          ]);
        } catch (_) {
          await _client.from('tests').delete().eq('id', id);
          rethrow;
        }
        return id;
      }, 'create the test');

  @override
  Future<void> setTestQuestions(String testId, List<int> numbers, List<String> questionIds) => _guard(() async {
        await _client.rpc('set_test_questions', params: {'tid': testId, 'qids': questionIds, 'positions': numbers});
      }, 'save the draft');

  @override
  Future<void> publishTest(String testId, {DateTime? scheduledFor, String? title}) => _guard(() async {
        await _client.from('tests').update({
          'is_draft': false,
          'opens_at': ?scheduledFor?.toUtc().toIso8601String(),
          'title': ?title,
        }).eq('id', testId);
      }, 'publish the mock');

  @override
  Future<List<CadetRecord>> cadetRecords() => _guard(() async {
        final rows = await _client.from('cadet_records').select().order('regt_no').limit(2000);
        return [for (final r in rows) CadetRecord(id: r['id'] as String, data: r)];
      }, 'load the cadet records');

  @override
  Future<CadetRecord> saveCadetRecord(String? id, Map<String, Object?> changes) => _guard(() async {
        final row = id == null
            ? await _client.from('cadet_records').insert({...changes, 'unit_id': _unitId}).select().single()
            : await _client.from('cadet_records').update(changes).eq('id', id).select().single();
        return CadetRecord(id: row['id'] as String, data: row);
      }, 'save the cadet\'s details');

  @override
  Future<void> deleteCadetRecord(String id) => _guard(() async {
        await _client.from('cadet_records').delete().eq('id', id);
      }, 'remove the cadet');

  @override
  Future<List<CadetRecord>> unitCadetList() => _guard(() async {
        final rows = await _client.rpc('unit_cadet_list') as List;
        return [for (final r in rows) CadetRecord(id: r['id'] as String, data: Map<String, Object?>.from(r as Map))];
      }, 'load the cadet list');

  @override
  Future<Map<String, Mark>> attendanceMarks(String eventId) => _guard(() async {
        final rows = await _client.from('attendance_marks').select('record_id, status').eq('event_id', eventId);
        return {for (final r in rows) r['record_id'] as String: Mark.values.byName(r['status'] as String)};
      }, 'load the attendance');

  @override
  Future<void> saveAttendance(String eventId, Map<String, Mark> marks) => _guard(() async {
        if (marks.isEmpty) return;
        await _client.from('attendance_marks').upsert([
          for (final e in marks.entries) {'event_id': eventId, 'record_id': e.key, 'status': e.value.name},
        ], onConflict: 'event_id,record_id');
      }, 'save the attendance');

  @override
  Future<Map<String, Map<String, Mark>>> allAttendance() => _guard(() async {
        final out = <String, Map<String, Mark>>{};
        const page = 1000;
        for (var from = 0;; from += page) {
          final rows = await _client
              .from('attendance_marks')
              .select('event_id, record_id, status')
              .order('event_id')
              .order('record_id')
              .range(from, from + page - 1);
          for (final r in rows) {
            out.putIfAbsent(r['event_id'] as String, () => {})[r['record_id'] as String] =
                Mark.values.byName(r['status'] as String);
          }
          if (rows.length < page) break;
        }
        return out;
      }, 'load the attendance');

  @override
  Future<List<EventReport>> reports() => _guard(() async {
        final rows = await _client.from('event_reports').select('id, title, data, created_by, updated_at').order('updated_at', ascending: false).limit(200);
        return [
          for (final r in rows)
            EventReport(
              id: r['id'] as String,
              title: r['title'] as String,
              data: ReportData.fromJson(Map<String, dynamic>.from(r['data'] as Map)),
              createdBy: r['created_by'] as String?,
              updatedAt: r['updated_at'] == null ? null : _time(r['updated_at']),
            ),
        ];
      }, 'load the reports');

  @override
  Future<String> saveReport(String? id, String title, ReportData data) => _guard(() async {
        final row = {'title': title, 'data': data.toJson()};
        if (id == null) {
          final r = await _client.from('event_reports').insert(row).select('id').single();
          return r['id'] as String;
        }
        await _client.from('event_reports').update(row).eq('id', id);
        return id;
      }, 'save the report');

  @override
  Future<void> deleteReport(String id) => _guard(() async {
        await _client.from('event_reports').delete().eq('id', id);
      }, 'delete the report');

  @override
  Future<void> uploadUnitFile(String path, Uint8List bytes, String contentType) => _guard(() async {
        await _client.storage
            .from('unit-files')
            .uploadBinary('$_unitId/$path', bytes, fileOptions: FileOptions(contentType: contentType, upsert: true));
      }, 'upload the file');

  @override
  Future<Uint8List?> downloadUnitFile(String path) async {
    try {
      return await _client.storage.from('unit-files').download('$_unitId/$path');
    } catch (_) {
      return null; // not uploaded yet, or offline
    }
  }

  @override
  Future<void> deleteMyAccount() async {
    try {
      await _client.rpc('delete_my_account');
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202' || e.message.contains('delete_my_account')) {
        throw const UnitDataFailure("Deleting accounts isn't switched on yet. Ask your CSUO / SUO to run setup file 58.");
      }
      throw const UnitDataFailure("Couldn't delete your account. Check your connection and try again.");
    } catch (e) {
      if (e is UnitDataFailure) rethrow;
      throw const UnitDataFailure("Couldn't delete your account. Check your connection and try again.");
    }
  }

  @override
  Future<Map<String, dynamic>> polishReport(Map<String, Object?> report) async {
    try {
      final res = await _client.functions.invoke('ustaad', body: {'mode': 'report', 'question': 'event report', 'report': report});
      final data = res.data;
      if (data is Map && data['introduction'] is String) return Map<String, dynamic>.from(data);
      throw const UnitDataFailure("The AI couldn't polish the report just now. Your draft is unchanged.");
    } on FunctionException catch (e) {
      final d = e.details;
      throw UnitDataFailure(d is Map && d['error'] is String ? d['error'] as String : "The AI couldn't polish the report just now. Your draft is unchanged.");
    } on UnitDataFailure {
      rethrow;
    } catch (_) {
      throw const UnitDataFailure("Couldn't reach the AI. Check your connection; your draft is unchanged.");
    }
  }

  @override
  Future<void> deleteUnitFile(String path) => _guard(() async {
        await _client.storage.from('unit-files').remove(['$_unitId/$path']);
      }, 'remove the file');

  static final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  @override
  Future<Map<String, PracticeAnswer>> practiceAnswers() => _guard(() async {
        final out = <String, PracticeAnswer>{};
        const page = 1000;
        for (var from = 0;; from += page) {
          final rows = await _client
              .from('practice_answers')
              .select('question_id, correct, answered_at')
              .eq('cadet_id', _user.id)
              .order('question_id')
              .range(from, from + page - 1);
          for (final r in rows) {
            out[r['question_id'] as String] = PracticeAnswer(r['correct'] as bool, _time(r['answered_at']));
          }
          if (rows.length < page) return out;
        }
      }, 'load your practice progress');

  @override
  Future<void> savePracticeAnswers(Map<String, PracticeAnswer> answers) => _guard(() async {
        final rows = [
          for (final e in answers.entries)
            if (_uuid.hasMatch(e.key))
              {'cadet_id': _user.id, 'question_id': e.key, 'correct': e.value.correct, 'answered_at': e.value.at.toUtc().toIso8601String()},
        ];
        for (var i = 0; i < rows.length; i += 500) {
          await _client.from('practice_answers').upsert(rows.sublist(i, (i + 500).clamp(0, rows.length)), onConflict: 'cadet_id,question_id');
        }
      }, 'save your practice progress');

  @override
  Future<void> deletePracticeAnswers(Iterable<String> questionIds) => _guard(() async {
        final ids = [for (final id in questionIds) if (_uuid.hasMatch(id)) id];
        for (var i = 0; i < ids.length; i += 200) {
          await _client.from('practice_answers').delete().eq('cadet_id', _user.id).inFilter('question_id', ids.sublist(i, (i + 200).clamp(0, ids.length)));
        }
      }, 'reset your practice progress');

  @override
  Future<List<(CalendarEvent, Mark)>> myAttendance() => _guard(() async {
        final rows = await _client.rpc('my_attendance') as List;
        return [
          for (final r in rows)
            (
              CalendarEvent(
                id: r['event_id'] as String,
                title: r['title'] as String,
                kind: EventKind.values.firstWhere((k) => k.name == r['kind'], orElse: () => EventKind.event),
                startsAt: _time(r['starts_at']),
                trainingType: r['training_type'] as String?,
              ),
              Mark.values.byName(r['status'] as String),
            ),
        ];
      }, 'load your attendance');

  @override
  Future<void> askQuery(String token, {required String subject, required String body, required QueryCategory category, required bool toAllSeniors}) =>
      _rpcGuard(() => _client.rpc('ask_query', params: {
            'token': token,
            'subject': subject,
            'body': body,
            'category': category.name,
            'audience': toAllSeniors ? 'seniors' : 'command',
          }), 'send your query');

  @override
  Future<List<AnonQuery>> myQueries(List<String> tokens) async {
    if (tokens.isEmpty) return const [];
    return _guard(() async {
      final rows = await _client.rpc('my_queries', params: {'tokens': tokens}) as List;
      return [for (final r in rows) anonQueryFromRow(r as Map<String, dynamic>)];
    }, 'load your queries');
  }

  @override
  Future<List<AnonQuery>> queryInbox() => _guard(() async {
        final rows = await _client
            .from('queries')
            .select('id, subject, category, audience, status, created_at, updated_at, '
                'query_messages(id, from_senior, senior_label, body, created_at)')
            .order('updated_at', ascending: false)
            .limit(200);
        return [for (final r in rows) anonQueryFromRow(r)];
      }, 'load the queries');

  @override
  Future<void> replyToQuery(String queryId, String body, {String? token}) =>
      _rpcGuard(() => _client.rpc('add_query_message', params: {'qid': queryId, 'body': body, 'token': token}), 'send the reply');

  @override
  Future<void> setQueryStatus(String queryId, QueryStatus status, {String? token}) =>
      _rpcGuard(() => _client.rpc('set_query_status', params: {'qid': queryId, 'new_status': status.name, 'token': token}),
          'update the query');

  /// RPCs raise messages written for people (limits, closed queries): pass them on.
  Future<void> _rpcGuard(Future<dynamic> Function() run, String doing) async {
    try {
      await run();
    } on PostgrestException catch (e) {
      const known = ['You can send up to', 'This query is closed', 'Give your query', 'Write a little more', 'Write a reply', 'Join your unit'];
      if (known.any(e.message.startsWith)) throw UnitDataFailure(e.message);
      throw UnitDataFailure("Couldn't $doing. Check your connection and try again.");
    } catch (e) {
      if (e is UnitDataFailure) rethrow;
      throw UnitDataFailure("Couldn't $doing. Check your connection and try again.");
    }
  }

  @override
  Future<Question> addUnitQuestion(Question q) => _guard(() async {
        final row = await _client
            .from('questions')
            .insert({
              'unit_id': _unitId,
              'subject': q.subject,
              'wing': _user.wing?.name,
              'prompt': q.prompt,
              'options': q.options,
              'correct_index': q.correctIndex,
              'explanation': q.explanation,
              'status': 'approved',
            })
            .select('id, subject, prompt, options, correct_index, explanation')
            .single();
        return questionFromRow(row);
      }, 'save the question');

  @override
  Future<void> deleteTest(String testId) => _guard(() async {
        await _client.from('tests').delete().eq('id', testId);
      }, 'delete the test');

  @override
  Future<double> submitAttempt(String testId, Map<String, int> answers,
      {int focusLost = 0,
      int wentOnline = 0,
      int awaySeconds = 0,
      String? sheetPath,
      String? setLabel,
      int scanFlags = 0,
      int corrected = 0}) async {
    final params = {
      'tid': testId,
      'answers': answers,
      'focus_lost': focusLost,
      'sheet_path': ?sheetPath,
      'set_label': ?setLabel,
      'scan_flags': scanFlags,
      'corrected': corrected,
    };
    // Newest first; a database without setup 65 (time away) or 64 (going
    // online) gets the answers without those counts rather than no answers.
    final tries = [
      {...params, if (wentOnline > 0) 'went_online': wentOnline, if (awaySeconds > 0) 'away_seconds': awaySeconds},
      if (awaySeconds > 0) {...params, if (wentOnline > 0) 'went_online': wentOnline},
      if (wentOnline > 0) params,
    ];
    try {
      dynamic score;
      for (var i = 0;; i++) {
        try {
          score = await _client.rpc('submit_attempt', params: tries[i]);
          break;
        } on PostgrestException catch (e) {
          final unknownParam = e.code == 'PGRST202' || e.message.contains('went_online') || e.message.contains('away_seconds');
          if (!unknownParam || i == tries.length - 1) rethrow;
        }
      }
      return (score as num).toDouble();
    } on PostgrestException catch (e) {
      // The function's own messages are written for cadets.
      const known = ['already taken', 'has closed', 'not opened', 'not found', 'not started', 'not yours'];
      throw UnitDataFailure(known.any(e.message.contains)
          ? '${e.message}.'
          : "Couldn't submit your answers. Check your connection and try again; your answers are kept.");
    } catch (_) {
      throw const UnitDataFailure(
          "Couldn't submit your answers. Check your connection and try again; your answers are kept.");
    }
  }

  @override
  Future<DateTime?> extendTest(String testId, {int paperMinutes = 0, int uploadMinutes = 0}) async {
    try {
      final until = await _client.rpc('extend_test',
          params: {'tid': testId, 'paper_minutes': paperMinutes, 'upload_minutes': uploadMinutes});
      return until == null ? null : _time(until);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202' || e.message.contains('extend_test')) {
        throw const UnitDataFailure('Extra time needs setup file 67 run on the database first.');
      }
      const known = ['Only seniors', 'Start the exam first', 'Choose how many', 'more than 10 hours'];
      throw UnitDataFailure(known.any(e.message.contains) ? e.message : "Couldn't give extra time. Try again.");
    } catch (e) {
      if (e is UnitDataFailure) rethrow;
      throw const UnitDataFailure("Couldn't give extra time. Check your connection and try again.");
    }
  }

  @override
  Future<DateTime> allowRescan(String testId, String cadetId, {int minutes = 30}) async {
    try {
      final until = await _client.rpc('allow_rescan', params: {'tid': testId, 'cadet': cadetId, 'minutes': minutes});
      return _time(until);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202' || e.message.contains('allow_rescan')) {
        throw const UnitDataFailure('Re-scans need setup file 66 run on the database first.');
      }
      throw UnitDataFailure(e.message.contains('Only seniors') ? 'Only seniors or the ANO can allow a re-scan.' : "Couldn't allow the re-scan. Try again.");
    } catch (e) {
      if (e is UnitDataFailure) rethrow;
      throw const UnitDataFailure("Couldn't allow the re-scan. Check your connection and try again.");
    }
  }

  @override
  Future<TestDefinition> startTest(TestDefinition test) => _guard(() async {
        final now = DateTime.now().toUtc();
        final closes = now.add(Duration(minutes: test.durationMinutes + test.uploadMinutes));
        final rows = await _client
            .from('tests')
            .update({
              'started_at': now.toIso8601String(),
              'opens_at': now.toIso8601String(),
              'closes_at': closes.toIso8601String(),
            })
            .eq('id', test.id)
            .select('id');
        if (rows.isEmpty) throw const UnitDataFailure('Only senior cadets or the ANO can start the exam.');
        return test.copyWith(startedAt: now.toLocal(), opensAt: now.toLocal(), closesAt: closes.toLocal());
      }, 'start the exam');

  @override
  Future<String> uploadSheet(String testId, Uint8List jpeg) => _guard(() async {
        final path = '$_unitId/$testId/${_user.id}.jpg';
        await _client.storage
            .from('omr-sheets')
            .uploadBinary(path, jpeg, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
        return path;
      }, 'upload your sheet photo');

  @override
  Future<String?> sheetUrl(String path) => _guard(() async {
        return _client.storage.from('omr-sheets').createSignedUrl(path, 60 * 30);
      }, 'open the sheet photo');

  @override
  Future<List<AttemptHistory>> attemptHistory({bool wholeUnit = false}) => _guard(() async {
        var query = _client.from('test_attempts').select(
            'test_id, cadet_id, score, submitted_at, profiles(full_name, rank), '
            'tests(title, marks_correct, marks_wrong, pattern), '
            'attempt_answers(chosen_index, questions(id, subject, prompt, options, correct_index, explanation))');
        if (!wholeUnit) query = query.eq('cadet_id', _user.id);
        final rows = await query.order('submitted_at').limit(wholeUnit ? 1500 : 300);
        return [for (final r in rows) historyFromRow(r)];
      }, 'load progress');

  @override
  Future<Map<String, int?>> myAnswers(String testId) => _guard(() async {
        final rows = await _client
            .from('test_attempts')
            .select('attempt_answers(question_id, chosen_index)')
            .eq('test_id', testId)
            .eq('cadet_id', _user.id);
        if (rows.isEmpty) return const {};
        return answersFromRows(rows.first['attempt_answers'] as List? ?? const []);
      }, 'load your answers');

  @override
  Future<List<AttemptRecord>> testAttempts(String testId) => _guard(() async {
        const cols = 'cadet_id, score, submitted_at, focus_lost_count, sheet_path, set_label, scan_flags, corrected, '
            'profiles(full_name, rank), attempt_answers(question_id, chosen_index)';
        List<Map<String, dynamic>> rows;
        try {
          rows = await _client.from('test_attempts').select('$cols, went_online_count, away_seconds').eq('test_id', testId);
        } on PostgrestException catch (e) {
          // A database without the secure-exam updates (setups 64 and 65).
          if (!_missingColumn(e)) rethrow;
          try {
            rows = await _client.from('test_attempts').select('$cols, went_online_count').eq('test_id', testId);
          } on PostgrestException catch (e2) {
            if (!_missingColumn(e2)) rethrow;
            rows = await _client.from('test_attempts').select(cols).eq('test_id', testId);
          }
        }
        return [for (final r in rows) attemptFromRow(r)];
      }, 'load the results');

  @override
  Future<List<ScoreRow>> unitScores() => _guard(() async {
        final rows = await _client.from('test_attempts').select('test_id, cadet_id, score').limit(5000);
        return [
          for (final r in rows)
            ScoreRow(
              testId: r['test_id'] as String,
              cadetId: r['cadet_id'] as String,
              score: (r['score'] as num?)?.toDouble() ?? 0,
            ),
        ];
      }, 'load scores');

  @override
  Future<List<AppUser>> members() => _guard(() async {
        final rows = await _client
            .from('profiles')
            .select('id, full_name, role, rank, appointment, regimental_no, wing, division, training_year, unit_id')
            .eq('unit_id', _unitId)
            .order('full_name');
        return [for (final r in rows) appUserFromRow(r)];
      }, 'load the roster');

  @override
  Future<void> updateMember(String id, {required AppRole role, String? rank, Appointment? appointment}) => _guard(() async {
        final rows = await _client
            .from('profiles')
            .update({'role': roleToDb(role), 'rank': rank, 'appointment': role == AppRole.seniorCadet ? appointment?.name : null})
            .eq('id', id)
            .select('id');
        // Row-level security turns a forbidden update into "no rows changed".
        if (rows.isEmpty) throw const UnitDataFailure('Only the ANO, CSUO or SUO can change roles and appointments.');
      }, 'update the cadet');

  @override
  Future<void> unlinkRosterName(String memberId) => _guard(() async {
        final rows = await _client.from('profiles').update({'roster_id': null}).eq('id', memberId).select('id');
        if (rows.isEmpty) throw const UnitDataFailure('Only the ANO, CSUO or SUO can unlink a name.');
      }, 'unlink the name');

  @override
  Future<void> addRosterName({required String fullName, required Division division, required int trainingYear}) =>
      _guard(() async {
        try {
          await _client.from('unit_roster').insert({
            'unit_id': _unitId,
            'full_name': fullName.trim(),
            'division': division.name,
            'training_year': trainingYear,
          });
        } on PostgrestException catch (e) {
          if (e.code == '23505') throw const UnitDataFailure('That name is already on the nominal roll.');
          if (e.code == '42P01' || e.message.contains('unit_roster')) {
            throw const UnitDataFailure('The sign-up nominal roll is not set up yet. Run setup file 59.');
          }
          rethrow;
        }
      }, 'add the name');

  @override
  Future<UstaadReply> askUstaad(String question,
      {List<int> chunkIds = const [], List<String> facts = const [], String mode = 'simple'}) async {
    try {
      final res = await _client.functions.invoke('ustaad', body: {
        'question': question,
        'mode': mode,
        if (chunkIds.isNotEmpty) 'chunk_ids': chunkIds.take(8).toList(),
        if (facts.isNotEmpty) 'facts': facts.take(2).toList(),
      });
      return UstaadReply.fromJson(Map<String, dynamic>.from(res.data as Map));
    } on FunctionException catch (e) {
      throw UnitDataFailure(ustaadErrorMessage(e.status, e.details));
    } catch (_) {
      throw const UnitDataFailure("Couldn't reach Ustaad. Check your connection and try again.");
    }
  }
}

// ---------------------------------------------------------------------------
// Row mapping (pure, unit-tested)
// ---------------------------------------------------------------------------

DateTime _time(Object? v) => DateTime.parse(v as String).toLocal();

Announcement announcementFromRow(Map<String, dynamic> r) {
  final author = r['author'] as Map<String, dynamic>?;
  final name = author == null
      ? 'Unit'
      : [if (author['rank'] != null) author['rank'], author['full_name']].join(' ');
  return Announcement(
    id: r['id'] as String,
    title: r['title'] as String,
    body: r['body'] as String,
    author: name,
    createdAt: _time(r['created_at']),
    pinned: r['pinned'] as bool? ?? false,
  );
}

EventResponse responseFromRow(Map<String, dynamic> r) {
  final p = (r['profiles'] ?? r['profiles!event_responses_cadet_id_fkey']) as Map<String, dynamic>?;
  return EventResponse(
    eventId: r['event_id'] as String,
    cadetId: r['cadet_id'] as String,
    cadetName: p == null ? '' : [if (p['rank'] != null) p['rank'], p['full_name']].join(' '),
    status: r['status'] == 'absent' ? Attendance.absent : Attendance.coming,
    reason: r['reason'] as String?,
    respondedAt: r['responded_at'] == null ? null : _time(r['responded_at']),
    attended: r['attended'] as bool?,
  );
}

CalendarEvent eventFromRow(Map<String, dynamic> r) {
  final marker = parseTrainingMarker(r['details'] as String?);
  final kind = EventKind.values.firstWhere((k) => k.name == r['kind'], orElse: () => EventKind.event);
  return CalendarEvent(
    id: r['id'] as String,
    title: r['title'] as String,
    kind: marker != null && kind == EventKind.event ? EventKind.training : kind,
    startsAt: _time(r['starts_at']),
    endsAt: r['ends_at'] == null ? null : _time(r['ends_at']),
    location: r['location'] as String?,
    details: marker != null ? marker.rest : r['details'] as String?,
    needsResponse: r['needs_response'] as bool? ?? false,
    respondBy: r['respond_by'] == null ? null : _time(r['respond_by']),
    trainingType: r['training_type'] as String? ?? marker?.type,
    forYears: (r['for_years'] as List?)?.map((y) => (y as num).toInt()).toList() ?? marker?.years,
    createdBy: r['created_by'] as String?,
  );
}

/// "[training: IDSSC training | years: 2,3]": how a training session is kept
/// in an event's details when the database has no training columns yet.
String trainingMarker(CalendarEvent e) =>
    '[training: ${e.trainingType ?? e.title} | years: ${e.forAllYears ? 'all' : e.forYears!.join(',')}]';

({String type, List<int>? years, String? rest})? parseTrainingMarker(String? details) {
  if (details == null) return null;
  final m = RegExp(r'^\[training: (.+?) \| years: ([^\]]+)\]\n?').firstMatch(details);
  if (m == null) return null;
  final ys = m[2]!.trim() == 'all' ? null : [for (final y in m[2]!.split(',')) ?int.tryParse(y.trim())];
  final rest = details.substring(m.end).trim();
  return (type: m[1]!.trim(), years: ys, rest: rest.isEmpty ? null : rest);
}

const _sessionDb = {
  SessionType.drill: 'drill',
  SessionType.shooting: 'shooting',
  SessionType.pt: 'pt',
  SessionType.mapReading: 'map_reading',
  SessionType.obstacle: 'obstacle',
  SessionType.cultural: 'cultural',
  SessionType.sscd: 'sscd',
  SessionType.ceremonial: 'ceremonial',
  SessionType.other: 'other',
};

Map<String, dynamic> diaryToRow(DiaryEntry e) {
  final s = e.shooting;
  final d = e.date;
  return {
    'session_type': _sessionDb[e.type],
    'happened_on': '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
    'duration_minutes': e.durationMinutes,
    'went_well': e.wentWell,
    'to_improve': e.toImprove,
    'instructor_notes': e.instructorNotes,
    'mood': e.mood,
    'fatigue': e.fatigue,
    'sleep_hours': e.sleepHours,
    'visibility': e.sharedWithUnit ? 'shared_with_unit' : 'private',
    'metrics': s == null
        ? <String, dynamic>{}
        : {
            'rifle': s.rifle,
            'position': s.position.name,
            'distance_m': s.distanceMetres,
            'rounds': s.rounds,
            if (s.score != null) 'score': s.score,
            if (s.groupMm != null) 'group_mm': s.groupMm,
          },
  };
}

DiaryEntry diaryFromRow(Map<String, dynamic> r) {
  final type = _sessionDb.entries.firstWhere((e) => e.value == r['session_type'],
      orElse: () => const MapEntry(SessionType.other, 'other')).key;
  final m = Map<String, dynamic>.from(r['metrics'] as Map? ?? const {});
  final shooting = type == SessionType.shooting && m.isNotEmpty
      ? ShootingMetrics(
          rifle: m['rifle'] as String? ?? 'Rifle',
          position: ShootingPosition.values.firstWhere((p) => p.name == m['position'],
              orElse: () => ShootingPosition.prone),
          distanceMetres: (m['distance_m'] as num?)?.toInt() ?? 0,
          rounds: (m['rounds'] as num?)?.toInt() ?? 0,
          score: (m['score'] as num?)?.toInt(),
          groupMm: (m['group_mm'] as num?)?.toDouble(),
        )
      : null;
  return DiaryEntry(
    id: r['id'] as String,
    type: type,
    date: DateTime.parse(r['happened_on'] as String),
    durationMinutes: (r['duration_minutes'] as num?)?.toInt(),
    wentWell: r['went_well'] as String?,
    toImprove: r['to_improve'] as String?,
    instructorNotes: r['instructor_notes'] as String?,
    mood: (r['mood'] as num?)?.toInt(),
    fatigue: (r['fatigue'] as num?)?.toInt(),
    sleepHours: (r['sleep_hours'] as num?)?.toDouble(),
    shooting: shooting,
    sharedWithUnit: r['visibility'] == 'shared_with_unit',
  );
}

Question questionFromRow(Map<String, dynamic> r) => Question(
      id: r['id'] as String,
      subject: _subjectLabel(r['subject'] as String?, r['explanation'] as String?),
      prompt: r['prompt'] as String,
      options: [for (final o in r['options'] as List) o as String],
      correctIndex: (r['correct_index'] as num).toInt(),
      explanation: null,
      checked: r['answer_checked'] != false,
      shared: r.containsKey('unit_id') && r['unit_id'] == null,
      answerNote: r['answer_note'] as String?,
      source: r['subject'] as String?,
    );

ReviewItem reviewItemFromRow(Map<String, dynamic> r) => ReviewItem(
      id: r['id'] as String,
      prompt: r['prompt'] as String,
      options: [for (final o in r['options'] as List) o as String],
      source: [r['subject'], r['explanation']].whereType<String>().join(' · '),
      page: (r['source_page'] as num?)?.toInt(),
      suggested: (r['correct_index'] as num?)?.toInt(),
      note: r['answer_note'] as String?,
    );

TestDefinition testFromRow(Map<String, dynamic> r, {double? myScore, DateTime? rescanUntil}) {
  final tq = [for (final q in r['test_questions'] as List? ?? const []) q as Map<String, dynamic>]
    ..sort((a, b) => ((a['position'] as num?) ?? 0).compareTo((b['position'] as num?) ?? 0));
  final counts = r['test_attempts'] as List?;
  return TestDefinition(
    id: r['id'] as String,
    title: r['title'] as String,
    isDraft: r['is_draft'] == true,
    mode: r['mode'] == 'omr' ? TestMode.omr : TestMode.app,
    pattern: r['pattern'] as String?,
    sheetCode: (r['sheet_code'] as num?)?.toInt(),
    startedAt: r['started_at'] == null ? null : _time(r['started_at']),
    uploadMinutes: (r['upload_minutes'] as num?)?.toInt() ?? 20,
    setSeed: (r['set_seed'] as num?)?.toInt() ?? 0,
    numbers: [for (final q in tq) ((q['position'] as num?) ?? 0).toInt()],
    description: r['description'] as String?,
    durationMinutes: (r['duration_minutes'] as num).toInt(),
    marking: MarkingScheme(
      correct: (r['marks_correct'] as num?)?.toDouble() ?? 2,
      wrong: (r['marks_wrong'] as num?)?.toDouble() ?? 0,
    ),
    questionIds: [for (final q in tq) q['question_id'] as String],
    rescanUntil: rescanUntil,
    opensAt: r['opens_at'] == null ? null : _time(r['opens_at']),
    closesAt: r['closes_at'] == null ? null : _time(r['closes_at']),
    myScore: myScore,
    attemptCount: counts == null || counts.isEmpty ? 0 : ((counts.first as Map)['count'] as num?)?.toInt() ?? 0,
  );
}

AttemptHistory historyFromRow(Map<String, dynamic> r) {
  final t = r['tests'] as Map<String, dynamic>? ?? const {};
  final p = r['profiles'] as Map<String, dynamic>?;
  return AttemptHistory(
    testId: r['test_id'] as String,
    testTitle: t['title'] as String? ?? 'Test',
    cadetId: r['cadet_id'] as String,
    cadetName: p == null ? 'Cadet' : [if (p['rank'] != null) p['rank'], p['full_name']].join(' '),
    score: (r['score'] as num?)?.toDouble() ?? 0,
    submittedAt: r['submitted_at'] == null ? null : _time(r['submitted_at']),
    pattern: t['pattern'] as String?,
    marking: MarkingScheme(
      correct: (t['marks_correct'] as num?)?.toDouble() ?? 2,
      wrong: (t['marks_wrong'] as num?)?.toDouble() ?? 0,
    ),
    answers: [
      for (final a in r['attempt_answers'] as List? ?? const [])
        if ((a as Map)['questions'] != null && (a['questions'] as Map)['correct_index'] != null)
          AnsweredQuestion(questionFromRow(Map<String, dynamic>.from(a['questions'] as Map)), (a['chosen_index'] as num?)?.toInt()),
    ],
  );
}

Map<String, int?> answersFromRows(List rows) => {
      for (final a in rows) (a as Map)['question_id'] as String: (a['chosen_index'] as num?)?.toInt(),
    };

AttemptRecord attemptFromRow(Map<String, dynamic> r) {
  final p = r['profiles'] as Map<String, dynamic>?;
  return AttemptRecord(
    cadetId: r['cadet_id'] as String,
    cadetName: p == null ? 'Cadet' : [if (p['rank'] != null) p['rank'], p['full_name']].join(' '),
    score: (r['score'] as num?)?.toDouble() ?? 0,
    submittedAt: r['submitted_at'] == null ? null : _time(r['submitted_at']),
    focusLost: (r['focus_lost_count'] as num?)?.toInt() ?? 0,
    wentOnline: (r['went_online_count'] as num?)?.toInt() ?? 0,
    awaySeconds: (r['away_seconds'] as num?)?.toInt() ?? 0,
    sheetPath: r['sheet_path'] as String?,
    setLabel: r['set_label'] as String?,
    scanFlags: (r['scan_flags'] as num?)?.toInt() ?? 0,
    corrected: (r['corrected'] as num?)?.toInt() ?? 0,
    answers: answersFromRows(r['attempt_answers'] as List? ?? const []),
  );
}

/// Précis questions store their chapter in `explanation` ("AF I · Q3"); show the chapter as the subject.
String _subjectLabel(String? subject, String? explanation) {
  final chapter = explanation?.split(' · Q').first;
  return chapter != null && chapter != explanation ? chapter : (subject ?? 'General');
}

/// What to tell the cadet when the Ustaad function call fails.
String ustaadErrorMessage(int status, Object? details) {
  if (details is Map && details['error'] is String) return details['error'] as String;
  if (status == 404) return "Ustaad isn't switched on for your unit yet. Ask whoever set up Phoenix for your unit to switch it on.";
  if (status == 401) return 'Your session has expired. Sign out and sign in again.';
  return "Ustaad couldn't answer just now. Try again in a moment.";
}

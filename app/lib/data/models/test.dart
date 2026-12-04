class Question {
  const Question({
    required this.id,
    required this.subject,
    required this.prompt,
    required this.options,
    required this.correctIndex,
    this.explanation,
    this.checked = true,
    this.shared = false,
    this.answerNote,
    this.source,
  }) : assert(correctIndex >= 0);

  final String id;
  final String subject;
  final String prompt;
  final List<String> options;
  final int correctIndex;
  final String? explanation;

  /// False while the answer is the AI's and no senior has confirmed it.
  final bool checked;

  /// A précis question shared by all units (corrections make a unit copy).
  final bool shared;

  /// How the answer was set, e.g. "AI · both models agree".
  final String? answerNote;

  /// Where it came from, e.g. "B Cert Paper 2026 · KAR & GOA" or "MCQ Bank · Common Subject".
  final String? source;
}

/// How a test is marked. Negative marking is stored as a positive number
/// that is subtracted for each wrong answer.
class MarkingScheme {
  const MarkingScheme({this.correct = 2, this.wrong = 0});

  final double correct;
  final double wrong;
}

/// The shape of an official paper.
class ExamBlueprint {
  const ExamBlueprint({
    required this.name,
    required this.questionCount,
    required this.totalMarks,
    required this.durationMinutes,
    required this.source,
  });

  final String name;
  final int questionCount;
  final int totalMarks;
  final int durationMinutes;

  /// Where the numbers come from, shown to cadets so they can check them.
  final String source;
}

/// B Certificate written paper, as published for 2026-27. Re-check against
/// the current SNCCO before every exam season.
const bCertificateBlueprint = ExamBlueprint(
  name: 'B Certificate written',
  questionCount: 175,
  totalMarks: 350,
  durationMinutes: 150,
  source: 'SNCCO 2026 (as reported for 2026-27; verify with your unit)',
);

class TestDefinition {
  const TestDefinition({
    required this.id,
    required this.title,
    required this.durationMinutes,
    required this.marking,
    required this.questionIds,
    this.opensAt,
    this.closesAt,
    this.description,
    this.myScore,
    this.attemptCount = 0,
    this.mode = TestMode.app,
    this.pattern,
    this.sheetCode,
    this.startedAt,
    this.uploadMinutes = 20,
    this.setSeed = 0,
    this.numbers = const [],
    this.isDraft = false,
    this.rescanUntil,
  });

  /// A senior allowed the signed-in cadet to scan their OMR sheet again, until then.
  final DateTime? rescanUntil;

  /// Sheets can be uploaded until then: the window, or a re-scan allowed later.
  DateTime? get uploadEndsAt {
    final r = rescanUntil, c = closesAt;
    if (r == null) return c;
    if (c == null) return null;
    return r.isAfter(c) ? r : c;
  }

  final String id;

  /// Generated but not yet checked and published: only admins see it.
  final bool isDraft;
  final String title;
  final int durationMinutes;
  final MarkingScheme marking;
  final List<String> questionIds;

  /// OMR mock or a test taken in the app.
  final TestMode mode;

  /// 'bcert' or 'ccert' for an OMR mock.
  final String? pattern;
  final int? sheetCode;

  /// When the ANO started the OMR mock; null until then.
  final DateTime? startedAt;

  /// Minutes after the paper ends for cadets to scan their sheets.
  final int uploadMinutes;

  /// Seed for the Set A2 question order.
  final int setSeed;

  /// Sheet number of each question (same order as [questionIds]), for OMR mocks.
  final List<int> numbers;

  bool get isOmr => mode == TestMode.omr;

  /// When the paper ends and scanning starts (OMR mocks).
  DateTime? get paperEndsAt => startedAt?.add(Duration(minutes: durationMinutes));
  final DateTime? opensAt;
  final DateTime? closesAt;
  final String? description;

  /// The signed-in cadet's score, once they have taken the test.
  final double? myScore;

  /// Attempts the signed-in member can see: their own, or the whole unit's for admins.
  final int attemptCount;

  bool get attempted => myScore != null;
  double get maxScore => questionIds.length * marking.correct;

  bool hasOpened(DateTime now) => opensAt == null || !opensAt!.isAfter(now);
  bool hasClosed(DateTime now) => closesAt != null && !closesAt!.isAfter(now);
  bool isOpen(DateTime now) => hasOpened(now) && !hasClosed(now);

  TestDefinition withMyScore(double score) => copyWith(myScore: score, attemptCount: attemptCount + 1);

  TestDefinition copyWith({
    double? myScore,
    int? attemptCount,
    DateTime? startedAt,
    DateTime? opensAt,
    DateTime? closesAt,
    bool? isDraft,
    List<String>? questionIds,
    List<int>? numbers,
    String? title,
    DateTime? rescanUntil,
  }) =>
      TestDefinition(
        id: id,
        title: title ?? this.title,
        isDraft: isDraft ?? this.isDraft,
        durationMinutes: durationMinutes,
        marking: marking,
        questionIds: questionIds ?? this.questionIds,
        opensAt: opensAt ?? this.opensAt,
        closesAt: closesAt ?? this.closesAt,
        description: description,
        myScore: myScore ?? this.myScore,
        attemptCount: attemptCount ?? this.attemptCount,
        mode: mode,
        pattern: pattern,
        sheetCode: sheetCode,
        startedAt: startedAt ?? this.startedAt,
        uploadMinutes: uploadMinutes,
        setSeed: setSeed,
        numbers: numbers ?? this.numbers,
        rescanUntil: rescanUntil ?? this.rescanUntil,
      );
}

enum TestMode { app, omr }

/// What an admin fills in to host a test.
class NewTest {
  const NewTest({
    required this.title,
    required this.durationMinutes,
    required this.marking,
    required this.questionIds,
    this.description,
    this.opensAt,
    this.closesAt,
    this.mode = TestMode.app,
    this.pattern,
    this.sheetCode,
    this.uploadMinutes = 20,
    this.setSeed = 0,
    this.numbers,
    this.draft = false,
  });

  /// Save as a draft for checking before cadets see it.
  final bool draft;
  final TestMode mode;
  final String? pattern;
  final int? sheetCode;
  final int uploadMinutes;
  final int setSeed;

  /// Sheet number per question for an OMR mock; positions 1..n otherwise.
  final List<int>? numbers;

  final String title;
  final String? description;
  final int durationMinutes;
  final MarkingScheme marking;
  final List<String> questionIds;
  final DateTime? opensAt;
  final DateTime? closesAt;
}

/// One cadet's submitted attempt, as the ANO sees it.
class AttemptRecord {
  const AttemptRecord({
    required this.cadetId,
    required this.cadetName,
    required this.score,
    required this.answers,
    this.submittedAt,
    this.focusLost = 0,
    this.wentOnline = 0,
    this.awaySeconds = 0,
    this.sheetPath,
    this.setLabel,
    this.scanFlags = 0,
    this.corrected = 0,
  });

  /// The photographed OMR sheet, for OMR mocks.
  final String? sheetPath;
  final String? setLabel;

  /// Marks the scanner asked the cadet to check, and how many they changed.
  final int scanFlags;
  final int corrected;

  final String cadetId;
  final String cadetName;
  final double score;

  /// Question id -> chosen option (null when skipped).
  final Map<String, int?> answers;
  final DateTime? submittedAt;

  /// Times the cadet left the app during the test.
  final int focusLost;

  /// Times the phone went online during a secure exam (Android app).
  final int wentOnline;

  /// How long the paper was hidden because the cadet was away from it.
  final int awaySeconds;
}

/// A score with the test it belongs to, for unit-wide averages.
class ScoreRow {
  const ScoreRow({required this.testId, required this.cadetId, required this.score});

  final String testId;
  final String cadetId;
  final double score;
}

class SubjectScore {
  const SubjectScore({required this.subject, required this.correct, required this.total});

  final String subject;
  final int correct;
  final int total;

  double get accuracy => total == 0 ? 0 : correct / total;
}

class TestResult {
  const TestResult({
    required this.score,
    required this.maxScore,
    required this.correct,
    required this.wrong,
    required this.skipped,
    required this.bySubject,
  });

  final double score;
  final double maxScore;
  final int correct;
  final int wrong;
  final int skipped;
  final List<SubjectScore> bySubject;

  double get percentage => maxScore == 0 ? 0 : score / maxScore * 100;

  /// Subjects below 60% accuracy, weakest first.
  List<SubjectScore> get weakSubjects =>
      bySubject.where((s) => s.accuracy < 0.6).toList()
        ..sort((a, b) => a.accuracy.compareTo(b.accuracy));
}

/// Marks a set of answers. [answers] maps question id to the chosen option;
/// a missing entry means the question was skipped.
TestResult scoreTest({
  required List<Question> questions,
  required Map<String, int> answers,
  required MarkingScheme marking,
}) {
  var correct = 0;
  var wrong = 0;
  var skipped = 0;
  final perSubject = <String, (int correct, int total)>{};

  for (final q in questions) {
    final chosen = answers[q.id];
    final (c, t) = perSubject[q.subject] ?? (0, 0);
    if (chosen == null) {
      skipped++;
      perSubject[q.subject] = (c, t + 1);
    } else if (chosen == q.correctIndex) {
      correct++;
      perSubject[q.subject] = (c + 1, t + 1);
    } else {
      wrong++;
      perSubject[q.subject] = (c, t + 1);
    }
  }

  return TestResult(
    score: correct * marking.correct - wrong * marking.wrong,
    maxScore: questions.length * marking.correct,
    correct: correct,
    wrong: wrong,
    skipped: skipped,
    bySubject: [
      for (final e in perSubject.entries)
        SubjectScore(subject: e.key, correct: e.value.$1, total: e.value.$2),
    ],
  );
}

/// A précis question waiting for the ANO to set its answer and approve it.
class ReviewItem {
  const ReviewItem({
    required this.id,
    required this.prompt,
    required this.options,
    required this.source,
    this.page,
    this.suggested,
    this.note,
  });

  final String id;
  final String prompt;
  final List<String> options;

  /// The AI's answer, if it set one.
  final int? suggested;
  final String? note;

  /// Where it comes from, e.g. "Special Subject (Army) JD/JW (2025) · AF I · Q3".
  final String source;
  final int? page;
}

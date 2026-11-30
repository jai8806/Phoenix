import '../data/exam/insights.dart';
import '../data/models/test.dart';
import 'subject_map.dart';

/// What a practice run covers: a subject, a précis chapter, or one of the
/// "more topics" (drones, cyber security…). Encoded in the route as
/// `subject:Map Reading`, `chapter:MR II`, `topic:Drones`.
class PracticeScope {
  const PracticeScope._(this.kind, this.name);

  factory PracticeScope.parse(String key) {
    final i = key.indexOf(':');
    return i < 0 ? PracticeScope._('subject', key) : PracticeScope._(key.substring(0, i), key.substring(i + 1));
  }

  const PracticeScope.subject(String name) : this._('subject', name);
  const PracticeScope.chapter(String code) : this._('chapter', code);
  const PracticeScope.topic(String name) : this._('topic', name);

  final String kind, name;
  String get key => '$kind:$name';

  bool includes(Question q, ExamInsights insights) => switch (kind) {
        'chapter' => q.subject == name,
        'topic' => moreTopicForLabel(q.subject) == name,
        _ => () {
            for (final s in insights.subjects) {
              if (s.name == name) return inSubject(q.subject, s);
            }
            return subjectForLabel(q.subject) == name;
          }(),
      };
}

/// Every question in [scope], in a fixed mixed order (so sources interleave
/// and the order is the same each time the cadet comes back).
List<Question> practicePool(PracticeScope scope, List<Question> bank, ExamInsights insights) =>
    [for (final q in bank) if (scope.includes(q, insights)) q]..sort((a, b) => _mix(a.id).compareTo(_mix(b.id)));

int _mix(String id) {
  var h = 0x811c9dc5;
  for (final c in id.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  return h;
}

/// How far a cadet has got through a set of questions.
class PracticeStats {
  const PracticeStats({required this.total, required this.done, required this.right});

  factory PracticeStats.of(List<Question> pool, Map<String, bool> progress) {
    var done = 0, right = 0;
    for (final q in pool) {
      final r = progress[q.id];
      if (r == null) continue;
      done++;
      if (r) right++;
    }
    return PracticeStats(total: pool.length, done: done, right: right);
  }

  final int total, done, right;
  int get left => total - done;
  int get wrong => done - right;
  bool get complete => total > 0 && done >= total;
  double get fraction => total == 0 ? 0 : done / total;
  int get rightPercent => done == 0 ? 0 : (right * 100 / done).round();
}

/// A cadet's latest answer to a practice question.
class PracticeAnswer {
  const PracticeAnswer(this.correct, this.at);
  final bool correct;
  final DateTime at;
}

/// What a sync should change: entries to take from the server, to send to it,
/// and server rows to delete because the section was started again since.
({Map<String, PracticeAnswer> merged, Map<String, PracticeAnswer> push, Set<String> delete}) mergePractice({
  required Map<String, PracticeAnswer> local,
  required Map<String, PracticeAnswer> server,
  required Map<String, DateTime> resets,
}) {
  final merged = Map.of(local);
  final delete = <String>{};
  for (final e in server.entries) {
    final reset = resets[e.key];
    if (reset != null && !e.value.at.isAfter(reset)) {
      delete.add(e.key);
      continue;
    }
    final l = merged[e.key];
    if (l == null || e.value.at.isAfter(l.at)) merged[e.key] = e.value;
  }
  final push = <String, PracticeAnswer>{
    for (final e in merged.entries)
      if (server[e.key] == null || e.value.at.isAfter(server[e.key]!.at)) e.key: e.value,
  };
  return (merged: merged, push: push, delete: delete);
}

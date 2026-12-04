import '../data/models/cadet_record.dart';
import '../data/models/comms.dart';
import 'parade_state.dart';

/// Training session types offered when starting a session; "Other" lets the
/// senior type a name.
const trainingTypes = [
  'Strength training',
  'IDSSC training',
  'RDC training',
  'TSC training',
  'Drill',
  'Weapon training',
  'Firing',
  'Map reading',
];

/// What a session is called in reports: its training type, else its kind.
String sessionLabel(CalendarEvent e) => e.trainingType ?? (e.kind == EventKind.parade ? 'Parade' : e.kind.label);

/// Was [cadet] expected at [e]? In NCC years 1-3 on that day, and the
/// session was for their year.
bool expectedAt(CadetRecord cadet, CalendarEvent e) {
  final y = cadet.nccYear(e.startsAt);
  return y >= 1 && y <= 3 && e.isForYear(y);
}

/// Present (incl. in camp) out of the sessions that counted for a cadet.
class CadetAttendance {
  CadetAttendance(this.cadet);

  final CadetRecord cadet;
  int expected = 0, present = 0, excused = 0, absent = 0;

  /// Absences in a row up to the latest session (excused ones are skipped).
  int missedInARow = 0;
  DateTime? lastPresent;

  /// Sessions that count: excused ones are left out.
  int get counted => expected - excused;
  double get rate => counted == 0 ? 1 : present / counted;
  int get percent => (rate * 100).round();
}

/// Default rule for "not regular": under 75% (the B Cert attendance rule) or
/// the last 3 sessions missed.
const regularThreshold = 0.75;
const missedStreakLimit = 3;
const minSessionsToJudge = 3;

bool isIrregular(CadetAttendance a) =>
    a.missedInARow >= missedStreakLimit || (a.counted >= minSessionsToJudge && a.rate < regularThreshold);

/// One cadet row per cadet over the sessions that took attendance ([marks] has
/// an entry for them). Unmarked cadets at a marked session count as absent, as
/// the parade state saves them.
List<CadetAttendance> attendanceByCadet({
  required List<CadetRecord> cadets,
  required List<CalendarEvent> events,
  required Map<String, Map<String, Mark>> marks,
}) {
  final taken = [for (final e in events) if ((marks[e.id] ?? const {}).isNotEmpty) e]
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  final out = <CadetAttendance>[];
  for (final c in cadets) {
    final a = CadetAttendance(c);
    for (final e in taken) {
      if (!expectedAt(c, e)) continue;
      a.expected++;
      switch (marks[e.id]![c.id] ?? Mark.absent) {
        case Mark.present || Mark.camp:
          a.present++;
          a.missedInARow = 0;
          a.lastPresent = e.startsAt;
        case Mark.excused:
          a.excused++;
        case Mark.absent:
          a.absent++;
          a.missedInARow++;
      }
    }
    out.add(a);
  }
  return out;
}

/// Turnout at one session among the cadets it was for.
class SessionTurnout {
  SessionTurnout(this.event);

  final CalendarEvent event;
  int present = 0, absent = 0, excused = 0;
  int get strength => present + absent + excused;
  bool get taken => strength > 0;
  int get percent => strength - excused == 0 ? 0 : (present * 100 / (strength - excused)).round();
}

SessionTurnout turnout(CalendarEvent e, List<CadetRecord> cadets, Map<String, Mark>? marks) {
  final t = SessionTurnout(e);
  if (marks == null || marks.isEmpty) return t;
  for (final c in cadets) {
    if (!expectedAt(c, e)) continue;
    switch (marks[c.id] ?? Mark.absent) {
      case Mark.present || Mark.camp:
        t.present++;
      case Mark.excused:
        t.excused++;
      case Mark.absent:
        t.absent++;
    }
  }
  return t;
}

/// Sessions held and average turnout, per session type.
class TypeSummary {
  TypeSummary(this.label);

  final String label;
  int sessions = 0, present = 0, counted = 0;
  int get percent => counted == 0 ? 0 : (present * 100 / counted).round();
}

List<TypeSummary> summaryByType(List<SessionTurnout> sessions) {
  final by = <String, TypeSummary>{};
  for (final s in sessions.where((s) => s.taken)) {
    final t = by.putIfAbsent(sessionLabel(s.event), () => TypeSummary(sessionLabel(s.event)));
    t.sessions++;
    t.present += s.present;
    t.counted += s.strength - s.excused;
  }
  return by.values.toList()..sort((a, b) => b.sessions.compareTo(a.sessions));
}

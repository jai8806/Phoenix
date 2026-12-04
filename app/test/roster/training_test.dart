import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/data/models/cadet_record.dart';
import 'package:phoenix/data/models/comms.dart';
import 'package:phoenix/domain/parade_state.dart';
import 'package:phoenix/data/unit_repository.dart';
import 'package:phoenix/domain/training.dart';

CadetRecord cadet(String id, int enrol, {String wing = 'SD'}) =>
    CadetRecord(id: id, data: {'regt_no': 'KA$enrol$id', 'name': 'CADET ${id.toUpperCase()}', 'wing': wing, 'enrol_year': enrol});

CalendarEvent session(String id, int day, {List<int>? years, String type = 'IDSSC training'}) => CalendarEvent(
    id: id, title: type, kind: EventKind.training, startsAt: DateTime(2026, 11, day, 7), trainingType: type, forYears: years);

void main() {
  // Nov 2026: enrolled 2026 = 1st year, 2025 = 2nd, 2024 = 3rd.
  final first = cadet('a', 2026), second = cadet('b', 2025), third = cadet('c', 2024, wing: 'SW');

  test('a session for 2nd years only counts for 2nd years', () {
    final rows = attendanceByCadet(
      cadets: [first, second, third],
      events: [session('s1', 10, years: [2])],
      marks: {'s1': {'b': Mark.present}},
    );
    expect([for (final r in rows) r.expected], [0, 1, 0]);
    expect(rows[1].percent, 100);
  });

  test('excused absences are not counted against the cadet', () {
    final rows = attendanceByCadet(
      cadets: [first],
      events: [session('s1', 10), session('s2', 11), session('s3', 12), session('s4', 13)],
      marks: {
        's1': {'a': Mark.present},
        's2': {'a': Mark.excused},
        's3': {'a': Mark.present},
        's4': {'a': Mark.camp},
      },
    );
    final a = rows.single;
    expect((a.expected, a.excused, a.counted, a.present, a.percent), (4, 1, 3, 3, 100));
    expect(isIrregular(a), isFalse);
  });

  test('three missed in a row is not regular, even with a good percentage', () {
    final events = [for (var d = 1; d <= 10; d++) session('s$d', d)];
    final marks = {for (var d = 1; d <= 10; d++) 's$d': {'a': d > 7 ? Mark.absent : Mark.present}};
    final a = attendanceByCadet(cadets: [first], events: events, marks: marks).single;
    expect(a.percent, 70);
    expect(a.missedInARow, 3);
    expect(isIrregular(a), isTrue);
  });

  test('under 75% is not regular; an unmarked cadet at a taken session counts as absent', () {
    final events = [session('s1', 1), session('s2', 2), session('s3', 3), session('s4', 4)];
    final marks = {
      's1': {'a': Mark.present, 'b': Mark.present},
      's2': {'b': Mark.present}, // a not marked: absent
      's3': {'a': Mark.present, 'b': Mark.present},
      's4': {'a': Mark.absent, 'b': Mark.present},
    };
    final rows = attendanceByCadet(cadets: [first, second], events: events, marks: marks);
    expect(rows[0].percent, 50);
    expect(isIrregular(rows[0]), isTrue);
    expect(isIrregular(rows[1]), isFalse);
  });

  test('sessions with no attendance taken are ignored', () {
    final a = attendanceByCadet(cadets: [first], events: [session('s1', 1)], marks: {}).single;
    expect(a.expected, 0);
    expect(isIrregular(a), isFalse);
  });

  test('turnout and the summary by type use only the cadets a session was for', () {
    final cadets = [first, second, third];
    final s1 = turnout(session('s1', 1, years: [1, 2]), cadets, {'a': Mark.present, 'b': Mark.absent});
    final s2 = turnout(session('s2', 2, type: 'Strength training'), cadets, {'a': Mark.present, 'b': Mark.present, 'c': Mark.excused});
    expect((s1.present, s1.strength, s1.percent), (1, 2, 50));
    expect((s2.present, s2.excused, s2.percent), (2, 1, 100));
    final types = summaryByType([s1, s2]);
    expect({for (final t in types) t.label: t.percent}, {'IDSSC training': 50, 'Strength training': 100});
  });

  test('years label', () {
    expect(session('x', 1).yearsLabel, 'All years');
    expect(session('x', 1, years: [3, 2]).yearsLabel, '2nd & 3rd years');
    expect(session('x', 1, years: [1, 2, 3]).forAllYears, isTrue);
  });

  test('training report: session heading, who it was for, excused listed', () {
    final cadets = [first, cadet('d', 2026, wing: 'SW')];
    final s = paradeState(cadets, {'a': Mark.present, 'd': Mark.excused}, DateTime(2026, 11, 26));
    final text = paradeStateText(s, institute: 'RVCE', date: DateTime(2026, 11, 26), heading: 'IDSSC training', forWhom: '1st years');
    expect(text, startsWith('Jai Hind\n*IDSSC training · RVCE*\nThu 26/11/2026\nFor: 1st years'));
    expect(text, contains('SWs: 00 present, 00 absent, 1 excused'));
    expect(text, contains('*Total present: 1 of 2*'));
    expect(text, contains('*Excused (1)*\n1st yr SWs: CADET D'));
  });

  test('a training session saved on an older database comes back as a training session', () {
    final e = session('t1', 2, years: [2, 3]);
    final row = {
      'id': 't1', 'title': 'IDSSC training', 'kind': 'event', 'starts_at': '2026-11-02T01:30:00Z',
      'details': '${trainingMarker(e)}\nReport in PT kit',
    };
    final back = eventFromRow(row);
    expect(back.kind, EventKind.training);
    expect(back.trainingType, 'IDSSC training');
    expect(back.forYears, [2, 3]);
    expect(back.details, 'Report in PT kit');
    final all = eventFromRow({...row, 'details': trainingMarker(session('t2', 2))});
    expect((all.forAllYears, all.details), (true, null));
    // Ordinary events are untouched.
    expect(eventFromRow({...row, 'details': 'Bring ID cards'}).kind, EventKind.event);
  });
}

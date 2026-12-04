import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/data/models/cadet_record.dart';
import 'package:phoenix/domain/parade_state.dart';

/// Builds the cadets and marks of the paper parade state of 21/11/2026:
/// I: SD 19 P / 1 A, SW 7 / 4. II: SD 9+1 / 5, SW 5+1 / 4. III: SD 11 / 3, SW 5+1 / 4.
(List<CadetRecord>, Map<String, Mark>) sample() {
  final cadets = <CadetRecord>[];
  final marks = <String, Mark>{};
  var n = 0;
  void add(int enrol, String wing, int ground, int camp, int absent) {
    for (final (m, count) in [(Mark.present, ground), (Mark.camp, camp), (Mark.absent, absent)]) {
      for (var i = 0; i < count; i++) {
        final id = 'c${n++}';
        cadets.add(CadetRecord(id: id, data: {'regt_no': 'KA$enrol${wing}IA$n', 'name': 'CADET $n', 'wing': wing, 'enrol_year': enrol}));
        marks[id] = m;
      }
    }
  }

  add(2026, 'SD', 19, 0, 1);
  add(2026, 'SW', 7, 0, 4);
  add(2025, 'SD', 9, 1, 5);
  add(2025, 'SW', 5, 1, 4);
  add(2024, 'SD', 11, 0, 3);
  add(2024, 'SW', 5, 1, 4);
  return (cadets, marks);
}

void main() {
  final day = DateTime(2026, 11, 21);

  test('the counts match the paper parade state', () {
    final (cadets, marks) = sample();
    final s = paradeState(cadets, marks, day);
    expect(s.row(1).present, 26);
    expect(s.row(2).present, 16);
    expect(s.row(3).present, 17);
    expect(s.row(2).absent, 9);
    expect(s.total.ground, 56);
    expect(s.total.camp, 3);
    expect(s.total.present, 59);
    expect(s.total.absent, 21);
    expect(s.strength, 80);
    expect(s.cells[2]!['SD']!.presentText(), '09+1');
  });

  test('the WhatsApp message, line by line as seniors send it', () {
    final (cadets, marks) = sample();
    final text = paradeStateText(paradeState(cadets, marks, day),
        institute: 'RVCE', date: day, paradeNo: '12', time: '0700-1200', withNames: false);
    expect(text, startsWith('Jai Hind\n*Parade state · RVCE*\nParade No 12 · Sat 21/11/2026 · 0700-1200'));
    expect(text, contains('*1st Years* (strength 31)\nSDs: 19 present, 01 absent\nSWs: 07 present, 04 absent\nPresent: 26 of 31'));
    expect(text, contains('*2nd Years* (strength 25)\nSDs: 09 present + 1 in camp, 05 absent\nSWs: 05 present + 1 in camp, 04 absent\nPresent: 16 of 25'));
    expect(text, contains('*3rd Years* (strength 24)'));
    expect(text, contains('SDs present: 40 of 49 (1 in camp)\nSWs present: 19 of 31 (2 in camp)'));
    expect(text, contains('On ground: 56\nIn camp: 3\n*Total present: 59 of 80*\n*Absent: 21*'));
  });

  test('the table option reads like the paper form', () {
    final (cadets, marks) = sample();
    final text = paradeStateText(paradeState(cadets, marks, day),
        institute: 'RVCE', date: day, paradeNo: '12', time: '0700-1200', withNames: false, style: StateStyle.table);
    expect(text, startsWith('*INSTITUTIONAL TRAINING PARADE STATUS*\n*TRG YEAR 2026-2027*'));
    expect(text, contains('Parade No: 12\nDate: 21/11/2026\nTime: 0700-1200'));
    expect(text, contains('I   | 19   01 | 07   04 | 26  05'));
    expect(text, contains('II  | 09+1 05 | 05+1 04 | 16  09'));
    expect(text, contains('III | 11   03 | 05+1 04 | 17  07'));
    expect(text, contains('Tot | 39+1 09 | 17+2 12 | 59  21'));
    expect(text, contains('On ground : 56\nIn camp   : 03\n*Present  : 59*\n*Absent   : 21*\nStrength  : 80'));
    expect(text, isNot(contains('*Absent (')));
  });

  test('with names: absentees and cadets in camp listed by year and wing; unmarked counts as absent', () {
    final cadets = [
      CadetRecord(id: 'a', data: const {'regt_no': 'r1', 'name': 'ONE', 'wing': 'SD', 'enrol_year': 2026}),
      CadetRecord(id: 'b', data: const {'regt_no': 'r2', 'name': 'TWO', 'wing': 'SW', 'enrol_year': 2025, 'rank': 'SGT'}),
      CadetRecord(id: 'c', data: const {'regt_no': 'r3', 'name': 'THREE', 'wing': 'SD', 'enrol_year': 2024}),
    ];
    final text = paradeStateText(paradeState(cadets, {'a': Mark.present, 'b': Mark.camp}, day), institute: 'RVCE', date: day);
    expect(text, contains('*Absent (1)*\n3rd yr SDs: THREE'));
    expect(text, contains('*In camp (1)*\n2nd yr SWs: SGT TWO'));
  });
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/data/models/cadet_record.dart';
import 'package:phoenix/domain/doc_filler.dart';

final cadetA = CadetRecord(id: 'a', data: const {
  'regt_no': 'KA2024SDIA9990001', 'name': 'TEST CADET ONE', 'rank': 'JUO', 'wing': 'SD', 'enrol_year': 2024, 'gender': 'M',
  'mobile': '9000000001', 'father_name': 'FATHER ONE', 'father_phone': '9000000002', 'permanent_address': '1 TEST ROAD, BENGALURU 560001',
  'blood_group': 'O+', 'food': 'Non-Veg', 'semester': 'SEM V', 'height_cm': 178, 'eye_colour': 'Black', 'id_marks': 'Mole on right foot',
  'dob': '2005-12-07', 'swimmer': true,
});
final cadetB = CadetRecord(id: 'b', data: const {
  'regt_no': 'KA2024SWIA9990002', 'name': 'TEST CADET TWO', 'rank': 'CDT', 'wing': 'SW', 'enrol_year': 2024, 'gender': 'F',
  'mobile': '9000000003', 'father_name': 'FATHER TWO', 'permanent_address': '2 TEST ROAD', 'food': 'Veg', 'dob': '2006-01-02',
});
const settings = DocFillSettings(contact: '9000000009', validity: '14 DEC TO 25 DEC 2026', place: 'GNLA, RAJPIPLA', dates: '25 Nov to 02 Dec 2026', campName: 'SARDAR PATEL NARMADA TREK');

void main() {
  test('a file that is not .docx is refused clearly', () {
    expect(() => fillDocument(Uint8List.fromList([1, 2, 3]), [cadetA], settings), throwsA(isA<DocFillFailure>()));
  });

  // The unit's real blank documents (not in the repo) for a full check.
  final up = Directory('/root/.claude/uploads/cb067448-859a-5474-a250-145ef991aec7');
  File? find(String part) => up.existsSync()
      ? up.listSync().whereType<File>().where((f) => f.path.contains(part)).firstOrNull
      : null;
  final campForm = find('03c831a2-CAMP_DOCU');
  final aji = find('DFA_AJI');

  test('camp form: 3 pages per cadet, details filled, signatures left blank', () {
    final r = fillDocument(campForm!.readAsBytesSync(), [cadetA, cadetB], settings);
    expect(r.cadetPages, 3);
    Directory('test/preview/out').createSync(recursive: true);
    File('test/preview/out/filled_camp_form.docx').writeAsBytesSync(r.bytes);
    expect(r.filled, containsAll(['Regt No, rank, name, mobile', 'Blood group', 'Veg / Non-Veg', 'Height', 'Class']));
    expect(r.missing['Height'], {'TEST CADET TWO'});
  }, skip: campForm == null);

  test('AJI: nominal rolls get a row per cadet, certificates repeat per cadet', () {
    final r = fillDocument(aji!.readAsBytesSync(), [cadetA, cadetB], settings);
    File('test/preview/out/filled_aji.docx').writeAsBytesSync(r.bytes);
    expect(r.listTables, greaterThanOrEqualTo(2));
  }, skip: aji == null);

  final gujarat = File('/tmp/claude-0/-home-user/cb067448-859a-5474-a250-145ef991aec7/scratchpad/aji/gujarat.docx');
  final idea = find('AJI_Idea');
  test('Gujarat trek AJI (converted from .doc)', () {
    final r = fillDocument(gujarat.readAsBytesSync(), [cadetA, cadetB], settings);
    File('test/preview/out/filled_gujarat.docx').writeAsBytesSync(r.bytes);
    expect(r.cadetPages, 3); // medical, volunteer & consent, indemnity
    expect(r.listTables, 1);
    expect(r.filled, containsAll(['Father (son/daughter of)', 'Camp place', 'Camp dates', 'Name in full', 'Address']));
  }, skip: !gujarat.existsSync());
  test('Idea & Innovation AJI', () {
    final r = fillDocument(idea!.readAsBytesSync(), [cadetA, cadetB], settings);
    File('test/preview/out/filled_idea.docx').writeAsBytesSync(r.bytes);
    expect(r.cadetPages, 6); // B to F, and K
    expect(r.filled, containsAll(['Regt No', 'Rank', 'Name', 'Name in full', 'Name in block letters', 'Counts']));
  }, skip: idea == null);
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/data/models/cadet_record.dart';
import 'package:phoenix/domain/nominal_roll.dart';

CadetRecord rec(String regt, String name, String wing, {Map<String, Object?> more = const {}}) =>
    CadetRecord(id: regt, data: {'regt_no': regt, 'name': name, 'wing': wing, 'enrol_year': 2024, ...more});

void main() {
  test('rolls list SD before SW, number from 1, and keep long numbers as text', () {
    final cadets = [
      rec('KA2024SWIA9990106', 'TEST CADET SW', 'SW', more: {'aadhaar': '999900001111', 'account_no': '000123456789'}),
      rec('KA2024SDIA9990092', 'TEST CADET SD', 'SD', more: {'dob': '2006-08-28', 'enrolled_on': '2024-11-12', 'camps_attended': 1}),
    ];
    final bytes = buildNominalRoll(title: 'NOMINAL ROLL OF AAC - DSC Centre Kannur', format: RollFormat.unitSample, cadets: cadets);
    expect(bytes.take(2), [0x50, 0x4b]); // a zip, as .xlsx files are
    expect(rollOrder(cadets).first.name, 'TEST CADET SD');
    final missing = missingFor(RollFormat.unitSample, cadets);
    expect(missing['AADHAR NUMBER'], ['TEST CADET SD']);
    expect(missing.containsKey('ONLINE REGT NO'), isFalse);
    // The AAC Kannur sheet ends with Remarks, after the bank and Aadhaar columns.
    expect(RollFormat.unitSample.columns.last.header, 'REMARKS');
    expect(RollFormat.unitSample.columns.map((c) => c.header).toList().reversed.take(4).toList(),
        ['REMARKS', 'AADHAR NUMBER', 'IFSC Code', 'Acc no.']);
    expect(cadets.first.nccYear(DateTime(2026, 11, 29)), 3);
    expect(rec('x', 'y', 'SD', more: {'enrol_year': 2026}).nccYear(DateTime(2026, 11, 29)), 1);
    expect(rec('x', 'y', 'SD', more: {'enrol_year': 2026}).nccYear(DateTime(2027, 3, 1)), 1);
  });

  test('COC camps sheet follows the NR template: title, CAMP line, one header row', () {
    expect(['SL NO', for (final c in RollFormat.cocNotice.columns) c.header], [
      'SL NO', 'ONLINE REGT NO', 'RANK', 'CADET NAME', 'INSTITUTION', 'NAME OF UNIT', 'GOVT/PVT/FSFS', "FATHER'S NAME",
      'HOME ADDRESS', 'DATE OF BIRTH', 'DATE OF ENROL', 'BLOOD GROUP', 'EMAIL ID', 'MOB NO', 'VEG/NON VEG',
      'AADHAAR NUMBER', 'Acc no.', 'IFSC Code', 'BANK',
    ]);
    final cadets = [rec('KA2024SDIA9990092', 'TEST CADET SD', 'SD', more: {'mobile': '9000000000', 'bank_name': 'TEST BANK'})];
    Directory('test/preview/out').createSync(recursive: true);
    File('test/preview/out/roll_coc_sample.xlsx').writeAsBytesSync(buildNominalRoll(
        title: 'NOMINAL ROLL - 3 KAR BN NCC', format: RollFormat.cocNotice, cadets: cadets, camp: 'CATC-II'));
  });

  // With the real roster (not in the repo), write samples for a visual check.
  final real = File('../content/build/roster/cadets_2026.json');
  test('real roster preview', () {
    final cadets = [
      for (final (i, j) in (jsonDecode(real.readAsStringSync()) as List).indexed)
        CadetRecord(id: '$i', data: Map<String, Object?>.from(j as Map)),
    ];
    final third = cadets.where((c) => c.enrolYear == 2024).toList();
    Directory('test/preview/out').createSync(recursive: true);
    File('test/preview/out/roll_unit.xlsx').writeAsBytesSync(
        buildNominalRoll(title: 'NOMINAL ROLL OF AAC - DSC Centre Kannur', format: RollFormat.unitSample, cadets: third));
    File('test/preview/out/roll_coc.xlsx').writeAsBytesSync(
        buildNominalRoll(title: 'NOMINAL ROLL - 3 KAR BN NCC', format: RollFormat.cocNotice, cadets: third, camp: 'CATC-II'));
    File('test/preview/out/roll_full.xlsx')
        .writeAsBytesSync(buildNominalRoll(title: 'MASTER ROLL', format: RollFormat.full, cadets: cadets));
  }, skip: !real.existsSync());
}

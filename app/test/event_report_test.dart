import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/domain/event_report.dart';
import 'package:phoenix/domain/report_docx.dart';

/// A 4x3 PNG (just the header the size reader needs).
Uint8List png(int w, int h) => Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52,
      (w >> 24) & 255, (w >> 16) & 255, (w >> 8) & 255, w & 255, (h >> 24) & 255, (h >> 16) & 255, (h >> 8) & 255, h & 255,
      8, 2, 0, 0, 0, 0, 0, 0, 0,
    ]);

ReportData sample() => ReportData(
      coverTitle: 'Rashtriya Ekta Diwas Celebrations',
      activityName: 'Rashtriya Ekta Diwas',
      dateFrom: DateTime(2026, 10, 31),
      purpose: 'To promote National Unity and Integrity, create awareness about contributions of Sardar Patel in unifying India, to instil patriotism, team spirit and discipline',
      reportingTime: '8:30',
      startTime: '9:30 am',
      endTime: '1030',
      addressedBy: 'Lt. Dr Ajay K M (ANO of NCC RVCE)',
      alongWith: 'RVU cadets',
      activities: 'Cadets ran in the RVCE campus as the Run for Unity. They took the unity pledge.',
      participants: sortParticipants(const [
        ReportParticipant(rank: 'CDT', name: 'Arjun C H', regtNo: 'KA2025SDIA0000035'),
        ReportParticipant(rank: 'SUO', name: 'Test Senior', regtNo: 'KA2024SDIA0000084'),
        ReportParticipant(rank: 'CSUO', name: 'Test Leader', regtNo: 'KA2024SDIA0000091'),
      ]),
    );

void main() {
  test('formats match the unit\'s reports', () {
    expect(militaryTime('8:30'), '0830');
    expect(militaryTime('9:30 am'), '0930');
    expect(militaryTime('2 pm'), '1400');
    expect(militaryTime('1430 hrs'), '1430');
    expect(reportDate(DateTime(2026, 10, 31), null), '31 October 2026');
    expect(reportDate(DateTime(2026, 10, 28), DateTime(2026, 10, 30)), '28 – 30 October 2026');
    expect(reportDuration(DateTime(2026, 10, 28), DateTime(2026, 10, 30)), '3 Days');
    expect(reportDuration(DateTime(2026, 10, 31), null), '1 Day');
    expect(academicYear(DateTime(2026, 10, 31)), '2026-2027');
    expect(academicYear(DateTime(2027, 2, 1)), '2026-2027');
    expect(ordinalDate(DateTime(2026, 10, 31)), '31st October 2026');
    expect(titleCaseName('NANDAN NANIYAPPA B'), 'Nandan Naniyappa B');
  });

  test('senior ranks first on the attendance list', () {
    expect([for (final p in sample().participants) p.rank], ['CSUO', 'SUO', 'CDT']);
  });

  test('objectives split where a new aim starts', () {
    expect(objectivesFrom(sample().purpose), [
      'Promote National Unity and Integrity.',
      'Create awareness about contributions of Sardar Patel in unifying India.',
      'Instil patriotism, team spirit and discipline.',
    ]);
    expect(objectivesFrom('Clean the campus\nPlant saplings'), ['Clean the campus.', 'Plant saplings.']);
  });

  test('the report text is written from the answers, in the unit\'s style', () {
    final d = sample();
    writeReportText(d);
    expect(d.introduction, startsWith('The NCC Unit of R.V. College of Engineering conducted the Rashtriya Ekta Diwas on 31st October 2026'));
    expect(d.conduct, contains('assembled at 0830 Hrs at the venue'));
    expect(d.conduct, contains('commenced at approximately 0930 Hrs'));
    expect(d.conduct, contains('in collaboration with RVU cadets'));
    expect(d.conduct, contains('Lt. Dr Ajay K M (ANO of NCC RVCE) addressed the cadets.'));
    expect(d.conduct, contains('conducted for approximately 60 minutes and was concluded at 1030 Hrs.'));
    expect(d.outcome, contains('active participation of 3 NCC cadets'));
    expect([for (final r in d.itinerary) r.plan], ['Reporting', 'Conduction', 'Conclusion']);
    expect(d.itinerary[1].time, '0930–1030 hrs');
    // Edited text is kept unless rewritten on purpose.
    d.introduction = 'My own introduction.';
    writeReportText(d);
    expect(d.introduction, 'My own introduction.');
  });

  test('the report data survives saving and loading', () {
    final d = sample()..photos.add(const ReportPhoto(path: 'reports/r1/1.jpg'));
    writeReportText(d);
    final back = ReportData.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
    expect(back.toJson(), d.toJson());
  });

  test('the Word file has the letterhead, every section, photos and both annexures', () {
    final d = sample();
    writeReportText(d);
    final bytes = buildReportDocx(d, header: DocImage(png(1423, 184)), footer: DocImage(png(1312, 56)),
        photos: [DocImage(png(1600, 900)), DocImage(png(900, 900)), DocImage(png(1600, 900))]);
    final zip = ZipDecoder().decodeBytes(bytes);
    String file(String n) => utf8.decode(zip.findFile(n)!.content as List<int>);
    final doc = file('word/document.xml');
    for (final s in ['NCC RVCE EVENT', 'Rashtriya Ekta Diwas Celebrations', 'EVENT DETAILS:', 'Total Participants Strength',
      'INTRODUCTION', 'OBJECTIVE', 'CONDUCT OF THE ACTIVITY', 'OUTCOME', 'CONCLUSION', 'PHOTOGRAPHS:',
      'ANNEXURE I (Itinerary of the Program):', 'ANNEXURE II (Attendance):', 'Test Leader', 'KA2025SDIA0000035', '2026-2027']) {
      expect(doc, contains(s), reason: s);
    }
    expect(file('word/header1.xml'), contains('r:embed'));
    expect(file('word/footer1.xml'), contains('r:embed'));
    expect(zip.files.where((f) => f.name.startsWith('word/media/')).length, 5); // 3 photos + header + footer
    expect(file('word/styles.xml'), contains('Times New Roman'));
  });

  test('image sizes are read from PNG and JPEG headers', () {
    expect(imageSize(png(1423, 184)), (1423, 184));
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 0, 0, 0xFF, 0xC0, 0, 17, 8, 0x01, 0x2C, 0x02, 0x58, 3, 0, 0, 0, 0, 0, 0]);
    expect(imageSize(jpeg), (600, 300));
  });
}

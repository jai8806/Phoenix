import 'package:flutter_test/flutter_test.dart';
import 'package:phoenix/domain/omr/exam_pattern.dart';
import 'package:phoenix/features/omr/omr_sheet_pdf.dart';

void main() {
  for (final title in ['B Cert mock 1', 'B Cert Mock – December', 'C Cert mock — 2 Kar Bn', 'मॉक टेस्ट', 'Mock ’26 “final”']) {
    for (final id in ['bcert', 'ccert']) {
      test('OMR sheet builds: $id / $title', () async {
        final bytes = await buildOmrSheetPdf(pattern: ExamPattern.byId(id), sheetCode: 1234, testTitle: title);
        expect(bytes.length, greaterThan(1000));
      });
    }
  }

  test('unsupported characters are made printable', () {
    expect(pdfSafeText('PAPER II – WEAPON TRAINING'), 'PAPER II - WEAPON TRAINING');
    expect(pdfSafeText('Mock ’26 “final”'), 'Mock \'26 "final"');
    expect(pdfSafeText('मॉक Mock'), 'Mock');
  });
}

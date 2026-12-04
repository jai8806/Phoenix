import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:phoenix/domain/omr/exam_pattern.dart';
import 'package:phoenix/domain/omr/omr_layout.dart';
import 'package:phoenix/domain/omr/omr_scanner.dart';

import 'synthetic_sheet.dart';

Marks randomMarks(math.Random rng, int count, {double blank = 0.08}) => {
      for (var q = 1; q <= count; q++)
        if (rng.nextDouble() > blank) q: [rng.nextInt(4)],
    };

void main() {
  final layout = OmrLayout.forPattern(bCertPattern);

  test('sheet code round-trips and rejects a damaged code', () {
    for (final code in [0, 1, 0xA2F3, 0xFFFF]) {
      expect(OmrLayout.decodeCode(OmrLayout.encodeCode(code)), code);
    }
    final bits = OmrLayout.encodeCode(0xA2F3);
    bits[7] = !bits[7];
    expect(OmrLayout.decodeCode(bits), isNull);
  });

  test('layout has every question of the pattern, inside the page', () {
    expect(layout.bubbles.length, 175);
    for (final row in layout.bubbles.values) {
      for (final b in row) {
        expect(b.x, inInclusiveRange(15, 195));
        expect(b.y, inInclusiveRange(84, 277));
      }
    }
    expect(OmrLayout.forPattern(cCertPattern).bubbles.length, 175);
  });

  test('decision rules: clear, blank, double, faint and rubbed-out marks', () {
    expect(decideMarks([0.12, 0.7, 0.13, 0.11]).choice, 1);
    expect(decideMarks([0.12, 0.7, 0.13, 0.11]).flag, isNull);
    expect(decideMarks([0.12, 0.14, 0.13, 0.11]).state, MarkState.blank);
    expect(decideMarks([0.65, 0.7, 0.13, 0.11]).state, MarkState.multiple);
    expect(decideMarks([0.12, 0.31, 0.13, 0.11]).flag, 'faint');
    expect(decideMarks([0.12, 0.72, 0.33, 0.11]).flag, 'unclear');
  });

  final cases = <String, PhotoOptions>{
    'straight, good light': const PhotoOptions(tilt: 0.01, shadow: 0.05, noise: 4, blur: 0),
    'tilted with a shadow': const PhotoOptions(tilt: 0.05, shadow: 0.45),
    'upside down': const PhotoOptions(turns: 2),
    'sideways (landscape photo)': const PhotoOptions(turns: 1, tilt: 0.03),
    'dim, noisy, blurry, low quality JPEG': const PhotoOptions(shadow: 0.55, noise: 18, blur: 2, jpegQuality: 45),
    'blue pen, lighter ink': const PhotoOptions(penDarkness: 95),
  };
  for (final (i, e) in cases.entries.indexed) {
    test('reads every answer: ${e.key}', () {
      final rng = math.Random(100 + i);
      final marks = randomMarks(rng, 175);
      final sheet = drawSheet(layout, marks, code: 0xA2F3 + i, set: i.isEven ? 'A1' : 'A2', o: e.value, rng: rng);
      final scan = scanOmrImage(photograph(sheet, o: e.value, rng: rng), layout);
      expect(scan.problem, isNull);
      expect(scan.sheetCode, 0xA2F3 + i);
      expect(scan.setLabel, i.isEven ? 'A1' : 'A2');
      var wrong = 0;
      for (var q = 1; q <= 175; q++) {
        final want = marks[q]?.single;
        if (scan.answers[q] != want) wrong++;
      }
      expect(wrong, 0, reason: 'misread $wrong of 175');
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  test('double marks and faint marks are flagged for the cadet to check', () {
    final rng = math.Random(7);
    final marks = randomMarks(rng, 175, blank: 0)
      ..[5] = [0, 2]
      ..[40] = [1];
    const o = PhotoOptions(faint: {40});
    final scan = scanOmrImage(photograph(drawSheet(layout, marks, code: 77, set: 'A1', o: o, rng: rng), o: o, rng: rng), layout);
    expect(scan.reads[5]!.state, MarkState.multiple);
    expect(scan.answers[5], -1);
    expect(scan.reads[40]!.flag, isNotNull);
    expect(scan.flagged.toSet(), {5, 40});
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a photo without the corner squares asks for a better photo', () {
    final sheet = drawSheet(layout, const {}, code: 1);
    // Crop away the bottom of the sheet.
    final scan = scanGray(Gray.fromImage(sheet.clone()..frames.first), layout);
    expect(scan.ok, isTrue); // the full flat sheet reads fine
    final cropped = scanGray(_crop(sheet), layout);
    expect(cropped.problem, contains('four black corner squares'));
  });

  test('a tightly cropped, low-resolution photo with corner squares cut by the edge still reads right', () {
    final layout = OmrLayout.forPattern(bCertPattern);
    // As a forwarded WhatsApp picture: cropped to the corner squares, 700 px wide, JPEG.
    final rng = math.Random(11);
    final marks = <int, List<int>>{
      for (final n in layout.bubbles.keys)
        if (n % 7 != 0) n: [rng.nextInt(4)],
    };
    final flat = drawSheet(layout, marks, code: 31337, set: 'A2', rng: math.Random(12));
    const ppm = 8.0;
    // As in the photo that went wrong: cropped so the right-hand squares
    // (196.5-203.5 mm) are cut off by the photo's edge.
    final crop = img.copyCrop(flat,
        x: (4.0 * ppm).round(), y: (3.0 * ppm).round(), width: ((203.0 - 4.0) * ppm).round(), height: ((294.0 - 3.0) * ppm).round());
    final small = img.copyResize(crop, width: 700, interpolation: img.Interpolation.average);
    final scan = scanOmrImage(img.encodeJpg(small, quality: 70), layout);
    expect(scan.problem, isNull);
    expect(scan.sheetCode, 31337);
    expect(scan.fit, greaterThan(minAlignment));
    for (final n in layout.bubbles.keys) {
      expect(scan.answers[n], marks[n]?.single, reason: 'question $n');
    }
  });

  test('four squares with no answer grid where it should be are refused, not read', () {
    final layout = OmrLayout.forPattern(bCertPattern);
    // Corner squares on a blank page: they look right, but no printed bubble
    // is where the layout expects one, as when other dark spots are taken
    // for the corners.
    const ppm = 8.0;
    final page = img.Image(width: (210 * ppm).round(), height: (297 * ppm).round())..clear(img.ColorRgb8(250, 250, 246));
    for (final f in OmrLayout.fiducials) {
      img.fillRect(page,
          x1: ((f.x - 3.5) * ppm).round(), y1: ((f.y - 3.5) * ppm).round(),
          x2: ((f.x + 3.5) * ppm).round(), y2: ((f.y + 3.5) * ppm).round(), color: img.ColorRgb8(15, 15, 15));
    }
    final scan = scanOmrImage(img.encodeJpg(page), layout);
    expect(scan.fit, lessThan(minAlignment));
    expect(scan.problem, contains("didn't line up"));
    expect(scan.answers, isEmpty);
  });

  // Nothing read wrong without the cadet being asked to check it.
  void expectNoSilentErrors(OmrScan scan, OmrLayout layout, Map<int, List<int>> marks) {
    expect(scan.problem, isNull);
    for (final n in layout.bubbles.keys) {
      if (scan.reads[n]!.flag != null) continue;
      expect(scan.answers[n], marks[n]?.single, reason: 'question $n');
    }
  }

  test('paper bulging in the middle reads right: rows snap onto their bubbles', () {
    // The old scanner, assuming flat paper, read this sheet with 34 marks to
    // check and 2 wrong ones it didn't notice ("2x" everywhere, as on phones).
    final layout = OmrLayout.forPattern(bCertPattern);
    final rng = math.Random(21);
    final marks = <int, List<int>>{for (final n in layout.bubbles.keys) if (n % 5 != 0) n: [rng.nextInt(4)]};
    final flat = drawSheet(layout, marks, code: 2468, set: 'A1', rng: math.Random(22));
    const ppm = 8.0;
    final bent = img.Image(width: flat.width, height: flat.height)..clear(img.ColorRgb8(250, 250, 246));
    for (var y = 0; y < flat.height; y++) {
      for (var x = 0; x < flat.width; x++) {
        // Up to 2 mm out of place mid-sheet; the corner squares stay put.
        final lift = 2.0 * ppm * math.sin(math.pi * x / flat.width) * math.sin(math.pi * y / flat.height);
        final sx = (x + lift * 0.7).round(), sy = (y - lift * 0.7).round();
        if (sy >= 0 && sy < flat.height && sx >= 0 && sx < flat.width) bent.setPixel(x, y, flat.getPixel(sx, sy));
      }
    }
    final scan = scanOmrImage(img.encodeJpg(bent, quality: 85), layout);
    expectNoSilentErrors(scan, layout, marks);
    expect(scan.flagged.length, lessThan(8));
  });

  test('a low-resolution, blurred, shadowed photo is enhanced and read; doubtful marks are still asked about', () {
    // 300 px wide: the old scanner refused it.
    final layout = OmrLayout.forPattern(bCertPattern);
    final rng = math.Random(21);
    final marks = <int, List<int>>{for (final n in layout.bubbles.keys) if (n % 5 != 0) n: [rng.nextInt(4)]};
    var im = drawSheet(layout, marks, code: 2468, set: 'A1', rng: math.Random(22));
    im = img.copyResize(im, width: 300, interpolation: img.Interpolation.average);
    im = img.gaussianBlur(im, radius: 3);
    for (final p in im) {
      final k = 0.3 + 0.7 * math.min(1.0, p.x / (im.width * 0.6)); // a shadow on the left
      p
        ..r = p.r * k
        ..g = p.g * k
        ..b = p.b * k;
    }
    final scan = scanOmrImage(img.encodeJpg(im, quality: 30), layout);
    expectNoSilentErrors(scan, layout, marks);
    expect(scan.flagged.length, lessThan(8));
  });
}

Gray _crop(dynamic sheet) {
  final g = Gray.fromImage(sheet);
  final h = g.height * 2 ~/ 3;
  return Gray(g.width, h, g.data.sublist(0, g.width * h));
}

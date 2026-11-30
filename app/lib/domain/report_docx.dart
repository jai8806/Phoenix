import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'event_report.dart';

/// An image to place in the report, with its pixel size.
class DocImage {
  DocImage(this.bytes) : size = imageSize(bytes);
  final Uint8List bytes;
  final (int, int) size;
  bool get isPng => bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50;
}

/// Width and height of a JPEG or PNG, read from its header.
(int, int) imageSize(Uint8List b) {
  if (b.length > 24 && b[0] == 0x89 && b[1] == 0x50) {
    int u32(int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
    return (u32(16), u32(20));
  }
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) {
      i++;
      continue;
    }
    final marker = b[i + 1];
    final len = (b[i + 2] << 8) | b[i + 3];
    // SOF0-SOF15, except DHT (C4), JPG (C8) and DAC (CC).
    if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
      return (((b[i + 7] << 8) | b[i + 8]), ((b[i + 5] << 8) | b[i + 6]));
    }
    i += 2 + len;
  }
  return (1600, 900);
}

const _emu = 914400; // per inch
const _twip = 1440; // per inch

/// The unit's event report as a Word document, laid out like the NCC RVCE
/// reports: letterhead on every page, cover, event details, the write-up,
/// photographs, itinerary (Annexure I) and attendance (Annexure II).
Uint8List buildReportDocx(
  ReportData d, {
  DocImage? header,
  DocImage? footer,
  List<DocImage> photos = const [],
}) {
  final media = <String, DocImage>{}; // file name -> image
  var nextImage = 1;
  var drawingId = 1;

  // "R V College": initials stay on one line (non-breaking space between them).
  String esc(String s) => const HtmlEscape(HtmlEscapeMode.element)
      .convert(s.replaceAllMapped(RegExp(r'\b([A-Z]\.?) (?=[A-Z]\b)'), (m) => '${m[1]}\u00A0'))
      .replaceAll('"', '&quot;');

  String image(DocImage img, String relId, double widthIn, {double? maxHeightIn}) {
    final (w, h) = img.size;
    var cx = widthIn, cy = widthIn * h / w;
    if (maxHeightIn != null && cy > maxHeightIn) {
      cy = maxHeightIn;
      cx = maxHeightIn * w / h;
    }
    final id = drawingId++;
    return '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="${(cx * _emu).round()}" cy="${(cy * _emu).round()}"/>'
        '<wp:docPr id="$id" name="Picture $id"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>'
        '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="Picture $id"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="$relId"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${(cx * _emu).round()}" cy="${(cy * _emu).round()}"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
        '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r>';
  }

  /// Adds an image to the document's media; returns its relationship id.
  String addMedia(DocImage img, List<String> relList) {
    final n = nextImage++;
    final name = 'image$n.${img.isPng ? 'png' : 'jpeg'}';
    media[name] = img;
    final id = 'rIdImg$n';
    relList.add('<Relationship Id="$id" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/$name"/>');
    return id;
  }

  /// Text runs; ordinals ("31st") get a raised suffix as in the unit's reports.
  String run(String text, {bool bold = false, num? size, bool italic = false}) {
    String props({bool sup = false}) {
      final p = [
        if (bold) '<w:b/>',
        if (italic) '<w:i/>',
        if (size != null) '<w:sz w:val="${(size * 2).round()}"/><w:szCs w:val="${(size * 2).round()}"/>',
        if (sup) '<w:vertAlign w:val="superscript"/>',
      ].join();
      return p.isEmpty ? '' : '<w:rPr>$p</w:rPr>';
    }

    String r(String t, {bool sup = false, bool br = false}) =>
        '<w:r>${props(sup: sup)}${br ? '<w:br/>' : ''}<w:t xml:space="preserve">${esc(t)}</w:t></w:r>';
    final out = StringBuffer();
    for (final (i, line) in text.split('\n').indexed) {
      var first = true;
      final matches = RegExp(r'(?<=\d)(st|nd|rd|th)\b').allMatches(line).toList();
      var pos = 0;
      for (final m in matches) {
        out.write(r(line.substring(pos, m.start), br: i > 0 && first));
        out.write(r(m[0]!, sup: true));
        pos = m.end;
        first = false;
      }
      out.write(r(line.substring(pos), br: i > 0 && first));
    }
    return out.toString();
  }

  String para(String runs, {String align = 'left', int after = 120, int before = 0, String extra = ''}) =>
      '<w:p><w:pPr><w:spacing w:before="$before" w:after="$after" w:line="252" w:lineRule="auto"/>'
      '<w:jc w:val="${align == 'justify' ? 'both' : align}"/>$extra</w:pPr>$runs</w:p>';

  String text(String t, {bool bold = false, num size = 13, String align = 'justify', int after = 120, int before = 0}) =>
      para(run(t, bold: bold, size: size), align: align, after: after, before: before);

  const pageBreak = '<w:p><w:r><w:br w:type="page"/></w:r></w:p>';

  String cell(String content, int widthTw, {bool bold = false, String align = 'center', bool shade = false, num cellSize = 13, int cellPad = 60}) =>
      '<w:tc><w:tcPr><w:tcW w:w="$widthTw" w:type="dxa"/>${shade ? '<w:shd w:val="clear" w:color="auto" w:fill="FFFFFF"/>' : ''}'
      '<w:vAlign w:val="center"/></w:tcPr>'
      '${para(run(content, bold: bold, size: cellSize), align: align, after: cellPad, before: cellPad)}</w:tc>';

  String table(List<int> widths, List<List<String>> rows, {bool headerBold = true, List<String>? aligns, num size = 13, num? headSize, int pad = 60}) {
    final grid = widths.map((w) => '<w:gridCol w:w="$w"/>').join();
    final body = [
      for (final (r, row) in rows.indexed)
        '<w:tr>${r == 0 ? '<w:trPr><w:tblHeader/></w:trPr>' : ''}'
            '${[for (final (c, v) in row.indexed) cell(v, widths[c], bold: headerBold && r == 0, align: aligns?[c] ?? 'center', cellSize: r == 0 ? (headSize ?? size) : size, cellPad: pad)].join()}</w:tr>',
    ].join();
    return '<w:tbl><w:tblPr><w:tblW w:w="${widths.reduce((a, b) => a + b)}" w:type="dxa"/><w:jc w:val="center"/>'
        '<w:tblBorders>${['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((s) => '<w:$s w:val="single" w:sz="6" w:space="0" w:color="000000"/>').join()}</w:tblBorders>'
        '<w:tblCellMar><w:left w:w="100" w:type="dxa"/><w:right w:w="100" w:type="dxa"/></w:tblCellMar></w:tblPr>'
        '<w:tblGrid>$grid</w:tblGrid>$body</w:tbl>';
  }

  String heading(String t, {String align = 'left', int before = 240}) =>
      text(t, bold: true, size: align == 'center' ? 16 : 18, align: align, after: 140, before: before);

  final docRels = <String>[];
  final body = StringBuffer();
  final date = reportDate(d.dateFrom, d.dateTo);
  final year = academicYear(d.dateFrom);
  final title = d.coverTitle.trim().isEmpty ? d.activityName.trim() : d.coverTitle.trim();

  // Cover
  body
    ..write(text('NCC RVCE EVENT\nREPORT', bold: true, size: 30, align: 'center', before: 1150, after: 1050))
    ..write(text(title, bold: true, size: 26.5, align: 'center', after: 760))
    ..write(text('Venue', bold: true, size: 18, align: 'center', after: 140))
    ..write(text([d.venue.trim(), d.city.trim()].where((x) => x.isNotEmpty).join(' '), size: 18, align: 'center', after: 520))
    ..write(text('Date', bold: true, size: 18, align: 'center', after: 140))
    ..write(text(date, size: 18, align: 'center', after: 560))
    ..write(text('Academic Year', bold: true, size: 18, align: 'center', after: 140))
    ..write(text(year.replaceAll('-', '–'), size: 18, align: 'center', after: 120))
    ..write(pageBreak);

  // Event details
  body
    ..write(heading('EVENT DETAILS:', align: 'center', before: 360))
    ..write(table([3900, 5500], size: 15, headSize: 14.5, pad: 140, [
      ['Particulars', 'Details'],
      ['Organizer of the Activity', d.organizer],
      ['Activity Name', d.activityName],
      ['Academic Year', year],
      ['Date of conduct', date],
      ['Duration', reportDuration(d.dateFrom, d.dateTo)],
      ['Venue', d.venue],
      ['Mode of Conduct', d.mode],
      ['Total Participants Strength', '${d.totalStrength}'],
      ['Purpose of the Event', _purposeLine(d.purpose)],
      ['Itinerary of the Event', 'Refer Annexure I'],
      ['List of Participants', 'Refer Annexure II'],
    ]))
    ..write(pageBreak);

  // The write-up
  body.write(heading('INTRODUCTION', before: 0));
  for (final p in _paragraphs(d.introduction)) {
    body.write(text(p));
  }
  if (d.objectives.isNotEmpty) {
    body
      ..write(heading('OBJECTIVE'))
      ..write(text('The activity was undertaken to:', after: 80));
    for (final o in d.objectives) {
      body.write(para(run('•\t$o', size: 13), align: 'justify', after: 40,
          extra: '<w:tabs><w:tab w:val="left" w:pos="1000"/></w:tabs><w:ind w:left="1000" w:hanging="360"/>'));
    }
  }
  body.write(heading('CONDUCT OF THE ACTIVITY'));
  for (final p in _paragraphs(d.conduct)) {
    body.write(text(p));
  }
  body.write(heading('OUTCOME'));
  for (final p in _paragraphs(d.outcome)) {
    body.write(text(p));
  }
  body.write(heading('CONCLUSION'));
  for (final p in _paragraphs(d.conclusion)) {
    body.write(text(p));
  }

  // Photographs, as in the unit's reports: wide photos across the page (two to
  // a page), square or upright ones side by side.
  if (photos.isNotEmpty) {
    body
      ..write(pageBreak)
      ..write(heading('PHOTOGRAPHS:', align: 'center', before: 0));
    bool narrow(DocImage i) => i.size.$1 / i.size.$2 < 1.45;
    var i = 0;
    while (i < photos.length) {
      final a = photos[i];
      if (narrow(a) && i + 1 < photos.length && narrow(photos[i + 1])) {
        final b = photos[i + 1];
        String cellOf(DocImage img) => '<w:tc><w:tcPr><w:tcW w:w="5400" w:type="dxa"/></w:tcPr>'
            '${para(image(img, addMedia(img, docRels), 3.6, maxHeightIn: 3.9), align: 'center', after: 100)}</w:tc>';
        body.write('<w:tbl><w:tblPr><w:tblW w:w="10800" w:type="dxa"/><w:jc w:val="center"/>'
            '<w:tblBorders>${['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((s) => '<w:$s w:val="nil"/>').join()}</w:tblBorders>'
            '</w:tblPr><w:tblGrid><w:gridCol w:w="5400"/><w:gridCol w:w="5400"/></w:tblGrid>'
            '<w:tr><w:trPr><w:cantSplit/></w:trPr>${cellOf(a)}${cellOf(b)}</w:tr></w:tbl>');
        i += 2;
      } else {
        body.write(para(image(a, addMedia(a, docRels), 7.2, maxHeightIn: 4.3), align: 'center', after: 160,
            extra: '<w:keepNext w:val="0"/>'));
        i += 1;
      }
    }
  }

  // Annexure I
  if (d.itinerary.isNotEmpty) {
    body
      ..write(pageBreak)
      ..write(heading('ANNEXURE I (Itinerary of the Program):', align: 'center', before: 0))
      ..write(table([1800, 1500, 6300], size: 13, headSize: 15, pad: 110, [
        ['Duration', 'Plan', 'Remarks'],
        for (final r in d.itinerary) [r.time, r.plan, r.remarks],
      ]));
  }

  // Annexure II
  if (d.participants.isNotEmpty) {
    body
      ..write(pageBreak)
      ..write(heading('ANNEXURE II (Attendance):', align: 'center', before: 0))
      ..write(table([900, 1300, 2900, 2700], size: 13, pad: 75, [
        ['Serial No.', 'Rank', 'Name', 'Regimental Number'],
        for (final (i, p) in d.participants.indexed) ['${i + 1}', p.rank, p.name, p.regtNo],
      ]));
  }

  // Page: US Letter like the unit's reports; letterhead wider than the text.
  final headerRels = <String>[];
  final footerRels = <String>[];
  final headerXml = header == null
      ? para(run('NCC RVCE', bold: true, size: 14), align: 'center')
      : para(image(header, addMedia(header, headerRels), 8.0), align: 'center', after: 0,
          extra: '<w:ind w:left="-${(_twip * 0.25).round()}" w:right="-${(_twip * 0.25).round()}"/>');
  final footerXml = footer == null
      ? para(run('Rashtreeya Sikshana Samithi Trust', size: 9), align: 'left')
      : para(image(footer, addMedia(footer, footerRels), 8.0), align: 'center', after: 0,
          extra: '<w:ind w:left="-${(_twip * 0.25).round()}" w:right="-${(_twip * 0.25).round()}"/>');
  docRels.addAll([
    '<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
    '<Relationship Id="rIdHeader" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/>',
    '<Relationship Id="rIdFooter" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>',
  ]);

  const ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';
  final topIn = header == null ? 1.0 : 0.2 + 8.0 * header.size.$2 / header.size.$1 + 0.2;
  final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document $ns><w:body>$body'
      '<w:sectPr><w:headerReference w:type="default" r:id="rIdHeader"/><w:footerReference w:type="default" r:id="rIdFooter"/>'
      '<w:pgSz w:w="12240" w:h="15840"/>'
      '<w:pgMar w:top="${(topIn * _twip).round()}" w:right="${_twip ~/ 2}" w:bottom="${(0.9 * _twip).round()}" w:left="${_twip ~/ 2}" '
      'w:header="${(0.2 * _twip).round()}" w:footer="${(0.3 * _twip).round()}" w:gutter="0"/></w:sectPr></w:body></w:document>';
  String part(String tag, String content) =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:$tag $ns>$content</w:$tag>';
  String relsXml(List<String> r) =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${r.join()}</Relationships>';

  const styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:cs="Times New Roman" w:eastAsia="Times New Roman"/>'
      '<w:sz w:val="26"/><w:szCs w:val="26"/><w:lang w:val="en-IN"/></w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="252" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
      '</w:styles>';

  final contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="jpeg" ContentType="image/jpeg"/><Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>'
      '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>'
      '</Types>';

  final archive = Archive();
  void add(String name, List<int> bytes) => archive.addFile(ArchiveFile(name, bytes.length, bytes));
  void addText(String name, String s) => add(name, utf8.encode(s));
  addText('[Content_Types].xml', contentTypes);
  addText('_rels/.rels', relsXml(['<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>']));
  addText('word/document.xml', document);
  addText('word/styles.xml', styles);
  addText('word/header1.xml', part('hdr', headerXml));
  addText('word/footer1.xml', part('ftr', footerXml));
  addText('word/_rels/document.xml.rels', relsXml(docRels));
  addText('word/_rels/header1.xml.rels', relsXml(headerRels));
  addText('word/_rels/footer1.xml.rels', relsXml(footerRels));
  for (final e in media.entries) {
    add('word/media/${e.key}', e.value.bytes);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

List<String> _paragraphs(String t) => [for (final p in t.split(RegExp(r'\n\s*\n'))) if (p.trim().isNotEmpty) p.trim()];

String _purposeLine(String p) {
  final t = p.trim();
  if (t.isEmpty) return '';
  return t.toLowerCase().startsWith('to ') ? '${t[0].toUpperCase()}${t.substring(1)}' : 'To ${t[0].toLowerCase()}${t.substring(1)}';
}

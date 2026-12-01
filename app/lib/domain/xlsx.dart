import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// A sheet laid out like the nominal rolls units send: a bold title row,
/// a blank row, a two-row bold header, then the data. Arial 10, thin borders,
/// centred and wrapped, landscape A4. Every value is written as text so
/// Aadhaar and account numbers keep all their digits.
Uint8List buildRollXlsx({
  required String title,
  required List<String> headers,
  required List<double> widths,
  required List<List<String>> rows,
  String sheetName = 'Nominal Roll',
  // The COC camp layout: "CAMP : ..." in row 2, a one-row header in row 3, data
  // from row 4, and the title across every column.
  String? subtitle,
  bool singleHeader = false,
}) {
  String esc(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s).replaceAll('"', '&quot;');
  String col(int i) {
    var n = i + 1, s = '';
    while (n > 0) {
      final r = (n - 1) % 26;
      s = String.fromCharCode(65 + r) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  final last = col(headers.length - 1);
  final titleEnd = singleHeader ? last : col((headers.length - 1).clamp(0, 12)); // AAC sample: A1:M1
  final first = singleHeader ? 4 : 5; // first data row
  final sb = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">')
    ..write('<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>')
    ..write('<dimension ref="A1:$last${rows.length + first - 1}"/>')
    ..write('<sheetViews><sheetView workbookViewId="0"><pane ySplit="${first - 1}" topLeftCell="A$first" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>')
    ..write('<sheetFormatPr defaultRowHeight="15"/><cols>');
  for (var i = 0; i < headers.length; i++) {
    sb.write('<col min="${i + 1}" max="${i + 1}" width="${widths[i]}" customWidth="1"/>');
  }
  sb.write('</cols><sheetData>');
  String cell(String ref, String v, int style) =>
      v.isEmpty ? '<c r="$ref" s="$style"/>' : '<c r="$ref" s="$style" t="inlineStr"><is><t xml:space="preserve">${esc(v)}</t></is></c>';
  // AAC: 1 title, 2 blank, 3-4 header (merged down), 5+ data.
  // COC: 1 title, 2 "CAMP : ...", 3 header, 4+ data.
  sb.write('<row r="1">${cell('A1', title, 1)}</row>');
  if (subtitle != null) sb.write('<row r="2">${cell('A2', subtitle, 4)}</row>');
  sb.write('<row r="3" ht="30" customHeight="1">');
  for (var i = 0; i < headers.length; i++) {
    sb.write(cell('${col(i)}3', headers[i], 2));
  }
  sb.write('</row>');
  if (!singleHeader) {
    sb.write('<row r="4">');
    for (var i = 0; i < headers.length; i++) {
      sb.write(cell('${col(i)}4', '', 2));
    }
    sb.write('</row>');
  }
  for (var r = 0; r < rows.length; r++) {
    final n = r + first;
    sb.write('<row r="$n">');
    for (var i = 0; i < headers.length; i++) {
      sb.write(cell('${col(i)}$n', i < rows[r].length ? rows[r][i] : '', 3));
    }
    sb.write('</row>');
  }
  sb.write('</sheetData><mergeCells count="${singleHeader ? 1 : headers.length + 1}"><mergeCell ref="A1:${titleEnd}1"/>');
  if (!singleHeader) {
    for (var i = 0; i < headers.length; i++) {
      sb.write('<mergeCell ref="${col(i)}3:${col(i)}4"/>');
    }
  }
  sb
    ..write('</mergeCells>')
    ..write('<printOptions horizontalCentered="1"/>')
    ..write('<pageMargins left="0.3" right="0.3" top="0.5" bottom="0.5" header="0.3" footer="0.3"/>')
    ..write('<pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="0"/>')
    ..write('</worksheet>');

  const styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<fonts count="2"><font><sz val="10"/><name val="Arial"/></font><font><b/><sz val="10"/><name val="Arial"/></font></fonts>'
      '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
      '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>'
      '<border><left style="thin"/><right style="thin"/><top style="thin"/><bottom style="thin"/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="5">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="49" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
      '<xf numFmtId="49" fontId="1" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>'
      '<xf numFmtId="49" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>'
      '<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
      '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';
  final workbook = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets><sheet name="${esc(sheetName.length > 31 ? sheetName.substring(0, 31) : sheetName)}" sheetId="1" r:id="rId1"/></sheets>'
      '<definedNames><definedName name="_xlnm.Print_Titles" localSheetId="0">\'${esc(sheetName.length > 31 ? sheetName.substring(0, 31) : sheetName)}\'!\$3:\$${singleHeader ? 3 : 4}</definedName></definedNames>'
      '</workbook>';
  const wbRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>';
  const rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>';
  const types = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '</Types>';
  final archive = Archive();
  void add(String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('[Content_Types].xml', types);
  add('_rels/.rels', rels);
  add('xl/workbook.xml', workbook);
  add('xl/_rels/workbook.xml.rels', wbRels);
  add('xl/styles.xml', styles);
  add('xl/worksheets/sheet1.xml', sb.toString());
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

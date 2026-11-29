import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:xml/xml.dart';

import '../data/models/cadet_record.dart';
import 'nominal_roll.dart';

/// The unit's fixed details and what this camp's documents may ask for.
class DocFillSettings {
  const DocFillSettings({
    this.unit = '6 KARNATAKA BATTALION NCC',
    this.group = "NCC GROUP HQ 'A' BENGALURU",
    this.dte = 'KARNATAKA AND GOA DTE',
    this.institution = 'RV COLLEGE OF ENGINEERING',
    this.contact = '',
    this.institutionType = '',
    this.validity = '',
    this.place = '',
    this.dates = '',
    this.campName = '',
  });

  /// The camp / competition ("strenuous nature of ____", "to attend ____").
  final String campName;

  /// Where the camp is ("being held at ____").
  final String place;

  /// Camp dates ("wef ____"), e.g. "25 Nov to 02 Dec 2026".
  final String dates;
  final String unit;
  final String group;
  final String dte;
  final String institution;

  /// Phone of the principal / ANO.
  final String contact;

  /// State Govt / Govt Aided / Self Financing / FSFS.
  final String institutionType;

  /// For "valid from ____" on identity cards, e.g. "14 DEC TO 25 DEC 2026".
  final String validity;
}

class DocFillResult {
  const DocFillResult(this.bytes, {required this.cadetPages, required this.listTables, required this.filled, required this.missing});
  final Uint8List bytes;

  /// Pages repeated for every cadet, and nominal-roll tables filled.
  final int cadetPages;
  final int listTables;

  /// Field labels filled at least once.
  final Set<String> filled;

  /// Labels found whose value was empty in a cadet's record: label -> names.
  final Map<String, Set<String>> missing;
}

class DocFillFailure implements Exception {
  const DocFillFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

String _dmy(DateTime? d) => d == null ? '' : DateFormat('dd/MM/yyyy').format(d);
String _addr(CadetRecord c) => c.text('permanent_address') ?? c.text('temporary_address') ?? '';
String _yn(Object? v, String y, String n) => v == true ? y : (v == false ? n : '');

/// Where a value comes from for one label.
class _Ctx {
  _Ctx(this.cadet, this.all, this.s, this.para, this.prev, this.page, {this.parentZone = false});

  /// Under a "countersigned by parent / guardian" heading.
  final bool parentZone;
  final CadetRecord? cadet;
  final List<CadetRecord> all;
  final DocFillSettings s;
  final String para; // the paragraph, lower case
  final String prev; // the paragraph before, lower case
  final String page; // the whole page, lower case
}

class _Rule {
  const _Rule(this.label, this.pattern, this.value, {this.cadet = true, this.needsBlank = false});
  final String label;
  final String pattern;

  /// null: not applicable here (leave the blank alone).
  final String? Function(_Ctx) value;

  /// Needs a cadet (per-cadet pages only).
  final bool cadet;

  /// Only fill a real blank (underscores / dots), never "label :" at line end.
  final bool needsBlank;
}

bool _parentContext(_Ctx x) =>
    x.parentZone || RegExp(r'parent|guardian|consent').hasMatch(x.para) || RegExp(r'parent|guardian').hasMatch(x.prev);

/// A cadet's value: '' when the record has none (reported as missing), null without a cadet.
String? _v(CadetRecord? c, String key) => c == null ? null : (c.text(key) ?? '');

/// Labels, most specific first. Unknown labels and signature / date / station
/// blanks are left alone.
final _rules = <_Rule>[
  _Rule('Regt No, rank, name, mobile', r"regimental\s*no\.?\s*,?\s*rank\s*and\s*name[^:_]*?mobile\s*no\.?",
      (x) => '${x.cadet!.regtNo},  ${x.cadet!.rank}  ${x.cadet!.name}  /  ${_v(x.cadet, 'mobile') ?? ''}'),
  _Rule("Father's name and mobile", r"father['’]?s\s*name\s*,?\s*(?:and\s*)?mobile\s*no\.?",
      (x) => [_v(x.cadet, 'father_name'), _v(x.cadet, 'father_phone')].where((v) => v != null && v.isNotEmpty).join(', ')),
  _Rule('College and contact', r"college\s*/\s*school\s*and\s*contact\s*no[^:_]*?ano",
      (x) => [x.s.institution, x.s.contact].where((s) => s.isNotEmpty).join(', '), cadet: false),
  _Rule('Institution type', r"state\s*govt\s*/\s*govt\s*aided[^:_]*",
      (x) => x.s.institutionType.isEmpty ? null : x.s.institutionType, cadet: false),
  _Rule('Unit, location, group', r"unit\s*,\s*location\s*,\s*group", (x) => '${x.s.unit} / ${x.s.group}', cadet: false),
  _Rule('Name (consent)', r"\bI\s*,", (x) => _parentContext(x) ? _v(x.cadet, 'father_name') : x.cadet!.name, needsBlank: true),
  _Rule('Father (son/daughter of)', r"(?:daughter\s*/\s*son|son\s*/\s*daughter|[sd]\s*/\s*o)\s*(?:of\s*)?(?:shri|sh\.?)?",
      (x) => _v(x.cadet, 'father_name'), needsBlank: true),
  _Rule('Class', r"studying\s*in\s*class|class\s*in\s*which\s*studying", (x) => _v(x.cadet, 'semester')),
  _Rule('Regt No', r"\b(?:online\s*)?(?:regt\.?|regimental)\s*no\.?", (x) => x.cadet!.regtNo),
  _Rule('Regt No', r"\bno\.?(?=\s*(?:[\u2017.…]{3}|\t))", (x) => RegExp(r'rank').hasMatch(x.para) ? x.cadet!.regtNo : null, needsBlank: true),
  _Rule('Rank', r"\brank\b", (x) => x.cadet!.rank),
  _Rule('Name in block letters', r"name\s*in\s*block\s*letters",
      (x) => x.parentZone ? _v(x.cadet, 'father_name')!.toUpperCase() : x.cadet!.name),
  _Rule('Name in full', r"name\s*in\s*full", (x) => _parentContext(x) ? _v(x.cadet, 'father_name') : x.cadet!.name),
  _Rule("Father's name", r"father['’]?s\s*name", (x) => _v(x.cadet, 'father_name')),
  _Rule("Mother's name", r"mother['’]?s\s*name", (x) => _v(x.cadet, 'mother_name')),
  _Rule('Relation', r"relation\s*with\s*(?:the\s*)?cadet", (x) => 'FATHER'),
  _Rule('Name', r"name\s*\(in\s*capitals\)|cadet['’]?s\s*name|name\s*of\s*(?:the\s*)?cadets?|\bname\b(?!\s*(?:&|and)\s*address)",
      (x) => RegExp(r'father|mother|parent|guardian|witness|officer|signature').hasMatch(x.para) ||
              RegExp(r'signature|officer').hasMatch(x.prev)
          ? null
          : (x.parentZone ? _v(x.cadet, 'father_name') : x.cadet!.name)),
  _Rule('Mobile', r"(?:mobile|phone|contact)\s*(?:no\.?|number)",
      (x) => _parentContext(x) || RegExp(r'father').hasMatch(x.para) ? _v(x.cadet, 'father_phone') : _v(x.cadet, 'mobile')),
  _Rule('Blood group', r"blood\s*(?:gp|group)", (x) => _v(x.cadet, 'blood_group')),
  _Rule('Veg / Non-Veg', r"veg\s*/\s*n(?:on)?\.?\s*-?\s*veg", (x) => _v(x.cadet, 'food')),
  _Rule('Date of birth', r"date\s*of\s*birth|\bd\.?o\.?b\b", (x) => _dmy(x.cadet!.date('dob'))),
  _Rule('Address', r"(?:home|permanent|residential)?\s*address\b",
      (x) => RegExp(r'witness|name\s*(?:&|and)\s*address|institution|principal|head\s*of').hasMatch(x.para) ? null : _addr(x.cadet!)),
  _Rule('Height', r"\bheight\b", (x) => (_v(x.cadet, 'height_cm') ?? '').isEmpty ? '' : '${_v(x.cadet, 'height_cm')} cms'),
  _Rule('Colour of eyes', r"colou?r\s*of\s*(?:the\s*)?eyes", (x) => _v(x.cadet, 'eye_colour')!.toUpperCase()),
  _Rule('Identification marks', r"(?:visible\s*)?identification\s*marks?", (x) => _v(x.cadet, 'id_marks')!.toUpperCase()),
  _Rule('Aadhaar', r"aadh?aa?r\s*(?:card\s*)?(?:no\.?|number)?", (x) => _v(x.cadet, 'aadhaar')),
  _Rule('Email', r"e-?\s*mail(?:\s*id)?", (x) => _v(x.cadet, 'email')),
  _Rule('Account no', r"(?:bank\s*)?(?:account|a/c|acc)\s*(?:no\.?|number)", (x) => _v(x.cadet, 'account_no')),
  _Rule('IFSC', r"ifsc(?:\s*code)?", (x) => _v(x.cadet, 'ifsc')),
  _Rule('Bank', r"bank\s*name", (x) => _v(x.cadet, 'bank_name')),
  _Rule('Gender', r"\bgender\b", (x) => x.cadet!.text('gender') == 'F' ? 'FEMALE' : (x.cadet!.text('gender') == 'M' ? 'MALE' : '')),
  _Rule('Swimmer', r"swimmer\s*/\s*non\s*-?\s*swimmer", (x) => _yn(x.cadet!.data['swimmer'], 'SWIMMER', 'NON SWIMMER')),
  _Rule('Valid from', r"valid\s*from", (x) => x.s.validity.isEmpty ? null : x.s.validity, cadet: false, needsBlank: true),
  _Rule('Camp place', r"(?:being\s*)?held\s*at", (x) => x.s.place.isEmpty ? null : x.s.place, cadet: false, needsBlank: true),
  _Rule('Camp', r"strenuous\s*nature\s*of|(?<!to\s)\bto\s*attend(?:\s*the)?", (x) => x.s.campName.isEmpty ? null : x.s.campName, cadet: false, needsBlank: true),
  _Rule('Camp dates', r"\bw\.?e\.?f\.?\b", (x) => x.s.dates.isEmpty ? null : x.s.dates, cadet: false, needsBlank: true),
  _Rule('College', r"college\s*/\s*school|school\s*/\s*college|\bcollege\b|\binstitution\b|\binstitute\b", (x) => x.s.institution, cadet: false),
  _Rule('Unit', r"ncc\s*unit|\bunit\b", (x) => x.s.unit, cadet: false),
  _Rule('Group', r"ncc\s*group|\bgp\s*hq\b|\bgroup\b|^\s*gp\b", (x) => x.s.group, cadet: false),
  _Rule('Counts', r"number\s*of\s*(?:cdts|cadets)(?:\s*arriving)?", (x) => x.all.isEmpty ? null : '${x.all.length}', cadet: false),
  _Rule('Dte', r"ncc\s*dte|name\s*of\s*dte|\bdte\b|directorate", (x) => x.s.dte, cadet: false),
];

/// Column headings in nominal-roll tables.
final _columns = <(String, String Function(CadetRecord, int, DocFillSettings))>[
  (r"^\s*(?:s(?:er|l|r)?\.?\s*no\.?|s\.?\s*no\.?|sl)\s*$", (c, i, s) => '${i + 1}'),
  (r"regt|regimental|ncc\s*no", (c, i, s) => c.regtNo),
  (r"^\s*rank\s*$", (c, i, s) => c.rank),
  (r"father", (c, i, s) => c.text('father_name') ?? ''),
  (r"mother", (c, i, s) => c.text('mother_name') ?? ''),
  (r"^\s*(?:cadet['’]?s\s*)?name(?:\s*of\s*(?:the\s*)?(?:cadets?|cdts?))?\s*$|cadet\s*name|cdt\s*name", (c, i, s) => c.name),
  (r"enrol", (c, i, s) => _dmy(c.date('enrolled_on'))),
  (r"address", (c, i, s) => _addr(c)),
  (r"institution|college|school", (c, i, s) => s.institution),
  (r"class|semester|year\s*of\s*study", (c, i, s) => c.text('semester') ?? c.text('year_of_study') ?? ''),
  (r"date\s*of\s*birth|\bdob\b", (c, i, s) => _dmy(c.date('dob'))),
  (r"veg", (c, i, s) => (c.text('food') ?? '').toUpperCase()),
  (r"swimmer", (c, i, s) => _yn(c.data['swimmer'], 'SWIMMER', 'NON SWIMMER')),
  (r"blood", (c, i, s) => c.text('blood_group') ?? ''),
  (r"mobile|phone|whats\s*app", (c, i, s) => c.text('mobile') ?? ''),
  (r"aadh?aa?r", (c, i, s) => c.text('aadhaar') ?? ''),
  (r"ifsc", (c, i, s) => c.text('ifsc') ?? ''),
  (r"account|acc\s*no|a/c", (c, i, s) => c.text('account_no') ?? ''),
  (r"bank", (c, i, s) => c.text('bank_name') ?? ''),
  (r"e-?\s*mail", (c, i, s) => c.text('email') ?? ''),
  (r"gender|sex", (c, i, s) => c.text('gender') ?? ''),
  (r"\bunit\b", (c, i, s) => s.unit),
  (r"^\s*(?:ncc\s*)?dte\s*$|directorate", (c, i, s) => s.dte),
  (r"wing|sd\s*/\s*sw", (c, i, s) => c.wing),
  (r"remarks", (c, i, s) => c.text('remarks') ?? ''),
];

// ---------------------------------------------------------------------------
// XML helpers
// ---------------------------------------------------------------------------

bool _isW(XmlNode n, String local) => n is XmlElement && n.name.local == local && n.name.namespaceUri == _w;
Iterable<XmlElement> _kids(XmlElement e, String local) => e.children.whereType<XmlElement>().where((c) => _isW(c, local));
Iterable<XmlElement> _desc(XmlElement e, String local) => e.descendants.whereType<XmlElement>().where((c) => _isW(c, local));

String _elText(XmlElement e) => _desc(e, 't').map((t) => t.innerText).join();

bool _pageBreak(XmlElement br) => br.getAttribute('type', namespaceUri: _w) == 'page';

/// Text pieces of a paragraph, in order, with the node each came from.
class _Seg {
  _Seg(this.node, this.text);
  final XmlElement node; // w:t or w:tab
  String text;
  bool get isText => _isW(node, 't');
}

List<_Seg> _segments(XmlElement p) {
  final out = <_Seg>[];
  for (final n in p.descendants.whereType<XmlElement>()) {
    if (_isW(n, 't')) {
      // Skip text inside nested paragraphs (text boxes) other than this one.
      out.add(_Seg(n, n.innerText));
    } else if (_isW(n, 'tab') && n.parent is XmlElement && _isW(n.parent!, 'r')) {
      out.add(_Seg(n, '\t'));
    }
  }
  return out;
}

XmlElement _wEl(String local, {Map<String, String> attrs = const {}, List<XmlNode> children = const []}) => XmlElement(
      XmlName.qualified('w:$local'),
      [for (final a in attrs.entries) XmlAttribute(XmlName.qualified(a.key), a.value)],
      children,
    );

void _setText(XmlElement t, String text) {
  t.children
    ..clear()
    ..add(XmlText(text));
  if (t.getAttribute('xml:space') == null) t.attributes.add(XmlAttribute(XmlName.qualified('xml:space'), 'preserve'));
}

/// Applies edits (start, end, value) to the paragraph's text, right to left.
void _applyEdits(List<_Seg> segs, List<(int, int, String)> edits) {
  edits.sort((a, b) => b.$1.compareTo(a.$1));
  // Positions of each segment
  final starts = <int>[];
  var pos = 0;
  for (final s in segs) {
    starts.add(pos);
    pos += s.text.length;
  }
  for (final (a, b, v) in edits) {
    var first = -1;
    for (var i = 0; i < segs.length; i++) {
      final end = starts[i] + segs[i].text.length;
      if (segs[i].isText && a >= starts[i] && (a < end || (a == end && a == b))) {
        first = i;
        break;
      }
    }
    if (first < 0) {
      // Insertion after a tab or at the very end: use the last text segment before a.
      for (var i = segs.length - 1; i >= 0; i--) {
        if (segs[i].isText && starts[i] <= a) {
          first = i;
          break;
        }
      }
      if (first < 0) continue;
      final s = segs[first];
      s.text = '${s.text} $v';
      _setText(s.node, s.text);
      continue;
    }
    for (var i = first; i < segs.length; i++) {
      final s = segs[i];
      if (!s.isText) continue;
      final ss = starts[i], se = ss + s.text.length;
      if (ss >= b && i != first) break;
      final from = (a - ss).clamp(0, s.text.length), to = (b - ss).clamp(0, s.text.length);
      s.text = i == first ? s.text.substring(0, from) + v + s.text.substring(to) : s.text.substring(to);
      _setText(s.node, s.text);
      if (se >= b) break;
    }
  }
}

/// Underscores count as letters for \b in regular expressions, so labels are
/// matched on a copy where they are this (same length) character instead.
const _u = '\u2017';
final _blank = RegExp('[$_u.…]*(?:$_u{2,}|\\.{3,}|…)[$_u.…]*');

/// Fills a paragraph's labelled blanks. Returns how many cadet values went in.
int _fillParagraph(XmlElement p, _Ctx Function(String para) ctxFor, bool cadetPage, Set<String> filled, Map<String, Set<String>> missing) {
  final segs = _segments(p);
  if (segs.isEmpty) return 0;
  final text = segs.map((s) => s.text).join().replaceAll('_', _u);
  final lower = text.toLowerCase();
  // A heading line for a list ("Sr No  Regt No  Rank and Name  Signature") is not a form to fill.
  if (RegExp(r'\b(?:sr|ser|sl|s)\.?\s*no\b', caseSensitive: false).hasMatch(text) && text.contains('\t')) return 0;
  final x = ctxFor(lower);
  final used = <(int, int)>[];
  bool overlaps(int a, int b) => used.any((u) => a < u.$2 && b > u.$1);
  final edits = <(int, int, String)>[];
  var cadetHits = 0;

  // "………… DTE": the directorate's name goes in the dots.
  for (final m in RegExp('([$_u.…]*(?:$_u{3,}|\\.{4,}|…{2,})[$_u.…]*)\\s*(DTE|DIRECTORATE)\\b', caseSensitive: false).allMatches(text)) {
    used.add((m.start, m.end));
    edits.add((m.start, m.start + m.group(1)!.length, x.s.dte.replaceFirst(RegExp(r'\s*(DTE|DIRECTORATE)\s*$', caseSensitive: false), '')));
    filled.add('Dte');
  }

  // "____ (name)" / "____ (address)" written as their own markers.
  for (final m in RegExp('($_u{3,}|\\.{4,})\\s*\\((name|address)\\)', caseSensitive: false).allMatches(text)) {
    if (!cadetPage || x.cadet == null) continue;
    final what = m.group(2)!.toLowerCase();
    final v = what == 'address'
        ? _addr(x.cadet!)
        : (_parentContext(x) ? x.cadet!.text('father_name') : x.cadet!.name);
    used.add((m.start, m.end));
    if (v == null || v.isEmpty) {
      (missing[what == 'address' ? 'Address' : "Father's name"] ??= {}).add(x.cadet!.name);
      continue;
    }
    edits.add((m.start, m.start + m.group(1)!.length, v));
    filled.add(what == 'address' ? 'Address' : 'Name (consent)');
    cadetHits++;
  }

  for (final r in _rules) {
    if (r.cadet && (!cadetPage || x.cadet == null)) continue;
    for (final m in RegExp(r.pattern, caseSensitive: false).allMatches(text)) {
      if (overlaps(m.start, m.end)) continue;
      // What follows the label: spaces / tabs / colons, then a blank or nothing.
      var i = m.end;
      var colon = false;
      var afterColon = -1;
      while (i < text.length && ' \t:–-'.contains(text[i])) {
        if (text[i] == ':') {
          colon = true;
          afterColon = i + 1;
        }
        i++;
      }
      int? a, b;
      final bm = _blank.matchAsPrefix(text, i);
      // A gap of tabs between two labels is a blank too ("No.\tRank\tName\t\tCollege").
      final tabGap = bm == null && !colon && text.substring(m.end, i).contains('\t') &&
          (i >= text.length || _rules.any((o) => RegExp(o.pattern, caseSensitive: false).matchAsPrefix(text, i) != null) ||
              RegExp(r'^\s*(?:to|and|of|has|being|in|is|attending|volunteer)\b', caseSensitive: false).hasMatch(text.substring(i)));
      // "Name of Unit" / "Gp" alone on a short line: the value goes after it.
      final shortLineEnd = bm == null && !colon && !r.cadet && !r.needsBlank && text.substring(m.end).trim().isEmpty && text.trim().length < 40 &&
          RegExp(r'^(?:\(?[a-z0-9]{1,3}[).]\s*)?(?:name\s*of(?:\s*the)?)?$', caseSensitive: false).hasMatch(text.substring(0, m.start).trim());
      if (bm != null) {
        a = bm.start;
        b = bm.end;
      } else if (tabGap || shortLineEnd) {
        a = m.end;
        b = m.end;
      } else if (!r.needsBlank && colon) {
        final rest = text.substring(i);
        final nextLabel = _rules.any((o) => RegExp(o.pattern, caseSensitive: false).matchAsPrefix(rest) != null);
        if (rest.trim().isEmpty || nextLabel) {
          // Replace the gap after the colon (keeping tabs, which line things up).
          var from = afterColon, to = i;
          while (to > from && text[to - 1] == '\t') {
            to--;
          }
          while (from < to && text[from] == '\t') {
            from++;
          }
          a = from;
          b = to;
        }
      }
      if (a == null || b == null || overlaps(a, b)) continue;
      used.add((m.start, b));
      final v = r.value(x);
      if (v == null) continue;
      if (v.trim().isEmpty) {
        if (x.cadet != null && r.cadet) (missing[r.label] ??= {}).add(x.cadet!.name);
        continue;
      }
      final atLineEnd = text.substring(i).trim().isEmpty;
      final value = tabGap || shortLineEnd ? ' $v' : (bm == null ? (atLineEnd ? '  $v' : '  $v     ') : ' $v ');
      edits.add((a, b, value));
      filled.add(r.label);
      if (r.cadet) cadetHits++;
    }
  }

  // Counts on contingent reports: "Cadets ____" after Str / Veg / Non Veg.
  final cm = RegExp('cadets\\s*:?\\s*($_u{2,}|\\.{3,}|…+)', caseSensitive: false).firstMatch(text);
  if (cm != null && !overlaps(cm.start, cm.end) && x.all.isNotEmpty) {
    final head = lower.replaceFirst(RegExp(r'^\s*\d+\.?\s*'), '');
    int? n;
    if (head.startsWith('non veg') || head.startsWith('non-veg')) {
      n = x.all.where((c) => c.text('food') == 'Non-Veg').length;
    } else if (head.startsWith('veg')) {
      n = x.all.where((c) => c.text('food') == 'Veg').length;
    } else if (lower.contains('str')) {
      n = x.all.length;
    }
    if (n != null) {
      final gs = cm.start + cm.group(0)!.lastIndexOf(cm.group(1)!);
      edits.add((gs, gs + cm.group(1)!.length, ' $n '));
      filled.add('Counts');
    }
  }

  if (edits.isNotEmpty) _applyEdits(segs, edits);
  return cadetHits;
}

/// Puts [value] into an empty table cell, styled like the cell's paragraph.
void _writeCell(XmlElement tc, String value) {
  final p = _kids(tc, 'p').firstOrNull ?? (_wEl('p')..also((e) => tc.children.add(e)));
  final markRpr = _desc(p, 'pPr').expand((pp) => _kids(pp, 'rPr')).firstOrNull;
  final run = _wEl('r', children: [
    if (markRpr != null) _wEl('rPr', children: [for (final c in markRpr.children) c.copy()]),
    _wEl('t', attrs: {'xml:space': 'preserve'}, children: [XmlText(value)]),
  ]);
  p.children.add(run);
}

extension<T> on T {
  T also(void Function(T) f) {
    f(this);
    return this;
  }
}

/// "Label | : | (empty)" rows: put the value in the empty cell.
int _fillLabelRows(XmlElement tbl, _Ctx Function(String) ctxFor, bool cadetPage, Set<String> filled, Map<String, Set<String>> missing) {
  var hits = 0;
  for (final tr in _kids(tbl, 'tr')) {
    final cells = _kids(tr, 'tc').toList();
    for (var i = 0; i < cells.length; i++) {
      final label = _elText(cells[i]).trim();
      if (label.isEmpty || label == ':') continue;
      // The most specific rule that covers most of the cell.
      _Rule? best;
      var bestLen = 0;
      for (final r in _rules) {
        if (r.needsBlank) continue;
        for (final m in RegExp(r.pattern, caseSensitive: false).allMatches(label)) {
          final len = m.end - m.start;
          if (len > bestLen) {
            best = r;
            bestLen = len;
          }
        }
      }
      if (best == null || bestLen < label.replaceAll(RegExp(r'[\s:.]'), '').length * 0.5) continue;
      if (best.cadet && !cadetPage) continue;
      final target = [for (var j = i + 1; j < cells.length; j++) cells[j]]
          .where((c) => _elText(c).trim() != ':')
          .firstOrNull;
      if (target == null || _elText(target).trim().isNotEmpty) continue;
      final x = ctxFor(label.toLowerCase());
      final v = best.value(x);
      if (v == null) continue;
      if (v.trim().isEmpty) {
        if (x.cadet != null && best.cadet) (missing[best.label] ??= {}).add(x.cadet!.name);
        continue;
      }
      _writeCell(target, v);
      filled.add(best.label);
      if (best.cadet) hits++;
    }
  }
  return hits;
}

/// Column index -> value function, if the row is a nominal-roll header.
Map<int, String Function(CadetRecord, int, DocFillSettings)>? _listHeader(XmlElement tr) {
  final cells = _kids(tr, 'tc').toList();
  final out = <int, String Function(CadetRecord, int, DocFillSettings)>{};
  for (var i = 0; i < cells.length; i++) {
    final h = _elText(cells[i]).trim().toLowerCase();
    if (h.isEmpty) continue;
    for (final (pat, f) in _columns) {
      if (RegExp(pat, caseSensitive: false).hasMatch(h)) {
        out[i] = f;
        break;
      }
    }
  }
  final strong = out.length >= 3 || (out.length >= 2 && cells.length <= 3);
  return strong ? out : null;
}

bool _isListTable(XmlElement tbl) => _kids(tbl, 'tr').take(2).any((tr) => _listHeader(tr) != null);

void _clearRow(XmlElement tr) {
  for (final t in _desc(tr, 't')) {
    _setText(t, '');
  }
}

/// Fills a nominal-roll table with one row per cadet.
bool _fillListTable(XmlElement tbl, List<CadetRecord> cadets, DocFillSettings s) {
  final rows = _kids(tbl, 'tr').toList();
  final hi = rows.indexWhere((tr) => _listHeader(tr) != null);
  if (hi < 0) return false;
  final cols = _listHeader(rows[hi])!;
  var data = rows.sublist(hi + 1);
  final template = data.isNotEmpty ? data.last : rows[hi];
  // Use empty rows first; add copies of the last row as needed.
  final empty = [for (final r in data) if (_elText(r).trim().isEmpty) r];
  final targets = <XmlElement>[...empty];
  while (targets.length < cadets.length) {
    final copy = template.copy();
    _clearRow(copy);
    tbl.children.add(copy);
    targets.add(copy);
  }
  for (final (i, c) in cadets.indexed) {
    final cells = _kids(targets[i], 'tc').toList();
    for (final e in cols.entries) {
      if (e.key >= cells.length) continue;
      final v = e.value(c, i, s);
      if (v.isEmpty) continue;
      for (final t in _desc(cells[e.key], 't').toList()) {
        t.parent?.parent?.children.remove(t.parent); // drop any old runs
      }
      _writeCell(cells[e.key], v);
    }
  }
  // Leftover empty rows go.
  for (final r in targets.skip(cadets.length)) {
    tbl.children.remove(r);
  }
  data = [];
  return true;
}

// ---------------------------------------------------------------------------
// Pages
// ---------------------------------------------------------------------------

/// Splits the body into pages at page breaks, removing the breaks themselves.
List<List<XmlElement>> _pages(List<XmlElement> nodes) {
  final pages = <List<XmlElement>>[[]];
  for (final n in nodes) {
    if (_isW(n, 'p')) {
      // An appendix heading ("Appx 'B'", "Appendix C", "Annexure 1") starts a page.
      final t = _elText(n).trim();
      if (t.length < 40 && RegExp(r"^(?:appx|appendix|annexure|annex)\b", caseSensitive: false).hasMatch(t) && pages.last.isNotEmpty) {
        pages.add([]);
      }
      final brs = _desc(n, 'br').where(_pageBreak).toList();
      if (brs.isEmpty) {
        pages.last.add(n);
        continue;
      }
      // Text before the first break stays on this page; the rest starts the next.
      final allT = n.descendants.whereType<XmlElement>().where((e) => _isW(e, 't') || (_isW(e, 'br') && _pageBreak(e))).toList();
      final firstBr = allT.indexWhere((e) => _isW(e, 'br'));
      final textBefore = allT.take(firstBr).any((e) => e.innerText.trim().isNotEmpty);
      final textAfter = allT.skip(firstBr + 1).any((e) => _isW(e, 't') && e.innerText.trim().isNotEmpty);
      for (final br in brs) {
        br.parent?.children.remove(br);
      }
      if (textBefore) {
        pages.last.add(n);
        pages.add([]);
      } else {
        if (pages.last.isNotEmpty) pages.add([]);
        if (textAfter) pages.last.add(n);
      }
    } else {
      pages.last.add(n);
    }
  }
  return [for (final p in pages) if (p.isNotEmpty) p];
}

XmlElement _breakParagraph() => _wEl('p', children: [
      _wEl('r', children: [_wEl('br', attrs: {'w:type': 'page'})]),
    ]);

enum _Kind { static, list, cadet }

/// Fills a blank camp document for [cadets]. Pages about one cadet are
/// repeated for each cadet (consecutive ones together); nominal-roll tables
/// get a row per cadet; everything else is kept, with unit details filled.
DocFillResult fillDocument(Uint8List docx, List<CadetRecord> cadets, DocFillSettings s) {
  if (cadets.isEmpty) throw const DocFillFailure('Pick at least one cadet.');
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(docx);
  } catch (_) {
    throw const DocFillFailure('That is not a Word (.docx) file. In Word, use Save As → Word Document (.docx).');
  }
  final docFile = zip.findFile('word/document.xml');
  if (docFile == null) throw const DocFillFailure('That is not a Word (.docx) file.');
  final xml = XmlDocument.parse(utf8.decode(docFile.content as List<int>));
  final body = xml.descendants.whereType<XmlElement>().firstWhere((e) => _isW(e, 'body'));
  final children = body.children.whereType<XmlElement>().toList();
  final sectPr = children.where((e) => _isW(e, 'sectPr')).lastOrNull;
  final content = [for (final c in children) if (c != sectPr) c];
  final ordered = rollOrder(cadets);
  final filled = <String>{};
  final missing = <String, Set<String>>{};

  // Fill one page's nodes; returns cadet values put in.
  int fill(List<XmlElement> page, CadetRecord? cadet, {required bool cadetPage, bool lists = false}) {
    final pageText = page.map(_elText).join(' ').toLowerCase();
    var hits = 0;
    var prev = '';
    var parentZone = false;
    void visitParagraph(XmlElement p) {
      final t = _elText(p).toLowerCase();
      // Headings switch whose details follow: the parent's, or an officer's.
      if (t.trim().length < 70) {
        if (RegExp(r'(?:countersigned|counter\s*signed|signature)\s*(?:by\s*)?(?:the\s*)?(?:applicants?\s*)?(?:parents?|father|guardian)|\(father\s*/\s*guardian\)|^\s*father\s*\(guardian\)').hasMatch(t)) {
          parentZone = true;
        } else if (RegExp(r'principal|head\s*of|officer|\bco\b|\boc\b|commanding|attested|witness').hasMatch(t)) {
          parentZone = false;
        }
      }
      hits += _fillParagraph(p, (para) => _Ctx(cadet, ordered, s, para, prev, pageText, parentZone: parentZone), cadetPage, filled, missing);
      prev = t;
    }

    for (final n in page) {
      if (_isW(n, 'tbl')) {
        if (lists && _isListTable(n)) {
          if (_fillListTable(n, cadet == null ? ordered : [cadet], s)) filled.add('Nominal roll table');
          continue;
        }
        hits += _fillLabelRows(n, (para) => _Ctx(cadet, ordered, s, para, prev, pageText, parentZone: parentZone), cadetPage, filled, missing);
        for (final p in _desc(n, 'p')) {
          visitParagraph(p);
        }
      } else if (_isW(n, 'p')) {
        visitParagraph(n);
      } else {
        for (final p in _desc(n, 'p')) {
          visitParagraph(p);
        }
      }
    }
    return hits;
  }

  final pages = _pages(content);
  // Classify on a copy, with the first cadet.
  final kinds = <_Kind>[];
  for (final page in pages) {
    if (page.any((n) => _isW(n, 'tbl') && _isListTable(n))) {
      kinds.add(_Kind.list);
      continue;
    }
    final copy = [for (final n in page) n.copy()];
    final hits = fill(copy, ordered.first, cadetPage: true);
    final certificate = RegExp(r'certificate|indemnity|bond|consent|identity\s*card|camp\s*form|undertaking|declaration', caseSensitive: false)
        .hasMatch(page.take(8).map(_elText).join(' '));
    kinds.add(hits >= 2 || (hits >= 1 && certificate) ? _Kind.cadet : _Kind.static);
  }
  filled.clear();
  missing.clear();

  final out = <XmlElement>[];
  void emit(List<XmlElement> page) {
    if (out.isNotEmpty) out.add(_breakParagraph());
    out.addAll(page);
  }

  var cadetPages = 0, listTables = 0;
  var i = 0;
  while (i < pages.length) {
    if (kinds[i] == _Kind.cadet) {
      var j = i;
      while (j < pages.length && kinds[j] == _Kind.cadet) {
        j++;
      }
      final block = pages.sublist(i, j);
      cadetPages += block.length;
      for (final c in ordered) {
        for (final page in block) {
          final copy = [for (final n in page) n.copy()];
          fill(copy, c, cadetPage: true);
          emit(copy);
        }
      }
      i = j;
    } else {
      final page = pages[i];
      if (kinds[i] == _Kind.list) listTables += page.where((n) => _isW(n, 'tbl') && _isListTable(n)).length;
      fill(page, null, cadetPage: false, lists: kinds[i] == _Kind.list);
      emit(page);
      i++;
    }
  }

  body.children
    ..clear()
    ..addAll(out)
    ..addAll([?sectPr]);

  // Pictures copied with their pages need their own ids.
  var id = 1;
  for (final e in xml.descendants.whereType<XmlElement>().where((e) => e.name.local == 'docPr')) {
    e.setAttribute('id', '${id++}');
  }

  final outZip = Archive();
  for (final f in zip) {
    if (!f.isFile) continue;
    if (f.name == 'word/document.xml') {
      final bytes = utf8.encode(xml.toXmlString());
      outZip.addFile(ArchiveFile(f.name, bytes.length, bytes));
    } else {
      outZip.addFile(ArchiveFile(f.name, f.size, f.content));
    }
  }
  return DocFillResult(
    Uint8List.fromList(ZipEncoder().encode(outZip)),
    cadetPages: cadetPages,
    listTables: listTables,
    filled: filled,
    missing: missing,
  );
}

import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../data/models/cadet_record.dart';
import 'xlsx.dart';

/// Fixed values every roll repeats.
class RollSettings {
  const RollSettings({this.institution = 'RVCE', this.unit = '6 KAR BN', this.govtPvt = 'PVT'});
  final String institution;
  final String unit;
  final String govtPvt;
}

class RollColumn {
  const RollColumn(this.header, this.width, this.value, {this.needs});
  final String header;
  final double width;
  final String Function(CadetRecord c, RollSettings s) value;

  /// The record field this column needs, to warn when it is empty.
  final String? needs;
}

String _d(DateTime? d) => d == null ? '' : DateFormat('dd/MM/yyyy').format(d);
String _t(CadetRecord c, String k) => c.text(k) ?? '';
String _address(CadetRecord c) => c.text('permanent_address') ?? c.text('temporary_address') ?? '';

enum RollFormat {
  /// The layout the unit sent for AAC (DSC Centre, Kannur). The default.
  unitSample('Unit format (as sent for AAC Kannur)'),

  /// The NR sheet for COC camps: title, "CAMP :" line, one header row.
  cocNotice('COC camps format (NR sheet)'),

  /// Every detail on record, for the unit's own master copy.
  full('Full details (master copy)');

  const RollFormat(this.label);
  final String label;

  /// The COC sheet has a "CAMP :" line and a one-row header.
  bool get hasCampLine => this == RollFormat.cocNotice;

  List<RollColumn> get columns => switch (this) {
        RollFormat.unitSample => [
            RollColumn('ONLINE REGT NO', 18.9, (c, _) => c.regtNo, needs: 'regt_no'),
            RollColumn('RANK', 7.1, (c, _) => c.rank),
            RollColumn('CADET NAME', 30.1, (c, _) => c.name),
            RollColumn('INSTITUTION', 16.3, (_, s) => s.institution),
            RollColumn('NAME OF UNIT', 16.1, (_, s) => s.unit),
            RollColumn('GOVT/PVT', 11.7, (_, s) => s.govtPvt),
            RollColumn("FATHER'S NAME", 23.9, (c, _) => _t(c, 'father_name'), needs: 'father_name'),
            RollColumn('HOME ADDRESS', 47.7, (c, _) => _address(c), needs: 'permanent_address'),
            RollColumn('DATE OF BIRTH', 12.6, (c, _) => _d(c.date('dob')), needs: 'dob'),
            RollColumn('DATE OF ENROL', 10.7, (c, _) => _d(c.date('enrolled_on')), needs: 'enrolled_on'),
            RollColumn('BLOOD GROUP', 8.7, (c, _) => _t(c, 'blood_group'), needs: 'blood_group'),
            RollColumn('EMAIL ID', 37.0, (c, _) => _t(c, 'email'), needs: 'email'),
            RollColumn('NO OF CAMPS ATTENDED', 12.6, (c, _) => c.text('camps_attended') ?? '0'),
            RollColumn('VEG/NON VEG', 9.7, (c, _) => _t(c, 'food'), needs: 'food'),
            RollColumn('Acc no.', 25.1, (c, _) => _t(c, 'account_no'), needs: 'account_no'),
            RollColumn('IFSC Code', 13.7, (c, _) => _t(c, 'ifsc'), needs: 'ifsc'),
            RollColumn('AADHAR NUMBER', 24.3, (c, _) => _t(c, 'aadhaar'), needs: 'aadhaar'),
            RollColumn('REMARKS', 12.0, (c, _) => _t(c, 'remarks')),
          ],
        RollFormat.cocNotice => [
            RollColumn('ONLINE REGT NO', 18.9, (c, _) => c.regtNo, needs: 'regt_no'),
            RollColumn('RANK', 7.1, (c, _) => c.rank),
            RollColumn('CADET NAME', 28.0, (c, _) => c.name),
            RollColumn('INSTITUTION', 14.0, (_, s) => s.institution),
            RollColumn('NAME OF UNIT', 14.0, (_, s) => s.unit),
            RollColumn('GOVT/PVT/FSFS', 11.7, (_, s) => s.govtPvt),
            RollColumn("FATHER'S NAME", 23.9, (c, _) => _t(c, 'father_name'), needs: 'father_name'),
            RollColumn('HOME ADDRESS', 40.0, (c, _) => _address(c), needs: 'permanent_address'),
            RollColumn('DATE OF BIRTH', 12.6, (c, _) => _d(c.date('dob')), needs: 'dob'),
            RollColumn('DATE OF ENROL', 10.7, (c, _) => _d(c.date('enrolled_on')), needs: 'enrolled_on'),
            RollColumn('BLOOD GROUP', 8.7, (c, _) => _t(c, 'blood_group'), needs: 'blood_group'),
            RollColumn('EMAIL ID', 34.0, (c, _) => _t(c, 'email'), needs: 'email'),
            RollColumn('MOB NO', 14.0, (c, _) => _t(c, 'mobile'), needs: 'mobile'),
            RollColumn('VEG/NON VEG', 9.7, (c, _) => _t(c, 'food'), needs: 'food'),
            RollColumn('AADHAAR NUMBER', 16.0, (c, _) => _t(c, 'aadhaar'), needs: 'aadhaar'),
            RollColumn('Acc no.', 20.0, (c, _) => _t(c, 'account_no'), needs: 'account_no'),
            RollColumn('IFSC Code', 13.7, (c, _) => _t(c, 'ifsc'), needs: 'ifsc'),
            RollColumn('BANK', 22.0, (c, _) => _t(c, 'bank_name'), needs: 'bank_name'),
          ],
        RollFormat.full => [
            for (final f in cadetFields)
              RollColumn(
                f.label,
                f.kind == FieldKind.multiline ? 40 : (f.label.length + 4).clamp(9, 30).toDouble(),
                (c, _) => switch (f.kind) {
                  FieldKind.date => _d(c.date(f.key)),
                  FieldKind.yesNo => c.data[f.key] == true ? 'Yes' : (c.data[f.key] == false ? 'No' : ''),
                  _ => _t(c, f.key),
                },
              ),
          ],
      };
}

/// SD before SW, then by regimental number (the order unit rolls use).
List<CadetRecord> rollOrder(Iterable<CadetRecord> cadets) =>
    cadets.toList()..sort((a, b) => a.wing != b.wing ? a.wing.compareTo(b.wing) : a.regtNo.compareTo(b.regtNo));

/// Cadets with an empty field the format needs: field label -> cadet names.
Map<String, List<String>> missingFor(RollFormat format, Iterable<CadetRecord> cadets) {
  final out = <String, List<String>>{};
  for (final col in format.columns) {
    final k = col.needs;
    if (k == null) continue;
    for (final c in cadets) {
      if ((c.text(k) ?? '').isEmpty) (out[col.header] ??= []).add(c.name);
    }
  }
  return out;
}

/// The roll as an Excel file. [title] goes in the first row, e.g.
/// "NOMINAL ROLL OF ALC V - NOV/DEC 2026".
Uint8List buildNominalRoll({
  required String title,
  required RollFormat format,
  required Iterable<CadetRecord> cadets,
  RollSettings settings = const RollSettings(),
  String camp = '',
}) {
  final cols = format.columns;
  final ordered = rollOrder(cadets);
  return buildRollXlsx(
    title: title,
    subtitle: format.hasCampLine ? 'CAMP  :  ${camp.trim()}' : null,
    singleHeader: format.hasCampLine,
    headers: ['SL NO', for (final c in cols) c.header],
    widths: [5.9, for (final c in cols) c.width],
    rows: [
      for (final (i, cadet) in ordered.indexed) ['${i + 1}', for (final c in cols) c.value(cadet, settings)],
    ],
  );
}

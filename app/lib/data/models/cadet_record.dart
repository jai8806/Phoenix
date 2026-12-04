/// One cadet's details as a unit office asks for them in a nominal roll.
/// Stored in `cadet_records`; only the ANO, CSUO and SUO can read them.
class CadetRecord {
  const CadetRecord({required this.id, required this.data});

  final String id;

  /// Column name -> value, as in the database.
  final Map<String, Object?> data;

  String get regtNo => (data['regt_no'] as String?) ?? '';
  String get name => (data['name'] as String?) ?? '';
  String get wing => (data['wing'] as String?) ?? 'SD';
  int get enrolYear => (data['enrol_year'] as num?)?.toInt() ?? 0;
  String get rank => (data['rank'] as String?) ?? 'CDT';
  String? text(String key) {
    final v = data[key];
    if (v == null) return null;
    final s = '$v'.trim();
    return s.isEmpty ? null : s;
  }

  DateTime? date(String key) {
    final v = data[key];
    return v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;
  }

  /// 1st / 2nd / 3rd year of NCC this academic year (starting in July).
  int nccYear(DateTime now) => (now.month >= 7 ? now.year : now.year - 1) - enrolYear + 1;

  CadetRecord copyWith(Map<String, Object?> changes) => CadetRecord(id: id, data: {...data, ...changes});
}

enum FieldKind { text, multiline, digits, date, choice, number, yesNo }

class CadetField {
  const CadetField(this.key, this.label, [this.kind = FieldKind.text, this.choices = const []]);
  final String key;
  final String label;
  final FieldKind kind;
  final List<String> choices;
}

/// Every editable detail, in the order of the unit's nominal roll sheet.
const cadetFields = <CadetField>[
  CadetField('regt_no', 'Regimental No.'),
  CadetField('rank', 'Rank', FieldKind.choice, ['CDT', 'LCPL', 'CPL', 'SGT', 'CQMS', 'CSM', 'JUO', 'SUO', 'CSUO']),
  CadetField('name', 'Name'),
  CadetField('wing', 'Wing', FieldKind.choice, ['SD', 'SW']),
  CadetField('enrol_year', 'Year of enrolment', FieldKind.number),
  CadetField('gender', 'Gender', FieldKind.choice, ['M', 'F']),
  CadetField('dob', 'Date of birth', FieldKind.date),
  CadetField('father_name', "Father's name (as per 10th marks card)"),
  CadetField('father_occupation', "Father's occupation"),
  CadetField('father_phone', "Father's phone", FieldKind.digits),
  CadetField('mother_name', "Mother's name (as per 10th marks card)"),
  CadetField('mother_occupation', "Mother's occupation"),
  CadetField('permanent_address', 'Permanent address', FieldKind.multiline),
  CadetField('temporary_address', 'Temporary address', FieldKind.multiline),
  CadetField('mobile', 'Mobile (WhatsApp)', FieldKind.digits),
  CadetField('email', 'Email'),
  CadetField('blood_group', 'Blood group', FieldKind.choice, ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']),
  CadetField('food', 'Veg / Non-Veg', FieldKind.choice, ['Veg', 'Non-Veg']),
  CadetField('department', 'Department'),
  CadetField('year_of_study', 'Year of study'),
  CadetField('semester', 'Class in which studying (e.g. SEM V)'),
  CadetField('height_cm', 'Height (cm)', FieldKind.number),
  CadetField('eye_colour', 'Colour of eyes'),
  CadetField('id_marks', 'Visible identification marks'),
  CadetField('swimmer', 'Swimmer', FieldKind.yesNo),
  CadetField('aadhaar', 'Aadhaar No.', FieldKind.digits),
  CadetField('pan', 'PAN No.'),
  CadetField('bank_name', 'Bank name'),
  CadetField('branch', 'Branch'),
  CadetField('account_no', 'Account number', FieldKind.digits),
  CadetField('account_holder', "Account holder's name"),
  CadetField('account_type', 'Type of account'),
  CadetField('ifsc', 'IFSC code'),
  CadetField('micr', 'MICR code', FieldKind.digits),
  CadetField('a_cert', 'A Certificate', FieldKind.yesNo),
  CadetField('a_grade', 'Grade in A Cert'),
  CadetField('b_cert', 'B Certificate', FieldKind.yesNo),
  CadetField('b_grade', 'Grade in B Cert'),
  CadetField('enrolled_on', 'Date of enrolment', FieldKind.date),
  CadetField('camps_attended', 'Camps attended', FieldKind.number),
  CadetField('remarks', 'Remarks', FieldKind.multiline),
];

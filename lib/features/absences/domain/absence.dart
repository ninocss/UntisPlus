enum AbsenceStatus { open, excused, unexcused, unknown }

class Absence {
  const Absence({
    required this.id,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.status,
    this.subject = '',
    this.reason = '',
    this.text = '',
    this.checked = false,
    this.sourceAccountId = '',
    this.sourceLabel = '',
    int? endDate,
  }) : endDate = endDate ?? date;

  final String id;
  final int date;

  /// Last day of a multi-day absence; equals [date] otherwise.
  final int endDate;
  final int startTime;
  final int endTime;
  final AbsenceStatus status;
  final String subject;
  final String reason;
  final String text;
  final bool checked;

  /// Profile the absence comes from; set while a merged account combines
  /// the absences of several profiles.
  final String sourceAccountId;
  final String sourceLabel;

  Absence withSource({required String accountId, required String label}) =>
      Absence(
        id: id,
        date: date,
        startTime: startTime,
        endTime: endTime,
        status: status,
        subject: subject,
        reason: reason,
        text: text,
        checked: checked,
        sourceAccountId: accountId,
        sourceLabel: label,
        endDate: endDate,
      );

  /// Reads JSON-RPC (`getTimetableWithAbsences`), class register REST
  /// (`/api/classreg/absences/students`) and cached absences. Excuse states
  /// arrive as flags or as free text in the school's language, often
  /// abbreviated (e.g. "entsch." / "nicht entsch.").
  factory Absence.fromJson(Map<String, dynamic> json) {
    final excuse = json['excuse'] is Map ? json['excuse'] as Map : const {};
    final checked = json['checked'] == true || json['isChecked'] == true;
    final excused =
        json['excused'] == true ||
        json['isExcused'] == true ||
        excuse['isExcused'] == true;
    final statusText =
        (json['status'] ?? json['excuseStatus'] ?? excuse['excuseStatus'] ?? '')
            .toString()
            .toLowerCase()
            .trim();
    bool mentions(List<String> words) => words.any(statusText.contains);
    final status = statusText == 'unknown'
        ? AbsenceStatus.unknown
        : mentions(const [
            'unentsch',
            'nicht entsch',
            'unexcused',
            'not excused',
            'non excus',
            'non just',
            'injustif',
            'sin justif',
            'no justif',
          ])
        ? AbsenceStatus.unexcused
        : excused
        ? AbsenceStatus.excused
        : mentions(const ['entsch', 'excused', 'justif'])
        ? AbsenceStatus.excused
        : mentions(const ['open', 'offen', 'ouvert', 'abiert', 'pending'])
        ? AbsenceStatus.open
        : checked
        ? AbsenceStatus.unexcused
        : statusText.isNotEmpty
        ? AbsenceStatus.unknown
        : AbsenceStatus.open;
    final date =
        (json['date'] as num?)?.toInt() ??
        (json['startDate'] as num?)?.toInt() ??
        0;
    final endDate = (json['endDate'] as num?)?.toInt() ?? date;
    final start = (json['startTime'] as num?)?.toInt() ?? 0;
    final end = (json['endTime'] as num?)?.toInt() ?? 0;
    final rawId = json['id'] ?? json['absenceId'];
    return Absence(
      id: rawId?.toString() ?? '$date|$start|$end',
      date: date,
      startTime: start,
      endTime: end,
      status: status,
      subject:
          (json['subject'] ?? json['subjectName'] ?? json['subjectId'] ?? '')
              .toString(),
      reason: (json['reason'] ?? json['absenceReason'] ?? '').toString(),
      text: (json['text'] ?? json['remark'] ?? json['user'] ?? '').toString(),
      checked: checked,
      sourceAccountId: json['sourceAccountId']?.toString() ?? '',
      sourceLabel: json['sourceLabel']?.toString() ?? '',
      endDate: endDate < date ? date : endDate,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    if (endDate != date) 'endDate': endDate,
    'startTime': startTime,
    'endTime': endTime,
    'status': status.name,
    'subject': subject,
    'reason': reason,
    'text': text,
    'checked': checked,
    if (sourceAccountId.isNotEmpty) 'sourceAccountId': sourceAccountId,
    if (sourceLabel.isNotEmpty) 'sourceLabel': sourceLabel,
  };
}

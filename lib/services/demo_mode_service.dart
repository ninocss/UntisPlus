import '../core/time_utils.dart';
import '../features/absences/domain/absence.dart';

class DemoModeService {
  static const int demoPersonType = 5;
  static const int demoPersonId = 999001;

  static Map<int, List<dynamic>> buildWeek(
    DateTime monday, {
    String locale = 'en',
  }) {
    final mon = DateTime(monday.year, monday.month, monday.day);
    final tue = mon.add(const Duration(days: 1));
    final wed = mon.add(const Duration(days: 2));
    final thu = mon.add(const Duration(days: 3));
    final fri = mon.add(const Duration(days: 4));

    return {
      0: [
        _lesson(
          mon,
          800,
          845,
          'MA',
          _subjectName('MA', locale),
          'Olivia Carter',
          'A101',
        ),
        _lesson(
          mon,
          850,
          935,
          'MA',
          _subjectName('MA', locale),
          'Olivia Carter',
          'A101',
        ),
        _lesson(
          mon,
          945,
          1030,
          'DE',
          _subjectName('DE', locale),
          'Daniel Reed',
          'Language Room',
        ),
        _lesson(
          mon,
          1035,
          1120,
          'EN',
          _subjectName('EN', locale),
          'Emily Miller',
          'English Studio',
        ),
        _lesson(
          mon,
          1035,
          1120,
          'IF',
          _subjectName('IF', locale),
          'Noah Bennett',
          'Tech Lab 3',
        ),
        _lesson(
          mon,
          1130,
          1215,
          'CH',
          _subjectName('CH', locale),
          'Dr. Harper',
          'Science Lab 1',
        ),
        _lesson(
          mon,
          1225,
          1310,
          'SP',
          _subjectName('SP', locale),
          'Coach Jordan',
          'Hall 2',
        ),
        _lesson(
          mon,
          1320,
          1405,
          'GE',
          _subjectName('GE', locale),
          'Marcus Hill',
          'History Hall',
          code: 'cancelled',
        ),
      ],
      1: [
        _lesson(
          tue,
          800,
          845,
          'BI',
          _subjectName('BI', locale),
          'Sophia Nguyen',
          'Science Lab 2',
        ),
        _lesson(
          tue,
          850,
          935,
          'BI',
          _subjectName('BI', locale),
          'Sophia Nguyen',
          'Science Lab 2',
        ),
        _lesson(
          tue,
          945,
          1030,
          'PH',
          _subjectName('PH', locale),
          'Dr. Ellis',
          'A210',
        ),
        _lesson(
          tue,
          1035,
          1120,
          'FR',
          _subjectName('FR', locale),
          'Claire Dubois',
          'C205',
        ),
        _lesson(
          tue,
          1135,
          1220,
          'KU',
          _subjectName('KU', locale),
          'Ava Collins',
          'Art Studio',
        ),
        _lesson(
          tue,
          1225,
          1310,
          'MU',
          _subjectName('MU', locale),
          'Maya Brooks',
          'Music Room',
          code: 'cancelled',
        ),
      ],
      2: [
        _lesson(
          wed,
          800,
          845,
          'EN',
          _subjectName('EN', locale),
          'Emily Miller',
          'English Studio',
        ),
        _lesson(
          wed,
          850,
          935,
          'MA',
          _subjectName('MA', locale),
          'Olivia Carter',
          'A101',
        ),
        _lesson(
          wed,
          945,
          1030,
          'PH',
          _subjectName('PH', locale),
          'Dr. Ellis',
          'A210',
        ),
        _lesson(
          wed,
          1035,
          1120,
          'PH',
          _subjectName('PH', locale),
          'Dr. Ellis',
          'A210',
        ),
        _lesson(
          wed,
          1135,
          1220,
          'DE',
          _subjectName('DE', locale),
          'Daniel Reed',
          'Language Room',
        ),
        _lesson(
          wed,
          1225,
          1310,
          'GE',
          _subjectName('GE', locale),
          'Marcus Hill',
          'History Hall',
        ),
        _lesson(
          wed,
          1320,
          1405,
          'IF',
          _subjectName('IF', locale),
          'Noah Bennett',
          'Tech Lab 3',
        ),
        _lesson(
          wed,
          1320,
          1405,
          'FO',
          _subjectName('FO', locale),
          'Emma Foster',
          'C006',
        ),
        _lesson(
          wed,
          1410,
          1455,
          'CH',
          _subjectName('CH', locale),
          'Dr. Harper',
          'Science Lab 1',
          code: 'cancelled',
        ),
      ],
      3: [
        _lesson(
          thu,
          800,
          845,
          'MA',
          _subjectName('MA', locale),
          'Olivia Carter',
          'A101',
        ),
        _lesson(
          thu,
          850,
          935,
          'EN',
          _subjectName('EN', locale),
          'Emily Miller',
          'English Studio',
        ),
        _lesson(
          thu,
          945,
          1030,
          'DE',
          _subjectName('DE', locale),
          'Daniel Reed',
          'Language Room',
        ),
        _lesson(
          thu,
          1035,
          1120,
          'GE',
          _subjectName('GE', locale),
          'Marcus Hill',
          'History Hall',
        ),
        _lesson(
          thu,
          1135,
          1220,
          'SP',
          _subjectName('SP', locale),
          'Coach Jordan',
          'Athletics Field',
        ),
        _lesson(
          thu,
          1225,
          1310,
          'SP',
          _subjectName('SP', locale),
          'Coach Jordan',
          'Athletics Field',
        ),
        _lesson(
          thu,
          1320,
          1405,
          'KU',
          _subjectName('KU', locale),
          'Ava Collins',
          'Art Studio',
        ),
      ],
      4: [
        _lesson(
          fri,
          800,
          845,
          'BI',
          _subjectName('BI', locale),
          'Sophia Nguyen',
          'Science Lab 2',
        ),
        _lesson(
          fri,
          850,
          935,
          'CH',
          _subjectName('CH', locale),
          'Dr. Harper',
          'Science Lab 1',
        ),
        _lesson(
          fri,
          945,
          1030,
          'IF',
          _subjectName('IF', locale),
          'Noah Bennett',
          'Tech Lab 3',
        ),
        _lesson(
          fri,
          1035,
          1120,
          'EN',
          _subjectName('EN', locale),
          'Emily Miller',
          'English Studio',
        ),
        _lesson(
          fri,
          1135,
          1220,
          'SO',
          _subjectName('SO', locale),
          'Hannah Price',
          'Civics Room',
        ),
        _lesson(
          fri,
          1225,
          1310,
          'KL',
          _subjectName('KL', locale),
          'Daniel Reed',
          'Language Room',
          code: 'cancelled',
        ),
      ],
    };
  }

  /// A few absences of the current school year for demo mode.
  static List<Absence> demoAbsences({DateTime? now}) {
    final today = now ?? DateTime.now();
    int daysAgo(int days) =>
        untisDateInt(today.subtract(Duration(days: days)));
    return [
      Absence(
        id: 'demo-absence-1',
        date: daysAgo(3),
        startTime: 800,
        endTime: 935,
        status: AbsenceStatus.open,
        subject: 'Mathematik',
      ),
      Absence(
        id: 'demo-absence-2',
        date: daysAgo(17),
        startTime: 800,
        endTime: 1300,
        status: AbsenceStatus.excused,
        reason: 'Krankheit',
      ),
      Absence(
        id: 'demo-absence-3',
        date: daysAgo(40),
        startTime: 1145,
        endTime: 1230,
        status: AbsenceStatus.unexcused,
        subject: 'Sport',
      ),
    ];
  }

  static List<Map<String, dynamic>> demoExams({String locale = 'de'}) {
    final now = DateTime.now();
    final y = now.year;
    return [
      {
        'subject': _copy(
          locale,
          de: 'Mathematik',
          en: 'Mathematics',
          fr: 'Mathématiques',
          es: 'Matemáticas',
        ),
        'examType': _copy(
          locale,
          de: 'Klausur',
          en: 'Midterm exam',
          fr: 'Examen',
          es: 'Examen parcial',
        ),
        'date': untisDateInt(
          DateTime(y, now.month, now.day).add(const Duration(days: 3)),
        ),
        'description': _copy(
          locale,
          de: 'Funktionen, Ableitungen und Kurvendiskussion.',
          en: 'Functions, derivatives, and graph analysis.',
          fr: 'Fonctions, dérivées et étude de courbes.',
          es: 'Funciones, derivadas y análisis de gráficas.',
        ),
      },
      {
        'subject': _copy(
          locale,
          de: 'Englisch',
          en: 'English Language Arts',
          fr: 'Anglais',
          es: 'Inglés',
        ),
        'examType': _copy(
          locale,
          de: 'Vokabeltest',
          en: 'Vocabulary quiz',
          fr: 'Contrôle de vocabulaire',
          es: 'Prueba de vocabulario',
        ),
        'date': untisDateInt(
          DateTime(y, now.month, now.day).add(const Duration(days: 8)),
        ),
        'description': _copy(
          locale,
          de: 'Einheit 6: argumentatives Schreiben und Leseverständnis.',
          en: 'Unit 6: persuasive writing and reading comprehension.',
          fr: 'Unité 6 : écriture argumentative et compréhension écrite.',
          es: 'Unidad 6: escritura argumentativa y comprensión lectora.',
        ),
      },
      {
        'subject': _copy(
          locale,
          de: 'Biologie',
          en: 'Biology',
          fr: 'Biologie',
          es: 'Biología',
        ),
        'examType': _copy(
          locale,
          de: 'Laborprüfung',
          en: 'Lab assessment',
          fr: 'Évaluation de laboratoire',
          es: 'Evaluación de laboratorio',
        ),
        'date': untisDateInt(
          DateTime(y, now.month, now.day).add(const Duration(days: 12)),
        ),
        'description': _copy(
          locale,
          de: 'Mikroskopiebericht und Analyse der Zellstruktur.',
          en: 'Microscopy report and cell structure analysis.',
          fr: 'Compte rendu de microscopie et analyse de la structure cellulaire.',
          es: 'Informe de microscopía y análisis de la estructura celular.',
        ),
      },
    ];
  }

  /// Returns the same shape as [HomeworkService.fetchHomeworkAndNotes].
  /// Keeping demo data in the WebUntis-shaped model means every consumer uses
  /// its normal rendering and interaction path without needing an account.
  static Map<String, List<Map<String, dynamic>>> buildHomeworkAndNotes(
    DateTime monday, {
    String locale = 'de',
  }) {
    final week = buildWeek(monday, locale: locale);
    final math = Map<String, dynamic>.from(week[0]!.first as Map);
    final english = Map<String, dynamic>.from(week[2]!.first as Map);
    final chemistry = Map<String, dynamic>.from(week[4]![1] as Map);

    return {
      'homeworks': [
        {
          'id': 9001,
          'lessonId': math['id'],
          'text': _copy(
            locale,
            de: 'Übung 5 auf Seite 12 bearbeiten.',
            en: 'Complete exercise 5 on page 12.',
            fr: 'Faire l’exercice 5 à la page 12.',
            es: 'Completar el ejercicio 5 de la página 12.',
          ),
          'dueDate': math['date'],
          'isDone': false,
          '_lesson': math,
        },
        {
          'id': 9002,
          'lessonId': english['id'],
          'text': _copy(
            locale,
            de: 'Die Vokabeln für die nächste Stunde wiederholen.',
            en: 'Review the vocabulary for the next lesson.',
            fr: 'Réviser le vocabulaire pour le prochain cours.',
            es: 'Repasar el vocabulario para la próxima clase.',
          ),
          'dueDate': english['date'],
          'isDone': false,
          '_lesson': english,
        },
        {
          'id': 9003,
          'lessonId': chemistry['id'],
          'text': _copy(
            locale,
            de: 'Das Laborprotokoll fertigstellen.',
            en: 'Finish the lab report.',
            fr: 'Terminer le compte rendu de laboratoire.',
            es: 'Terminar el informe de laboratorio.',
          ),
          'dueDate': chemistry['date'],
          'isDone': false,
          '_lesson': chemistry,
        },
      ],
      'lessonNotes': [
        {
          'id': 9101,
          'lessonId': math['id'],
          'date': math['date'],
          'text': _copy(
            locale,
            de: 'Arbeitsblatt in der Stunde ausgeteilt.',
            en: 'Worksheet handed out during the lesson.',
            fr: 'Fiche distribuée pendant le cours.',
            es: 'Hoja de ejercicios entregada durante la clase.',
          ),
          '_lesson': math,
        },
        {
          'id': 9102,
          'lessonId': chemistry['id'],
          'date': chemistry['date'],
          'text': _copy(
            locale,
            de: 'Für den Versuch bitte Schutzbrille mitbringen.',
            en: 'Bring safety goggles for the experiment.',
            fr: 'Apporter des lunettes de protection pour l’expérience.',
            es: 'Traer gafas de seguridad para el experimento.',
          ),
          '_lesson': chemistry,
        },
      ],
    };
  }

  /// Locally supplied notification payloads follow the public WebUntis
  /// response format and therefore use the standard notification mapper.
  static List<Map<String, dynamic>> demoNotifications({String locale = 'de'}) {
    final today = DateTime.now();
    return [
      {
        'id': 'demo-notice-1',
        'title': _copy(
          locale,
          de: 'Willkommen bei Untis+',
          en: 'Welcome to Untis+',
          fr: 'Bienvenue dans Untis+',
          es: 'Te damos la bienvenida a Untis+',
        ),
        'message': _copy(
          locale,
          de: 'Im Demo-Modus werden alle Funktionen mit lokalen Beispieldaten gezeigt.',
          en: 'Demo mode shows every feature using local sample data.',
          fr: 'Le mode démo présente toutes les fonctions avec des données locales.',
          es: 'El modo demo muestra todas las funciones con datos locales de ejemplo.',
        ),
        'date': untisDateInt(today),
        'author': 'Untis+',
      },
      {
        'id': 'demo-notice-2',
        'title': _copy(
          locale,
          de: 'Stundenplan aktualisiert',
          en: 'Timetable updated',
          fr: 'Emploi du temps mis à jour',
          es: 'Horario actualizado',
        ),
        'message': _copy(
          locale,
          de: 'Der Chemieunterricht am Freitag findet regulär statt.',
          en: 'Friday’s chemistry lesson will take place as scheduled.',
          fr: 'Le cours de chimie du vendredi aura lieu comme prévu.',
          es: 'La clase de química del viernes tendrá lugar según lo previsto.',
        ),
        'date': untisDateInt(today.subtract(const Duration(days: 1))),
        'author': _copy(
          locale,
          de: 'Sekretariat',
          en: 'School office',
          fr: 'Secrétariat',
          es: 'Secretaría',
        ),
      },
    ];
  }

  /// Demo inbox messages shaped like the WebUntis messages REST endpoint so
  /// the full-message detail view and attachment list are explorable without
  /// a school login. Attachments are metadata only (`isDemo`).
  static List<Map<String, dynamic>> demoInboxNotifications({
    String locale = 'de',
  }) {
    final today = DateTime.now();
    final sender = {
      'displayName': 'Schulverwaltung',
      'name': 'Schulverwaltung',
    };
    return [
      {
        'id': 'demo-inbox-1',
        'title': 'Exkursion ins Technikmuseum',
        'contentPreview':
            'Vom 20. bis 22. Oktober fahren die Jahrgangsstufen ...',
        'content':
            '<p>Vom <strong>20. bis 22. Oktober</strong> fahren die Jahrgänge 9 und 10 auf die '
            'große Exkursion ins Technikmuseum.</p><p>Treffpunkt ist um 07:30 Uhr am Haupteingang. '
            'Bitte bringt euer unterschriebenes Formular sowie ausreichend Verpflegung mit.</p>',
        'sender': sender,
        'sentDateTime': today
            .subtract(const Duration(days: 2))
            .toIso8601String(),
        'attachments': [
          {'fileId': 91001, 'name': 'Einverstaendnisbogen.pdf', 'size': 128000},
          {'fileId': 91002, 'name': 'Programmplan.png', 'size': 890000},
        ],
      },
      {
        'id': 'demo-inbox-2',
        'title': 'Neue Öffnungszeiten der Bibliothek',
        'contentPreview': 'Ab nächster Woche gelten neue Öffnungszeiten ...',
        'content':
            '<p>Ab nächster Woche gelten neue Öffnungszeiten für die Schulbibliothek:</p>'
            '<ul><li>Montag – Donnerstag: 08:00 – 16:00 Uhr</li>'
            '<li>Freitag: 08:00 – 13:00 Uhr</li></ul>',
        'sender': {'displayName': 'Bibliothek', 'name': 'Bibliothek'},
        'sentDateTime': today
            .subtract(const Duration(days: 5))
            .toIso8601String(),
        'attachments': [
          {'fileId': 92001, 'name': 'Oeffnungszeiten.pdf', 'size': 24000},
          {'fileId': 92002, 'name': 'Ausleihordnung.pdf', 'size': 43000},
          {'fileId': 92003, 'name': 'Neue-Medien.pdf', 'size': 51000},
        ],
      },
    ];
  }

  static List<Map<String, dynamic>> demoClasses() => const [
    {'id': 999001, 'name': 'Demo 10A', 'longName': 'Demo-Klasse 10A'},
    {'id': 999002, 'name': 'Demo 10B', 'longName': 'Demo-Klasse 10B'},
    {'id': 999003, 'name': 'Demo Q1', 'longName': 'Demo-Jahrgang Q1'},
  ];

  static List<String> demoFreeRooms(int rangeIndex) {
    const rooms = [
      ['A102', 'B201', 'Bibliothek'],
      ['A102', 'C104', 'Medienraum'],
      ['B201', 'Sporthalle klein'],
      ['C104', 'Musikraum'],
    ];
    return List<String>.from(rooms[rangeIndex % rooms.length]);
  }

  static List<Map<String, dynamic>> demoRooms() => const [
    {'id': 888001, 'name': 'A102', 'longName': 'Raum A102', 'building': 'Haus A'},
    {'id': 888002, 'name': 'B201', 'longName': 'Physiksaal B201', 'building': 'Haus B'},
    {'id': 888003, 'name': 'C104', 'longName': 'Chemieraum C104', 'building': 'Haus C'},
    {'id': 888004, 'name': 'Bibliothek', 'longName': 'Schulbibliothek', 'building': 'Zentral'},
    {'id': 888005, 'name': 'Medienraum', 'longName': 'Informatik-Labor', 'building': 'Haus B'},
    {'id': 888006, 'name': 'Musikraum', 'longName': 'Musiksaal M1', 'building': 'Haus C'},
    {'id': 888007, 'name': 'Sporthalle', 'longName': 'Sporthalle groß', 'building': 'Sport'},
  ];

  static List<dynamic> demoRoomLessons({
    required int roomId,
    required DateTime date,
  }) {
    final d = untisDateInt(date);
    switch (roomId) {
      case 888001:
        return [
          {
            'date': d,
            'startTime': 755,
            'endTime': 840,
            'su': [{'name': 'Mathe'}],
            'te': [{'name': 'Müller'}],
            'kl': [{'name': '10A'}],
          },
          {
            'date': d,
            'startTime': 945,
            'endTime': 1030,
            'su': [{'name': 'Deutsch'}],
            'te': [{'name': 'Becker'}],
            'kl': [{'name': '10B'}],
          },
        ];
      case 888002:
        return [
          {
            'date': d,
            'startTime': 845,
            'endTime': 930,
            'su': [{'name': 'Physik'}],
            'te': [{'name': 'Schmidt'}],
            'kl': [{'name': 'Q1'}],
          },
        ];
      case 888003:
        return [
          {
            'date': d,
            'startTime': 1045,
            'endTime': 1130,
            'su': [{'name': 'Chemie'}],
            'te': [{'name': 'Wagner'}],
            'kl': [{'name': '10A'}],
          },
        ];
      default:
        return const <dynamic>[];
    }
  }

  static List<Map<String, dynamic>> demoTeachers() => const [
    {'id': 777001, 'name': 'BEC', 'foreName': 'Anna', 'longName': 'Becker'},
    {'id': 777002, 'name': 'MUE', 'foreName': 'Thomas', 'longName': 'Müller'},
    {'id': 777003, 'name': 'SCH', 'foreName': 'Sarah', 'longName': 'Schmidt'},
    {'id': 777004, 'name': 'WAG', 'foreName': 'Michael', 'longName': 'Wagner'},
  ];

  static List<dynamic> demoTeacherLessons({
    required int teacherId,
    required DateTime date,
  }) {
    final d = untisDateInt(date);
    switch (teacherId) {
      case 777001: // Becker
        return [
          {
            'date': d,
            'startTime': 945,
            'endTime': 1030,
            'su': [{'name': 'Deutsch'}],
            'ro': [{'name': 'A102'}],
          },
        ];
      case 777002: // Müller
        return [
          {
            'date': d,
            'startTime': 755,
            'endTime': 840,
            'su': [{'name': 'Mathe'}],
            'ro': [{'name': 'A102'}],
          },
        ];
      case 777003: // Schmidt
        return [
          {
            'date': d,
            'startTime': 845,
            'endTime': 930,
            'su': [{'name': 'Physik'}],
            'ro': [{'name': 'B201'}],
          },
        ];
      case 777004: // Wagner
        return [
          {
            'date': d,
            'startTime': 1045,
            'endTime': 1130,
            'su': [{'name': 'Chemie'}],
            'ro': [{'name': 'C104'}],
          },
        ];
      default:
        return const <dynamic>[];
    }
  }

  static Map<String, dynamic> _lesson(
    DateTime date,
    int startTime,
    int endTime,
    String subjectShort,
    String subjectLong,
    String teacher,
    String room, {
    String code = '',
  }) {
    final id = untisDateInt(date) * 10000 + startTime;
    return {
      'id': id,
      'lsid': id,
      'date': untisDateInt(date),
      'startTime': startTime,
      'endTime': endTime,
      '_subjectShort': subjectShort,
      '_subjectLong': subjectLong,
      '_teacher': teacher,
      '_room': room,
      'su': [
        {'name': subjectShort, 'longname': subjectLong},
      ],
      'code': code,
      'lstext': '',
      'homework': '',
    };
  }

  static String _subjectName(String code, String locale) {
    final normalized = locale.toLowerCase();
    final lang = const {'de', 'en', 'fr', 'es', 'el'}.contains(normalized)
        ? normalized
        : 'de';

    const map = <String, Map<String, String>>{
      'MA': {
        'de': 'Mathematik',
        'en': 'Mathematics',
        'fr': 'Mathematiques',
        'es': 'Matematicas',
        'el': 'Μαθηματικά',
      },
      'DE': {
        'de': 'Deutsch',
        'en': 'German Language',
        'fr': 'Allemand',
        'es': 'Aleman',
        'el': 'Γερμανικά',
      },
      'EN': {
        'de': 'Englisch',
        'en': 'English Language Arts',
        'fr': 'Anglais',
        'es': 'Ingles',
        'el': 'Αγγλικά',
      },
      'IF': {
        'de': 'Informatik',
        'en': 'Computer Science',
        'fr': 'Informatique',
        'es': 'Informatica',
        'el': 'Πληροφορική',
      },
      'CH': {
        'de': 'Chemie',
        'en': 'Chemistry',
        'fr': 'Chimie',
        'es': 'Quimica',
        'el': 'Χημεία',
      },
      'SP': {
        'de': 'Sport',
        'en': 'Physical Education',
        'fr': 'Sport',
        'es': 'Educacion Fisica',
        'el': 'Γυμναστική',
      },
      'GE': {
        'de': 'Geschichte',
        'en': 'History',
        'fr': 'Histoire',
        'es': 'Historia',
        'el': 'Ιστορία',
      },
      'BI': {
        'de': 'Biologie',
        'en': 'Biology',
        'fr': 'Biologie',
        'es': 'Biologia',
        'el': 'Βιολογία',
      },
      'PH': {
        'de': 'Physik',
        'en': 'Physics',
        'fr': 'Physique',
        'es': 'Fisica',
        'el': 'Φυσική',
      },
      'FR': {
        'de': 'Franzosisch',
        'en': 'French',
        'fr': 'Francais',
        'es': 'Frances',
        'el': 'Γαλλικά',
      },
      'KU': {
        'de': 'Kunst',
        'en': 'Art',
        'fr': 'Arts plastiques',
        'es': 'Arte',
        'el': 'Καλλιτεχνικά',
      },
      'MU': {
        'de': 'Musik',
        'en': 'Music',
        'fr': 'Musique',
        'es': 'Musica',
        'el': 'Μουσική',
      },
      'FO': {
        'de': 'Forderung',
        'en': 'Enrichment Seminar',
        'fr': 'Approfondissement',
        'es': 'Refuerzo Avanzado',
        'el': 'Ενισχυτική Διδασκαλία',
      },
      'SO': {
        'de': 'Sozialkunde',
        'en': 'Social Studies',
        'fr': 'Sciences sociales',
        'es': 'Ciencias Sociales',
        'el': 'Κοινωνικές Επιστήμες',
      },
      'KL': {
        'de': 'Klassenleiterstunde',
        'en': 'Advisory Period',
        'fr': 'Heure de professeur principal',
        'es': 'Hora de tutor',
        'el': 'Ώρα υπευθύνου τμήματος',
      },
    };

    return map[code]?[lang] ?? map[code]?['de'] ?? code;
  }

  static String _copy(
    String locale, {
    required String de,
    required String en,
    required String fr,
    required String es,
  }) => switch (locale.toLowerCase()) {
    'en' => en,
    'fr' => fr,
    'es' => es,
    _ => de,
  };
}

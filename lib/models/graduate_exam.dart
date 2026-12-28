import 'course.dart';
import 'periods.dart';
import 'teaching_calendar.dart';

class GraduateExam {
  const GraduateExam(
    this.name,
    this.code,
    this.date,
    this.start,
    this.end,
    this.location,
    this.seat,
  );

  final String name, code, location, seat;
  final DateTime date;
  final int start, end;
  String get key => '${code.isEmpty ? name : code}:${calendarDateKey(date)}';
  String get time => '${clockLabel(start)}–${clockLabel(end)}';
  String get venue => [
        formatExamLocation(location),
        if (seat.isNotEmpty) '座位 $seat',
      ].where((value) => value.isNotEmpty).join(' · ');

  Course? match(List<Course> courses) {
    String normalize(String value) => value.replaceAll(RegExp(r'\s+'), '');
    final exactCode = code.isEmpty
        ? <Course>[]
        : courses
            .where((course) =>
                course.courseCode.trim().toUpperCase() == code.toUpperCase())
            .toList();
    final candidates = exactCode.isNotEmpty
        ? exactCode
        : courses.where((course) => normalize(course.name) == normalize(name));
    final matches = {
      for (final course in candidates) course.courseIdentity: course
    };
    return matches.length == 1 ? matches.values.single : null;
  }

  // A single date can contain make-up lessons with a different source weekday.
  void overlayOn(List<Course> lessons, Course entry,
      {required bool singleDay}) {
    lessons.removeWhere((lesson) =>
        (singleDay || lesson.weekday == entry.weekday) &&
        !lesson.id.startsWith('exam:') &&
        lesson.courseIdentity == entry.courseIdentity &&
        lesson.startMinutes < end &&
        start < lesson.endMinutes);
    lessons.add(entry);
  }

  Course asCourse(List<Course> courses) {
    final course = match(courses);
    return Course(
      id: 'exam:$key',
      name: course?.name ?? name,
      teacher: '',
      location: venue,
      time: time,
      weekday: date.weekday,
      startHour: start ~/ 60,
      startMinute: start % 60,
      endHour: end ~/ 60,
      endMinute: end % 60,
      activeWeeks: const [],
      rawWeekText: '',
      courseIdentity:
          course?.courseIdentity ?? 'exam:${code.isEmpty ? name : code}',
      courseCode: code,
    );
  }

  Map<String, Object> toJson() => {
        'name': name,
        'code': code,
        'date': calendarDateKey(date),
        'time': time,
        'location': location,
        'seat': seat,
      };

  static GraduateExam? parse(Map row) {
    String field(String key) =>
        row[key] is String ? (row[key] as String).trim() : '';
    final name = field('name');
    final dateText = field('date');
    final timeText = field('time');
    final startText = field('start');
    final endText = field('end');
    final datePattern = RegExp(
        r'(?<!\d)(20\d{2}|2100)(?:\s*[-./年]\s*)?(\d{2}|\d(?=\s*[-./月]))(?:\s*[-./月]\s*)?(\d{1,2})(?!\d)');
    final dateFields = [dateText, timeText, startText, endText];
    final dates = dateFields
        .expand(datePattern.allMatches)
        .map((match) =>
            (int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!)))
        .toSet();
    if (name.isEmpty || dates.length != 1) return null;
    final (year, month, dateNumber) = dates.single;
    final date = DateTime(year, month, dateNumber);
    if (date.month != month || date.day != dateNumber) return null;

    final clock =
        RegExp(r'(?<!\d)(\d{1,2})\s*[:：时]\s*(\d{2})(?::\d{2})?(?!\d)');
    int? minute(Match match) {
      final hour = int.parse(match[1]!);
      final minute = int.parse(match[2]!);
      return hour < 24 && minute < 60 ? hour * 60 + minute : null;
    }

    int? fieldMinute(String value) {
      final clean = value.replaceAll(datePattern, '').trim();
      final match = clock.firstMatch(clean);
      if (match != null) return minute(match);
      if (!RegExp(r'^\d{3,4}$').hasMatch(clean)) return null;
      final number = int.parse(clean);
      return number ~/ 100 < 24 && number % 100 < 60
          ? number ~/ 100 * 60 + number % 100
          : null;
    }

    int? start = fieldMinute(startText);
    int? end = fieldMinute(endText);
    if (start == null || end == null) {
      for (final value in [timeText, dateText]) {
        final times =
            clock.allMatches(value.replaceAll(datePattern, '')).toList();
        if (times.length != 2) continue;
        start = minute(times.first);
        end = minute(times.last);
        if (start != null && end != null && end > start) break;
      }
    }
    if (start == null || end == null || end <= start) return null;
    return GraduateExam(
      name,
      field('code'),
      date,
      start,
      end,
      field('location'),
      field('seat'),
    );
  }
}

/// Format imported and cached locations alike, preserving room identifiers.
String formatExamLocation(String location) {
  final withoutSuffix = location
      .trim()
      .replaceFirst(RegExp(r'\s*[-－–—]\s*20\d{2}(?:0[1-9]|1[0-2])$'), '');
  const buildings = {
    'XSY': '新上院',
    'JYL': '教一楼',
    'CRQL': '陈瑞球楼',
    'GCG': '工程馆',
    'XQJXL': '西区教学楼',
    'DSY': '东上院',
    'DZY': '东中院',
    'DXY': '东下院',
  };
  return withoutSuffix.replaceAllMapped(
    RegExp(
        r'(^|[^a-zA-Z0-9])'
        '(${buildings.keys.join('|')})'
        r'(?![a-zA-Z](?!\d))',
        caseSensitive: false),
    (match) => '${match[1]}${buildings[match[2]!.toUpperCase()]}',
  );
}

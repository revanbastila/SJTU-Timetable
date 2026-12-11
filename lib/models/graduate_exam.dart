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
        location,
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
    final day = RegExp(r'(\d{4})\s*[-./年]\s*(\d{1,2})\s*[-./月]\s*(\d{1,2})')
        .firstMatch('$dateText $timeText');
    if (name.isEmpty || day == null) return null;
    final year = int.parse(day[1]!);
    final month = int.parse(day[2]!);
    final dateNumber = int.parse(day[3]!);
    final date = DateTime(year, month, dateNumber);
    if (year < 2000 ||
        year > 2100 ||
        date.month != month ||
        date.day != dateNumber) {
      return null;
    }
    final times = RegExp(r'(\d{1,2})[:：](\d{2})(?::\d{2})?')
        .allMatches('$dateText $timeText')
        .toList();
    if (times.length != 2) return null;
    int minute(Match match) {
      final hour = int.parse(match[1]!);
      final minute = int.parse(match[2]!);
      return hour < 24 && minute < 60 ? hour * 60 + minute : -1;
    }

    final start = minute(times.first);
    final end = minute(times.last);
    if (start < 0 || end <= start) return null;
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

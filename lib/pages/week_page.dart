import 'dart:math' as math;

import '../models/app_theme.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/course.dart';
import '../models/graduate_exam.dart';
import '../models/teaching_calendar.dart';
import '../models/periods.dart';
import '../models/semester_timetable.dart';
import '../models/week_rules.dart';
import '../state/app_controller.dart';
import 'course_detail_page.dart';

/// Match civil dates rather than highlighting the same weekday in every week.
int? weekdayInDisplayedWeek(DateTime today, DateTime monday) {
  final date = calendarCivilDate(today);
  final offset = date.difference(calendarCivilDate(monday)).inDays;
  return offset >= 0 && offset < 7 ? date.weekday : null;
}

class WeekPage extends StatelessWidget {
  const WeekPage({super.key, required this.app});
  final AppController app;
  static const _days = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: app,
        builder: (context, _) {
          final currentWeek = app.currentAcademicWeekInTerm;
          final dynamicDisplay = app.dynamicWeekDisplay;
          final markerStyle = TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.primary,
          );
          double textWidth(String value, TextStyle style) {
            final painter = TextPainter(
              text: TextSpan(text: value, style: style),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout();
            final width = painter.width;
            painter.dispose();
            return width;
          }

          final numberWidth = textWidth(
            '第 ${app.totalWeeks} 周',
            const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          );
          final examWidth = textWidth('（考试周）', markerStyle);
          final currentWidth = textWidth('（本周）', markerStyle);
          final screenWidth = MediaQuery.sizeOf(context).width > 0
              ? MediaQuery.sizeOf(context).width
              : View.of(context).physicalSize.width /
                  View.of(context).devicePixelRatio;
          final monday = mondayForAcademicWeek(app.termStart, app.selectedWeek);
          final sunday = monday.add(const Duration(days: 6));
          final semester = app.currentSemester;
          final examWeek =
              dynamicDisplay && app.examWeeks.contains(app.selectedWeek);
          final List<GraduateExam> exams = dynamicDisplay
              ? [
                  for (var day = 0; day < 7; day++)
                    ...app.examsForDate(
                      DateTime(monday.year, monday.month, monday.day + day),
                    ),
                ]
              : [];
          final visible = dynamicDisplay
              ? app
                  .effectiveCoursesForWeek(app.selectedWeek)
                  .where((course) => course.hasSchedule)
                  .toList()
              : semesterTimetableCourses(app.courses);
          final displayed = [...visible];
          final examsByCourse = <String, GraduateExam>{};
          for (final exam in exams) {
            final entry = exam.asCourse(app.courses);
            if (examWeek) {
              exam.overlayOn(displayed, entry, singleDay: false);
              examsByCourse['${entry.weekday}:${entry.id}'] = exam;
              continue;
            }
            final original = exam.match(app.courses);
            final candidates = visible
                .where(
                  (course) =>
                      course.weekday == exam.date.weekday &&
                      course.courseIdentity == original?.courseIdentity,
                )
                .toList()
              ..sort(
                (a, b) => (a.startMinutes - exam.start).abs().compareTo(
                      (b.startMinutes - exam.start).abs(),
                    ),
              );
            final target = candidates.firstOrNull ?? entry;
            if (candidates.isEmpty) displayed.add(entry);
            examsByCourse['${target.weekday}:${target.id}'] = exam;
          }
          return SafeArea(
            child: Column(
              children: [
                if (dynamicDisplay)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.5,
                      child: Row(
                        children: [
                          DropdownButtonHideUnderline(
                            // selectedItemBuilder retains the original closed header.
                            child: DropdownButton<int>(
                              value: app.selectedWeek,
                              icon: Icon(
                                Icons.arrow_drop_down_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              menuWidth:
                                  (numberWidth + examWidth + currentWidth + 42)
                                      .clamp(0.0, screenWidth - 24),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                              selectedItemBuilder: (context) => [
                                for (var week = 1;
                                    week <= app.totalWeeks;
                                    week++)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      app.examWeeks.contains(week)
                                          ? '第 $week 周（考试周）'
                                          : '第 $week 周',
                                      style: TextStyle(
                                        fontSize: app.examWeeks.contains(week)
                                            ? 15
                                            : 19,
                                      ),
                                    ),
                                  ),
                              ],
                              items: [
                                for (var week = 1;
                                    week <= app.totalWeeks;
                                    week++)
                                  DropdownMenuItem(
                                    value: week,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: numberWidth,
                                          child: Text('第 $week 周'),
                                        ),
                                        const SizedBox(width: 5),
                                        // Stable columns even without either marker.
                                        SizedBox(
                                          width: examWidth,
                                          child: app.examWeeks.contains(week)
                                              ? Text(
                                                  '（考试周）',
                                                  key: ValueKey(
                                                      'week-exam-$week'),
                                                  style: markerStyle,
                                                )
                                              : null,
                                        ),
                                        const SizedBox(width: 5),
                                        SizedBox(
                                          width: currentWidth,
                                          child: currentWeek == week
                                              ? Text(
                                                  '（本周）',
                                                  key: ValueKey(
                                                    'week-current-$week',
                                                  ),
                                                  style: markerStyle,
                                                )
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  app.selectWeek(value);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${DateFormat('M.d').format(monday)}–${DateFormat('M.d').format(sunday)}',
                              key: const Key('week-date-range'),
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                          if (currentWeek == null)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Text(
                                app.currentTermStatus,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          if (currentWeek == app.selectedWeek)
                            SizedBox(
                              width: 48,
                              child: Center(
                                child: Text(
                                  '本周',
                                  key: const Key('week-current-marker'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Text(
                            '学期课表',
                            key: const Key('semester-timetable-title'),
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (semester != null)
                            Expanded(
                              child: Text(
                                '${DateFormat('M.d').format(semester.startDate)}–${DateFormat('M.d').format(semester.endDate)}',
                                key: const Key('semester-date-range'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: Stack(
                    key: const Key('week-timetable-area'),
                    children: [
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder: (context, constraints) => _Timetable(
                            courses: displayed,
                            examWeek: examWeek,
                            examsByCourse: examsByCourse,
                            showWeeks: !dynamicDisplay,
                            dayLabels: !dynamicDisplay
                                ? List<String?>.filled(7, null)
                                : [
                                    for (var day = 0; day < 7; day++)
                                      app.teachingCalendar
                                          .ruleFor(
                                            DateTime(
                                              monday.year,
                                              monday.month,
                                              monday.day + day,
                                            ),
                                          )
                                          ?.label,
                                  ],
                            viewportWidth: constraints.maxWidth,
                            todayWeekday: dynamicDisplay &&
                                    currentWeek == app.selectedWeek
                                ? weekdayInDisplayedWeek(shanghaiNow(), monday)
                                : null,
                            colorFor: (course) =>
                                Color(app.courseColorValue(course)),
                            onCourseTap: (course) => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => CourseDetailPage(
                                  app: app,
                                  course: course.id.startsWith('exam:')
                                      ? exams
                                              .firstWhere(
                                                (exam) =>
                                                    'exam:${exam.key}' ==
                                                    course.id,
                                              )
                                              .match(app.courses) ??
                                          course
                                      : course,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (examWeek && displayed.isEmpty)
                        Positioned(
                          top: 52,
                          left: 12,
                          right: 12,
                          child: Center(
                            child: TextButton(
                              onPressed: app.examSyncState ==
                                      GraduateExamSyncState.syncing
                                  ? null
                                  : app.refreshExams,
                              child: Text(app.examStatusText(today: false)),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Semantics(
                          label: dynamicDisplay ? '动态课表' : '静态课表',
                          button: true,
                          child: Material(
                            key: const Key('week-display-floating-surface'),
                            elevation: 4,
                            shadowColor: Theme.of(context)
                                .colorScheme
                                .shadow
                                .withValues(alpha: .24),
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: IconButton(
                              key: const Key('week-display-switch'),
                              tooltip: dynamicDisplay ? '切换为静态课表' : '切换为动态课表',
                              onPressed: () =>
                                  app.setDynamicWeekDisplay(!dynamicDisplay),
                              constraints: const BoxConstraints.tightFor(
                                width: 48,
                                height: 48,
                              ),
                              iconSize: 24,
                              color: Theme.of(context).colorScheme.primary,
                              // Reuse option 2's original 28/24/13 geometry.
                              icon: SizedBox(
                                width: 28,
                                height: 28,
                                child: Stack(
                                  children: [
                                    const Positioned(
                                      left: 0,
                                      top: 0,
                                      child: Icon(
                                        Icons.calendar_month_rounded,
                                        size: 24,
                                      ),
                                    ),
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .surfaceContainerLow,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(1),
                                          child: Icon(
                                            dynamicDisplay
                                                ? Icons.schedule_rounded
                                                : Icons.layers_rounded,
                                            size: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _Timetable extends StatefulWidget {
  const _Timetable({
    required this.courses,
    required this.showWeeks,
    required this.examWeek,
    required this.examsByCourse,
    required this.dayLabels,
    required this.todayWeekday,
    required this.viewportWidth,
    required this.colorFor,
    required this.onCourseTap,
  });
  final List<Course> courses;
  final bool showWeeks, examWeek;
  final Map<String, GraduateExam> examsByCourse;
  final List<String?> dayLabels;
  final int? todayWeekday;
  final double viewportWidth;
  final Color Function(Course) colorFor;
  final ValueChanged<Course> onCourseTap;

  @override
  State<_Timetable> createState() => _TimetableState();
}

class _TimetableState extends State<_Timetable> {
  final _horizontalController = ScrollController();
  List<Course> get courses => widget.courses;
  double get viewportWidth => widget.viewportWidth;
  Color Function(Course) get colorFor => widget.colorFor;
  ValueChanged<Course> get onCourseTap => widget.onCourseTap;

  @override
  void dispose() {
    _horizontalController.dispose();
    super.dispose();
  }

  static const gutter = 46.0;
  int get firstMinute => courses.fold(
        periodStarts.first,
        (value, course) => math.min(value, course.startMinutes),
      );
  int get lastMinute => courses.fold(
        periodEnds.last,
        (value, course) => math.max(value, course.endMinutes),
      );

  static const headerHeight = 42.0;
  static const rowHeight = 66.0;

  @override
  Widget build(BuildContext context) {
    final baseDayWidth = (viewportWidth - gutter) / 5;
    final laneCount = widget.showWeeks
        ? courses.fold<int>(
            1,
            (count, course) => math.max(count, _laneFor(course).count),
          )
        : 1;
    final scheme = Theme.of(context).colorScheme;
    final gridLine = scheme.outlineVariant;

    final dayWidth = widget.showWeeks
        ? math.max(baseDayWidth, 56.0 * laneCount)
        : baseDayWidth;
    final gridHeight = periodStarts.length * rowHeight;
    final start = widget.examWeek ? firstMinute : periodStarts.first;
    final end = widget.examWeek ? lastMinute : periodEnds.last;
    final table = SingleChildScrollView(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: gutter,
            child: Column(
              children: [
                Container(
                  height: headerHeight,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    border: Border(
                      right: BorderSide(color: gridLine),
                      bottom: BorderSide(color: gridLine),
                    ),
                  ),
                  child: Text(
                    '节次',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (var i = 0; i < periodStarts.length; i++)
                  Container(
                    key: ValueKey('period-row-$i'),
                    height: rowHeight,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLowest,
                      border: Border(
                        right: BorderSide(color: gridLine),
                        bottom: BorderSide(color: gridLine),
                      ),
                    ),
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${clockLabel(periodStarts[i])}\n${clockLabel(periodEnds[i])}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 8.5,
                              height: 1.08,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _horizontalController,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: dayWidth * 7,
                child: Column(
                  children: [
                    Row(
                      children: [
                        for (var day = 1; day <= 7; day++)
                          _dayHeader(day, dayWidth, scheme, gridLine),
                      ],
                    ),
                    SizedBox(
                      height: gridHeight,
                      child: Stack(
                        children: [
                          Column(
                            children: [
                              for (var period = 0;
                                  period < periodStarts.length;
                                  period++)
                                Row(
                                  children: [
                                    for (var day = 0; day < 7; day++)
                                      Container(
                                        width: dayWidth,
                                        key: ValueKey('grid-$day-$period'),
                                        height: rowHeight,
                                        decoration: BoxDecoration(
                                          color: scheme.surfaceContainerLowest,
                                          border: Border(
                                            right: BorderSide(color: gridLine),
                                            bottom: BorderSide(color: gridLine),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                          for (final course in courses.where(
                            (course) =>
                                widget.examWeek ||
                                course.firstPeriod > 0 &&
                                    course.lastPeriod >= course.firstPeriod,
                          ))
                            _positionedCourse(course, dayWidth, start, end),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Stack(
      children: [
        Positioned.fill(child: table),
        Positioned(
          bottom: 2,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Semantics(
              label: '左右滑动查看周六和周日',
              child: Center(
                child: AnimatedBuilder(
                  animation: _horizontalController,
                  builder: (context, _) {
                    final position = _horizontalController.hasClients
                        ? _horizontalController.position
                        : null;
                    final fraction = position != null &&
                            position.hasContentDimensions &&
                            position.maxScrollExtent > 0
                        ? (position.pixels / position.maxScrollExtent).clamp(
                            0.0,
                            1.0,
                          )
                        : 0.0;
                    return Container(
                      key: const Key('week-scroll-hint'),
                      width: 72,
                      height: 3,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: scheme.outlineVariant.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Align(
                        alignment: Alignment(-1 + fraction * 2, 0),
                        child: Container(
                          width: 72 *
                              ((viewportWidth - gutter) / (dayWidth * 7)).clamp(
                                0.0,
                                1.0,
                              ),
                          color: scheme.primary.withValues(alpha: 0.5),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dayHeader(
    int day,
    double dayWidth,
    ColorScheme scheme,
    Color gridLine,
  ) {
    final label = widget.dayLabels[day - 1];
    final color =
        widget.todayWeekday == day ? scheme.primary : scheme.onSurfaceVariant;
    return Container(
      width: dayWidth,
      height: headerHeight,
      decoration: BoxDecoration(
        color: widget.todayWeekday == day
            ? scheme.primaryContainer
            : scheme.surfaceContainerLowest,
        border: Border(
          right: BorderSide(color: gridLine),
          bottom: BorderSide(color: gridLine),
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.center,
            child: Text(
              WeekPage._days[day - 1],
              key: ValueKey('week-header-day-$day'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          if (label != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 1,
              child: Text(
                label,
                key: ValueKey('week-header-label-$day'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 8.5, height: 1, color: color),
              ),
            ),
        ],
      ),
    );
  }

  // Each lesson fills one row. Adjacent periods share an edge during breaks.
  double _timeOffset(int minute, int start, int end) {
    for (var i = 0; i < periodStarts.length; i++) {
      final from = i == 0 ? start : periodStarts[i];
      final to = i == periodEnds.length - 1 ? end : periodEnds[i];
      if (minute <= to) {
        return (i + math.max(0, minute - from) / (to - from)) * rowHeight;
      }
    }
    return periodStarts.length * rowHeight;
  }

  Widget _positionedCourse(Course course, double dayWidth, int start, int end) {
    final top = widget.examWeek
        ? _timeOffset(course.startMinutes, start, end)
        : (course.firstPeriod - 1) * rowHeight + 2;
    final bottom =
        widget.examWeek ? _timeOffset(course.endMinutes, start, end) : 0.0;
    // An event entirely inside a break still needs a tappable block.
    final inBreak = widget.examWeek && bottom == top;
    final print = coursePrint(colorFor(course), Theme.of(context).brightness);
    final lane = widget.examWeek ? _examLane(course) : _laneFor(course);
    final laneWidth = dayWidth / lane.count;
    return Positioned(
      left: (course.weekday - 1) * dayWidth + lane.index * laneWidth + 2,
      top: inBreak ? top - rowHeight / 3 : top,
      width: math.max(1, laneWidth - 4),
      height: widget.examWeek
          ? (inBreak ? rowHeight * 2 / 3 : bottom - top)
          : (course.lastPeriod - course.firstPeriod + 1) * rowHeight - 4,
      child: Material(
        key: ValueKey('week-course-block-${course.id}'),
        color: print.paper,
        borderRadius: BorderRadius.circular(5),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            final exam = widget.examsByCourse['${course.weekday}:${course.id}'];
            if (!widget.examWeek || exam == null) {
              onCourseTap(course);
              return;
            }
            showDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(exam.name),
                content: Text(
                  [
                    exam.venue,
                    exam.time,
                  ].where((text) => text.isNotEmpty).join('\n\n'),
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      onCourseTap(course);
                    },
                    child: const Text('课程详情'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            );
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: print.edge, width: 2)),
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxHeight < rowHeight * 1.35;
                  final nameStyle = TextStyle(
                    color: print.ink,
                    fontSize: compact ? 9.6 : 10.5,
                    height: 1.08,
                    fontWeight: FontWeight.w800,
                  );
                  final nameLines = widget.examWeek
                      ? 1
                      : _textLineCount(
                          context,
                          course.name,
                          nameStyle,
                          constraints.maxWidth - 11,
                        );
                  final blankLines = (4 - nameLines).clamp(0, 3);
                  final titleLineHeight =
                      (nameStyle.fontSize ?? 10.5) * (nameStyle.height ?? 1);
                  final exam =
                      widget.examsByCourse['${course.weekday}:${course.id}'];
                  final location = _locationLines(course.location);
                  final examStyle = TextStyle(
                    color: print.ink,
                    fontSize: compact ? 8.2 : 9,
                    height: 1.1,
                  );
                  final examGap = MediaQuery.textScalerOf(context)
                          .scale(examStyle.fontSize!) *
                      examStyle.height! *
                      2;
                  final content = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.name,
                        key: ValueKey('course-name-${course.id}'),
                        softWrap: true,
                        style: nameStyle,
                      ),
                      if (exam != null)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child:
                              Text('（考试）', softWrap: false, style: nameStyle),
                        ),
                      if (!widget.showWeeks && exam == null)
                        SizedBox(
                          key: ValueKey('course-title-space-${course.id}'),
                          height: blankLines * titleLineHeight,
                        ),
                      if (exam != null) ...[
                        if (exam.venue.isNotEmpty) ...[
                          SizedBox(height: examGap),
                          Text(exam.venue, style: examStyle),
                        ],
                        SizedBox(height: examGap),
                        Text(exam.time, style: examStyle),
                      ],
                      if (exam == null && location.isNotEmpty) ...[
                        SizedBox(
                          height: widget.showWeeks
                              ? MediaQuery.textScalerOf(context)
                                      .scale(compact ? 8.2 : 9) *
                                  1.1
                              : compact
                                  ? 2
                                  : 4,
                        ),
                        Text(
                          location,
                          softWrap: true,
                          style: TextStyle(
                            color: print.ink,
                            fontSize: compact ? 8.2 : 9,
                            height: 1.1,
                          ),
                        ),
                      ],
                      if (exam == null && course.teacher.isNotEmpty) ...[
                        SizedBox(
                          height: widget.showWeeks
                              ? MediaQuery.textScalerOf(context)
                                      .scale(compact ? 8.2 : 9) *
                                  1.1
                              : course.location.isNotEmpty
                                  ? MediaQuery.textScalerOf(context)
                                          .scale(compact ? 8.2 : 9) *
                                      1.1 *
                                      2
                                  : compact
                                      ? 2
                                      : 4,
                        ),
                        Text(
                          _teacherLines(course.teacher),
                          softWrap: true,
                          style: TextStyle(
                            color: print.ink,
                            fontSize: compact ? 8.2 : 9,
                            height: 1.1,
                          ),
                        ),
                      ],
                      if (widget.showWeeks) ...[
                        SizedBox(
                          height: MediaQuery.textScalerOf(context)
                                  .scale(compact ? 8.2 : 9) *
                              1.1,
                        ),
                        Text(
                          semesterCourseWeeks(course),
                          key: ValueKey('course-weeks-${course.id}'),
                          style: TextStyle(
                            color: print.ink,
                            fontSize: compact ? 8.2 : 9,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ],
                  );
                  if (widget.examWeek) {
                    return Padding(
                      padding: const EdgeInsets.all(3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topLeft,
                        child: SizedBox(
                          width: math.max(1, constraints.maxWidth - 6),
                          child: content,
                        ),
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(6, 5, 5, 3),
                    child: widget.showWeeks || exam != null
                        ? SingleChildScrollView(child: content)
                        : content,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  ({int index, int count}) _examLane(Course course) {
    final day = courses
        .where((entry) => entry.weekday == course.weekday)
        .toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    final ends = <int>[];
    var index = 0;
    // Start a fresh set of lanes after each connected group of overlaps.
    var groupEnd = -1;
    var found = false;
    for (final entry in day) {
      if (entry.startMinutes >= groupEnd) {
        if (found) break;
        ends.clear();
      }
      groupEnd = math.max(groupEnd, entry.endMinutes);
      var lane = ends.indexWhere((end) => end <= entry.startMinutes);
      if (lane < 0) {
        lane = ends.length;
        ends.add(entry.endMinutes);
      } else {
        ends[lane] = entry.endMinutes;
      }
      if (identical(entry, course)) {
        index = lane;
        found = true;
      }
    }
    return (index: index, count: ends.length);
  }

  int _textLineCount(
    BuildContext context,
    String text,
    TextStyle style,
    double maxWidth,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth);
    final lines = painter.computeLineMetrics().length.clamp(1, 1000);
    painter.dispose();
    return lines;
  }

  String _locationLines(String value) {
    final compact = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    final match = RegExp(
      r'^(.+?[\u4e00-\u9fff])\s*([A-Za-z]*\d[A-Za-z0-9._-]*)$',
    ).firstMatch(compact);
    return match == null ? compact : '${match[1]}\n${match[2]}';
  }

  String _teacherLines(String value) => value
      .split(RegExp(r'[，,、；;/]+'))
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .join('\n');

  ({int index, int count}) _laneFor(Course course) {
    final overlaps = courses.where((other) {
      if (other.weekday != course.weekday) return false;
      return other.firstPeriod <= course.lastPeriod &&
          course.firstPeriod <= other.lastPeriod;
    }).toList()
      ..sort((a, b) {
        final time = a.firstPeriod.compareTo(b.firstPeriod);
        return time != 0 ? time : a.id.compareTo(b.id);
      });
    return (
      index: overlaps.indexWhere(
        (item) =>
            widget.showWeeks ? identical(item, course) : item.id == course.id,
      ),
      count: overlaps.length,
    );
  }
}

import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/periods.dart';

class CourseTile extends StatelessWidget {
  const CourseTile(
      {super.key,
      required this.course,
      this.highlight = false,
      this.nameSuffix = '',
      this.onTap});

  final Course course;
  final bool highlight;
  final String nameSuffix;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final highlightSurface =
        dark ? scheme.primaryContainer : _softThemeColor(scheme.primary, .94);
    final highlightBorder = dark
        ? scheme.primary.withValues(alpha: .58)
        : _softThemeColor(scheme.primary, .79);
    final normalBorder =
        dark ? scheme.outlineVariant : _softThemeColor(scheme.primary, .91);
    final surface = highlight
        ? highlightSurface
        : (dark ? scheme.surfaceContainer : Colors.white);
    final accent = highlight || dark
        ? scheme.primary
        : _softThemeColor(scheme.primary, .70);
    final header =
        Theme.of(context).appBarTheme.foregroundColor ?? scheme.primary;
    return Material(
        // The child's bottom margin is outside its rounded decoration. Keep
        // that spacing transparent instead of painting the Material surface.
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: highlight ? highlightBorder : normalBorder)),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                    width: 60,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(clockLabel(course.startMinutes),
                              style: TextStyle(
                                  fontSize: 16,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                  fontWeight: FontWeight.w700,
                                  color: highlight
                                      ? scheme.primary
                                      : (dark ? scheme.onSurface : header))),
                          const SizedBox(height: 4),
                          Text(clockLabel(course.endMinutes),
                              style: TextStyle(
                                  fontSize: 12,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                  color: scheme.onSurfaceVariant)),
                        ])),
                Padding(
                    padding: const EdgeInsets.only(top: 6, right: 13),
                    child: Column(children: [
                      Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                              color: accent, shape: BoxShape.circle)),
                      Container(
                          width: 1,
                          height: 30,
                          color: accent.withValues(alpha: .48)),
                    ])),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('${course.name}$nameSuffix',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface)),
                      const SizedBox(height: 9),
                      Wrap(spacing: 13, runSpacing: 5, children: [
                        if (course.location.isNotEmpty)
                          _Meta(
                              icon: Icons.location_on_outlined,
                              text: course.location,
                              color: scheme.primary),
                        if (course.teacher.isNotEmpty)
                          _Meta(
                              icon: Icons.person_outline,
                              text: course.teacher,
                              color: scheme.primary),
                      ]),
                    ])),
              ]),
            )));
  }
}

Color _softThemeColor(Color color, double whiteMix) =>
    Color.lerp(color, Colors.white, whiteMix)!;

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Flexible(
            child: Text(text, style: TextStyle(fontSize: 12, color: color)))
      ]);
}

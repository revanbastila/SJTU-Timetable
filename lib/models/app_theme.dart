import 'package:flutter/material.dart';

enum AppThemeChoice {
  sjtuBlue,
  sjtuRed,
  mistTeal,
  sage,
  mutedViolet,
  slateRose,
}

// Enum order is also the order displayed by the appearance selector.
enum InterfaceMode { system, light, dark }

extension InterfaceModeStyle on InterfaceMode {
  String get storageKey => name;

  String get label => switch (this) {
        InterfaceMode.light => '浅色',
        InterfaceMode.dark => '深色',
        InterfaceMode.system => '系统',
      };

  ThemeMode get themeMode => switch (this) {
        InterfaceMode.light => ThemeMode.light,
        InterfaceMode.dark => ThemeMode.dark,
        InterfaceMode.system => ThemeMode.system,
      };

  static InterfaceMode fromStorage(String? value) =>
      InterfaceMode.values.firstWhere(
        (item) => item.storageKey == value,
        orElse: () => InterfaceMode.system,
      );
}

extension AppThemeChoiceStyle on AppThemeChoice {
  String get storageKey => name;

  String get label => switch (this) {
        AppThemeChoice.sjtuBlue => '经典蓝',
        AppThemeChoice.mistTeal => '雾青',
        AppThemeChoice.sage => '鼠尾草',
        AppThemeChoice.mutedViolet => '灰紫',
        AppThemeChoice.slateRose => '岩蔷薇',
        AppThemeChoice.sjtuRed => '交大红',
      };

  Color get primary => switch (this) {
        AppThemeChoice.sjtuBlue => const Color(0xFF174F80),
        AppThemeChoice.mistTeal => const Color(0xFF086860),
        AppThemeChoice.sage => const Color(0xFF49663C),
        AppThemeChoice.mutedViolet => const Color(0xFF625092),
        AppThemeChoice.slateRose => const Color(0xFF863F5D),
        AppThemeChoice.sjtuRed => const Color(0xFFA31D37),
      };

  Color get header => switch (this) {
        AppThemeChoice.sjtuBlue => const Color(0xFF254B6D),
        AppThemeChoice.mistTeal => const Color(0xFF2E5D59),
        AppThemeChoice.sage => const Color(0xFF536149),
        AppThemeChoice.mutedViolet => const Color(0xFF574F69),
        AppThemeChoice.slateRose => const Color(0xFF6E4C56),
        AppThemeChoice.sjtuRed => const Color(0xFF842536),
      };

  Color get soft =>
      Color.alphaBlend(primary.withValues(alpha: .13), Colors.white);

  // Keep the page neutral. Only the masthead, active controls and
  // course markers carry the full hue of the selected theme.
  Color primaryFor(Brightness brightness) {
    if (brightness == Brightness.light) return primary;
    return switch (this) {
      AppThemeChoice.sjtuBlue => const Color(0xFF93C9FA),
      AppThemeChoice.sjtuRed => const Color(0xFFFFA4AC),
      AppThemeChoice.mistTeal => const Color(0xFF80D6C6),
      AppThemeChoice.sage => const Color(0xFFB4D69B),
      AppThemeChoice.mutedViolet => const Color(0xFFC3B6FA),
      AppThemeChoice.slateRose => const Color(0xFFEFAFC6),
    };
  }

  Color _wash(Color base, double amount) => Color.lerp(base, primary, amount)!;

  Color primaryContainerFor(Brightness brightness) =>
      brightness == Brightness.light
          ? _wash(Colors.white, .105)
          : Color.lerp(const Color(0xFF171D24), primaryFor(brightness), .13)!;

  Color pageBackgroundFor(Brightness brightness) =>
      brightness == Brightness.light
          ? _wash(Colors.white, .036)
          : const Color(0xFF101419);

  Color surfaceFor(Brightness brightness) =>
      brightness == Brightness.light ? Colors.white : const Color(0xFF1B2128);

  Color surfaceLowFor(Brightness brightness) => brightness == Brightness.light
      ? _wash(Colors.white, .018)
      : const Color(0xFF151A20);

  Color surfaceHighFor(Brightness brightness) => brightness == Brightness.light
      ? _wash(Colors.white, .072)
      : const Color(0xFF252D36);

  Color brightThemeFor(Brightness brightness) => brightness == Brightness.light
      ? primary
      : Color.lerp(const Color(0xFF121922), primaryFor(brightness), .185)!;

  Color scheduleChromeFor(Brightness brightness) => surfaceFor(brightness);

  Color scheduleContentFor(Brightness brightness) =>
      pageBackgroundFor(brightness);

  Color gridLineFor(Brightness brightness) => brightness == Brightness.light
      ? _wash(const Color(0xFFE6EAEE), .045)
      : Color.lerp(const Color(0xFF2C333A), primaryFor(brightness), .045)!;

  Color headerFor(Brightness brightness) =>
      brightness == Brightness.light ? header : primaryFor(brightness);

  static AppThemeChoice fromStorage(String? value) =>
      AppThemeChoice.values.firstWhere(
        (item) => item.storageKey == value,
        orElse: () => AppThemeChoice.sjtuBlue,
      );
}

// The stored swatch stays intact for the picker and course identity.
({Color paper, Color ink, Color edge}) coursePrint(
    Color swatch, Brightness mode) {
  final dark = mode == Brightness.dark;
  final source = swatch.withValues(alpha: 1);
  return (
    paper: Color.lerp(dark ? const Color(0xFF1A2028) : Colors.white, source,
        dark ? .27 : .15)!,
    ink: Color.lerp(dark ? Colors.white : const Color(0xFF101721), source,
        dark ? .13 : .22)!,
    edge: Color.lerp(
        source, dark ? Colors.white : Colors.black, dark ? .36 : .10)!,
  );
}

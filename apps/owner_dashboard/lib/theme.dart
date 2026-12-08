import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

/// The customer app's "Kirana Modern" theme (sat_core) plus styles for the
/// widgets only the dashboard uses: side menu, dialogs, switches, tables.
ThemeData satDashboardTheme() {
  final base = satTheme();
  const body = SatFonts.body;
  const pill = StadiumBorder();
  WidgetStateProperty<T> sel<T>(T on, T off) => WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected) ? on : off);

  return base.copyWith(
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: SatColors.mint,
      indicatorShape: pill,
      selectedIconTheme: IconThemeData(color: SatColors.evergreen),
      unselectedIconTheme: IconThemeData(color: SatColors.muted),
      selectedLabelTextStyle: TextStyle(
          fontFamily: body,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: SatColors.evergreen),
      unselectedLabelTextStyle: TextStyle(
          fontFamily: body,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: SatColors.muted),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: SatColors.mint,
      indicatorShape: pill,
      labelTextStyle: sel(
          const TextStyle(
              fontFamily: body,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: SatColors.evergreen),
          const TextStyle(
              fontFamily: body,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: SatColors.ink)),
      iconTheme: sel(const IconThemeData(color: SatColors.evergreen),
          const IconThemeData(color: SatColors.muted)),
    ),
    badgeTheme: const BadgeThemeData(
      backgroundColor: SatColors.turmeric,
      textColor: SatColors.ink,
      textStyle: TextStyle(
          fontFamily: body, fontSize: 11, fontWeight: FontWeight.w700),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: const TextStyle(
          fontFamily: SatFonts.display,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: SatColors.evergreen),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: SatColors.ink,
      actionTextColor: SatColors.turmeric,
      contentTextStyle:
          const TextStyle(fontFamily: body, fontSize: 14, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      width: 480,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: SatColors.teal,
      selectedColor: SatColors.evergreen,
      selectedTileColor: SatColors.mint,
      titleTextStyle: TextStyle(
          fontFamily: body,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: SatColors.ink),
      subtitleTextStyle:
          TextStyle(fontFamily: body, fontSize: 13, color: SatColors.muted),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: sel(Colors.white, Colors.white),
      trackColor: sel(SatColors.evergreen, SatColors.line),
      trackOutlineColor: sel(SatColors.evergreen, SatColors.line),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(pill),
        backgroundColor: sel(SatColors.evergreen, Colors.white),
        foregroundColor: sel(Colors.white, SatColors.ink),
        side: const WidgetStatePropertyAll(BorderSide(color: SatColors.line)),
        textStyle: const WidgetStatePropertyAll(TextStyle(
            fontFamily: body, fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      selectedColor: SatColors.evergreen,
      checkmarkColor: Colors.white,
      secondaryLabelStyle: const TextStyle(
          fontFamily: body,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Colors.white),
      labelStyle: const TextStyle(
          fontFamily: body,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: SatColors.ink),
      showCheckmark: false,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: SatColors.evergreen,
      foregroundColor: Colors.white,
      shape: pill,
      elevation: 1,
    ),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: SatColors.evergreen),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: SatColors.line)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
          color: SatColors.ink, borderRadius: BorderRadius.circular(8)),
      textStyle:
          const TextStyle(fontFamily: body, fontSize: 12, color: Colors.white),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

export 'tokens.dart';

abstract final class AppTheme {
  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      primary: NkColors.accent,
      onPrimary: NkColors.onAccent,
      secondary: NkColors.accent,
      onSecondary: NkColors.onAccent,
      surface: NkColors.surface,
      onSurface: NkColors.text,
      surfaceContainerHighest: NkColors.surface3,
      surfaceContainerHigh: NkColors.surface2,
      surfaceContainer: NkColors.surface,
      outline: NkColors.border,
      outlineVariant: NkColors.divider,
      error: NkColors.danger,
    );

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: NkText.family,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: NkColors.bg,
      visualDensity: VisualDensity.standard,
      splashFactory: InkRipple.splashFactory,
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        fontFamily: NkText.family,
        bodyColor: NkColors.text,
        displayColor: NkColors.text,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: NkColors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 60,
        titleSpacing: NkSpace.lg,
        titleTextStyle: NkText.title,
        systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: NkColors.surface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: NkColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: NkColors.accentSoft(.18),
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        height: 72,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected)
                  ? NkColors.accent
                  : NkColors.text3,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontFamily: NkText.family, 
              fontSize: 12,
              fontWeight: s.contains(WidgetState.selected)
                  ? FontWeight.w600
                  : FontWeight.w500,
              color: s.contains(WidgetState.selected)
                  ? NkColors.text
                  : NkColors.text3,
            )),
      ),
      cardTheme: CardThemeData(
        color: NkColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NkRadius.lg),
          side: const BorderSide(color: NkColors.border),
        ),
      ),
      dividerTheme: const DividerThemeData(
          color: NkColors.divider, thickness: 1, space: 1),
      listTileTheme: const ListTileThemeData(
        iconColor: NkColors.text2,
        textColor: NkColors.text,
        contentPadding: EdgeInsets.symmetric(horizontal: NkSpace.lg),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? NkColors.onAccent : NkColors.text2),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? NkColors.accent : NkColors.surface3),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? NkColors.accent : NkColors.border),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? NkColors.accent : Colors.transparent),
        checkColor: const WidgetStatePropertyAll(NkColors.onAccent),
        side: const BorderSide(color: NkColors.text3, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? NkColors.accent : NkColors.text3),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0x0DFFFFFF),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: NkSpace.lg, vertical: 14),
        labelStyle: NkText.label,
        floatingLabelStyle: WidgetStateTextStyle.resolveWith((s) => TextStyle(fontFamily: NkText.family, 
              color: s.contains(WidgetState.error)
                  ? NkColors.danger
                  : s.contains(WidgetState.focused)
                      ? NkColors.accent
                      : NkColors.text2,
            )),
        hintStyle: const TextStyle(fontFamily: NkText.family, color: NkColors.text3, fontSize: 14),
        helperStyle: NkText.caption,
        helperMaxLines: 3,
        errorMaxLines: 3,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NkRadius.md),
          borderSide: const BorderSide(color: NkColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NkRadius.md),
          borderSide: const BorderSide(color: NkColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NkRadius.md),
          borderSide: const BorderSide(color: NkColors.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NkRadius.md),
          borderSide: const BorderSide(color: NkColors.danger),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: NkColors.accent,
          foregroundColor: NkColors.onAccent,
          minimumSize: const Size(64, 50),
          textStyle: NkText.button,
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: NkColors.text,
          minimumSize: const Size(64, 50),
          side: const BorderSide(color: NkColors.border),
          textStyle: NkText.button,
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: NkColors.accent,
          textStyle: const TextStyle(fontFamily: NkText.family, fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: NkColors.accent,
        foregroundColor: NkColors.onAccent,
        elevation: 2,
        shape: StadiumBorder(),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF121317),
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: NkColors.text3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: NkColors.surface2,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: NkText.heading.copyWith(fontSize: 18),
        contentTextStyle: NkText.body.copyWith(color: NkColors.text2),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NkRadius.lg + 4)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: NkColors.surface2,
        surfaceTintColor: Colors.transparent,
        textStyle: NkText.body,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NkRadius.md),
          side: const BorderSide(color: NkColors.border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: NkColors.surface3,
        contentTextStyle: NkText.body.copyWith(fontSize: 14),
        actionTextColor: NkColors.accent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NkRadius.md)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: NkColors.glassTop,
        selectedColor: NkColors.accentSoft(.18),
        side: const BorderSide(color: NkColors.border),
        labelStyle: const TextStyle(fontFamily: NkText.family, 
            color: NkColors.text, fontSize: 13, fontWeight: FontWeight.w500),
        secondaryLabelStyle: const TextStyle(fontFamily: NkText.family, 
            color: NkColors.accent, fontSize: 13, fontWeight: FontWeight.w600),
        checkmarkColor: NkColors.accent,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: NkColors.accent,
        linearTrackColor: NkColors.surface3,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: NkColors.text,
        unselectedLabelColor: NkColors.text3,
        indicatorColor: NkColors.accent,
        dividerColor: NkColors.divider,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      }),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Minto'nun koyu yeşil teması.
class MintoColors {
  static const background = Color(0xFF0C1A13);
  static const mint = Color(0xFF6EDBA6);
  static const leaf = Color(0xFF2E9E6A);
  static const danger = Color(0xFFFF8A80);
  static const warning = Color(0xFFFFCC80);
}

ThemeData buildMintoTheme() {
  final base = ColorScheme.fromSeed(
      seedColor: MintoColors.leaf, brightness: Brightness.dark);
  final scheme = base.copyWith(
    primary: MintoColors.mint,
    onPrimary: const Color(0xFF00391F),
    primaryContainer: const Color(0xFF1D5A3E),
    onPrimaryContainer: const Color(0xFFB8F5D5),
    secondaryContainer: const Color(0xFF244A37),
    onSecondaryContainer: const Color(0xFFC7EBD6),
    surface: MintoColors.background,
    onSurface: const Color(0xFFDDEDE3),
    onSurfaceVariant: const Color(0xFFA6C2B2),
    surfaceContainerLowest: const Color(0xFF07110C),
    surfaceContainerLow: const Color(0xFF0F2018),
    surfaceContainer: const Color(0xFF13271D),
    surfaceContainerHigh: const Color(0xFF183025),
    surfaceContainerHighest: const Color(0xFF1E3A2C),
    outline: const Color(0xFF5E7D6C),
    outlineVariant: const Color(0xFF2C4537),
    error: MintoColors.danger,
    errorContainer: const Color(0xFF5C1F1B),
    onErrorContainer: const Color(0xFFFFDAD6),
  );
  const overlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF13271D),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: overlay,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainer,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
    ),
  );
}

/// Uygulama içinde kullanılan logo (yaprak + onay işareti).
class MintoLogo extends StatelessWidget {
  const MintoLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LogoPainter()),
      );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Android simgesiyle aynı çizim (108'lik tuvalden ölçeklenir).
    final s = size.width / 108;
    canvas.save();
    canvas.scale(s);
    final rrect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 108, 108), const Radius.circular(28));
    canvas.drawRRect(
        rrect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1F6B47), Color(0xFF0A2A1C)],
          ).createShader(const Rect.fromLTWH(0, 0, 108, 108)));
    // Uygulama içinde yaprak biraz daha büyük görünsün.
    canvas
      ..translate(54, 54)
      ..scale(1.3)
      ..translate(-54, -54);
    final mint = Paint()..color = const Color(0xFF7EE2B0);
    canvas.drawLine(
        const Offset(38, 70),
        const Offset(31, 77),
        Paint()
          ..color = const Color(0xFF7EE2B0)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
    final leaf = Path()
      ..moveTo(38, 70)
      ..cubicTo(36, 48, 50, 33, 77, 31)
      ..cubicTo(77, 57, 62, 72, 38, 70)
      ..close();
    canvas.drawPath(leaf, mint);
    final check = Path()
      ..moveTo(46, 52)
      ..lineTo(54, 60)
      ..lineTo(68, 42);
    canvas.drawPath(
        check,
        Paint()
          ..color = const Color(0xFF0E3B2A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

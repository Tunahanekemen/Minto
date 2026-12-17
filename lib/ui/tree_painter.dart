import 'dart:math';

import 'package:flutter/material.dart';

import '../core/tree.dart';

/// Bir ağacı (ya da henüz tohumsa toprağı) çizer. Aynı [seed] hep aynı ağacı
/// verir; [growth] 0..5 arasında büyür.
class TreePainter extends CustomPainter {
  const TreePainter({
    required this.kind,
    required this.seed,
    required this.growth,
    this.golden = false,
    this.faded = false,
    this.planted = true,
  });

  TreePainter.of(Tree t, {this.faded = false})
      : kind = t.kind,
        seed = t.seed,
        growth = t.growth,
        golden = t.golden && t.revealed,
        planted = true;

  final TreeKind kind;
  final int seed;
  final double growth;
  final bool golden;

  /// Susuz kalmış: yapraklar soluk.
  final bool faded;
  final bool planted;

  static const _trunk = Color(0xFF8A5A3B);

  List<Color> get _leaves {
    final colors = golden
        ? const [Color(0xFFD99A1E), Color(0xFFF2C14E), Color(0xFFFFE08A)]
        : switch (kind) {
            TreeKind.oak => const [
                Color(0xFF2F7D4F),
                Color(0xFF45A368),
                Color(0xFF6EC589)
              ],
            TreeKind.pine => const [
                Color(0xFF1F5C46),
                Color(0xFF2C7A5C),
                Color(0xFF3F9772)
              ],
            TreeKind.sakura => const [
                Color(0xFFD9759B),
                Color(0xFFEF9DBB),
                Color(0xFFFFC7DA)
              ],
            TreeKind.apple => const [
                Color(0xFF3B8A3F),
                Color(0xFF58A84C),
                Color(0xFF82C663)
              ],
            TreeKind.willow => const [
                Color(0xFF6F9A3C),
                Color(0xFF8FB84E),
                Color(0xFFB4D36C)
              ],
            TreeKind.maple => const [
                Color(0xFFB5472B),
                Color(0xFFD9662F),
                Color(0xFFF29448)
              ],
          };
    if (!faded) return colors;
    return [
      for (final c in colors) Color.lerp(c, const Color(0xFF8C8466), 0.6)!
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Her şey 200x200'lük bir tuvale göre çizilir; zemin y = 175.
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);
    canvas.drawOval(
        Rect.fromCenter(center: const Offset(100, 178), width: 150, height: 26),
        Paint()..color = const Color(0xFF4F7A45));
    canvas.drawOval(
        Rect.fromCenter(center: const Offset(100, 175), width: 62, height: 14),
        Paint()..color = const Color(0xFF5A4030));
    if (planted) {
      if (growth < 1) {
        _sprout(canvas, growth);
      } else {
        _tree(canvas, ((growth - 1) / 4).clamp(0.0, 1.0));
      }
    }
    canvas.restore();
  }

  void _leaf(Canvas canvas, Offset at, double angle, double len, Color c) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(angle);
    canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(len * 0.5, -len * 0.45, len, 0)
          ..quadraticBezierTo(len * 0.5, len * 0.45, 0, 0),
        Paint()..color = c);
    canvas.restore();
  }

  void _sprout(Canvas canvas, double g) {
    final colors = _leaves;
    final h = 10 + 22 * g;
    final top = Offset(100, 173 - h);
    canvas.drawLine(
        const Offset(100, 173),
        top,
        Paint()
          ..color = colors[0]
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    final len = 10 + 10 * g;
    _leaf(canvas, top, -0.5, len, colors[1]);
    _leaf(canvas, top, pi + 0.5, len, colors[2]);
  }

  /// [g] 0 (fidan) .. 1 (yetişkin).
  void _tree(Canvas canvas, double g) {
    final r = Random(seed);
    final colors = _leaves;
    final height = 40 + 55 * g;
    final lean = (r.nextDouble() - 0.5) * 12 * g;
    final top = Offset(100 + lean, 174 - height);
    final base = 4 + 11 * g;

    final wood = Paint()..color = _trunk;
    canvas.drawPath(
        Path()
          ..moveTo(100 - base, 175)
          ..quadraticBezierTo(100 - base * 0.3, 174 - height * 0.4,
              top.dx - base * 0.22, top.dy)
          ..lineTo(top.dx + base * 0.22, top.dy)
          ..quadraticBezierTo(
              100 + base * 0.3, 174 - height * 0.4, 100 + base, 175)
          ..close(),
        wood);

    if (kind == TreeKind.pine) {
      _pine(canvas, r, g, top, colors);
    } else {
      // Dallar.
      final branch = Paint()
        ..color = _trunk
        ..strokeWidth = 1.5 + 3 * g
        ..strokeCap = StrokeCap.round;
      for (var side = -1; side <= 1; side += 2) {
        final from = Offset.lerp(
            const Offset(100, 174), top, 0.55 + r.nextDouble() * 0.2)!;
        canvas.drawLine(
            from,
            from +
                Offset(side * (12 + 26 * g), -(8 + 14 * g + r.nextDouble() * 8)),
            branch);
      }
      _crown(canvas, r, g, top, colors);
    }
  }

  void _pine(Canvas canvas, Random r, double g, Offset top, List<Color> colors) {
    final tiers = 2 + (g * 3).round();
    final width = 22 + 40 * g + r.nextDouble() * 8;
    final step = 10 + 12 * g;
    for (var i = tiers - 1; i >= 0; i--) {
      final y = top.dy - 14 * g - 6 + i * step;
      final w = width * (0.45 + 0.55 * (i + 1) / tiers);
      canvas.drawPath(
          Path()
            ..moveTo(top.dx, y - step)
            ..lineTo(top.dx + w, y + step * 0.9)
            ..quadraticBezierTo(
                top.dx, y + step * 0.45, top.dx - w, y + step * 0.9)
            ..close(),
          Paint()..color = colors[i % 3]);
    }
  }

  void _crown(
      Canvas canvas, Random r, double g, Offset top, List<Color> colors) {
    final spread = 20 + 46 * g;
    final rise = 15 + 30 * g;
    final center = top.translate(0, -4 - 8 * g);
    Offset spot(double reach) {
      final a = r.nextDouble() * 2 * pi;
      final d = sqrt(r.nextDouble()) * reach;
      return center + Offset(cos(a) * spread * d, sin(a) * rise * d);
    }

    // Öbekler: koyu olanlar arkada, açıklar önde.
    final clumps = 9 + (14 * g).round();
    for (var i = 0; i < clumps; i++) {
      final shade = i * 3 ~/ clumps;
      canvas.drawCircle(spot(0.9), 9 + 11 * g + r.nextDouble() * 4,
          Paint()..color = colors[shade]);
    }

    if (kind == TreeKind.willow) {
      // Sarkan dallar.
      final strands = 8 + (16 * g).round();
      for (var i = 0; i < strands; i++) {
        final x = center.dx - spread + 2 * spread * (i + 0.5) / strands;
        final y = center.dy + (r.nextDouble() - 0.3) * rise;
        final drop = 18 + 45 * g * (0.6 + r.nextDouble() * 0.4);
        canvas.drawPath(
            Path()
              ..moveTo(x, y)
              ..quadraticBezierTo(x + (x - center.dx) * 0.15, y + drop * 0.5,
                  x + (r.nextDouble() - 0.5) * 6, min(y + drop, 170)),
            Paint()
              ..color = colors[i % 3]
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round);
      }
    }

    // Küçük yapraklar dokuyu verir.
    final bits = 10 + (40 * g).round();
    for (var i = 0; i < bits; i++) {
      _leaf(canvas, spot(1.15), r.nextDouble() * 2 * pi, 5 + 3 * g,
          colors[r.nextInt(3)]);
    }

    // Meyve ve çiçekler yalnızca büyükken.
    if (g < 0.7) return;
    final extra = switch (kind) {
      TreeKind.apple => const Color(0xFFE5484D),
      TreeKind.sakura => const Color(0xFFFFF0F5),
      TreeKind.oak => const Color(0xFFC89B5A),
      _ => null,
    };
    if (extra == null) return;
    final n = (30 * (g - 0.7) / 0.3).round().clamp(3, 30);
    for (var i = 0; i < (kind == TreeKind.apple ? n ~/ 2 : n); i++) {
      canvas.drawCircle(spot(0.95), kind == TreeKind.apple ? 4.2 : 2.4,
          Paint()..color = extra);
    }
  }

  @override
  bool shouldRepaint(TreePainter old) =>
      old.kind != kind ||
      old.seed != seed ||
      old.growth != growth ||
      old.golden != golden ||
      old.faded != faded ||
      old.planted != planted;
}

import 'dart:math';

import '../l10n/strings.dart';

enum Difficulty {
  easy(1),
  medium(2),
  hard(3);

  const Difficulty(this.multiplier);
  final int multiplier;

  String get label => switch (this) {
        Difficulty.easy => S.easy,
        Difficulty.medium => S.medium,
        Difficulty.hard => S.hard,
      };
}

/// Rounds to the nearest 0.5.
double roundHalf(num v) => (v * 2).round() / 2;

/// credit = (minutes / 10) × difficulty multiplier, in steps of 0.5.
/// 0 minutes means 0 credit (a plain reminder); anything else is at least 0.5.
/// Example: Medium + 30 min = 6, Hard + 60 min = 18.
double calcCredit(Difficulty difficulty, int minutes) {
  if (minutes <= 0) return 0;
  return max(0.5, roundHalf(minutes / 10 * difficulty.multiplier));
}

/// Credit lost for a task left undone at day end (half of its value).
double missPenalty(double credit) => (credit.ceil() / 2);

/// Bonus for finishing a long task: 25% of the steps' total credit, at least 5.
double longTaskBonus(double milestoneCredits) =>
    max(5, roundHalf(milestoneCredits * 0.25));

/// Daily penalty for a long task past its deadline: 5% of the steps' total
/// credit, at least 1.
double longTaskLatePenalty(double milestoneCredits) =>
    max(1, roundHalf(milestoneCredits * 0.05));

/// Penalty for giving up on a long task: half of the steps still open, at
/// least 5.
double longTaskFailPenalty(double openCredits) =>
    max(5, roundHalf(openCredits * 0.5));

/// Reads a number from SQLite (int or double, maybe null) as a double.
double asCredit(Object? v) => (v as num?)?.toDouble() ?? 0;

/// "6", "1.5" / "1,5" depending on the language.
String fmtCredit(num v) {
  final text = v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  return S.decimalComma ? text.replaceAll('.', ',') : text;
}

/// Same, with an explicit "+" for positive numbers and a typographic "−" for
/// negative ones.
String fmtSigned(num v) {
  if (v > 0) return '+${fmtCredit(v)}';
  if (v < 0) return '−${fmtCredit(-v)}';
  return '0';
}

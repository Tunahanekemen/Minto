/// Kredi ve emekle yetiştirilen ağaçlar: aynı anda tek ağaç büyür.
///
/// Her aşama iki şey ister: önce kredisi ödenir, sonra ödemeden itibaren
/// belli bir süre görev tamamlanır. Süre dolunca sıradaki aşama ödenebilir.
library;

import '../l10n/strings.dart';

const stageCount = 5;

/// Tohum her ağaçta aynı fiyat: dikerken türü belli değildir.
const seedCost = 20;

/// Altın ağaç çıkma olasılığı: 1 / [goldenOdds].
const goldenOdds = 12;

enum TreeKind {
  // Aşama başına (kredi, görev saati). Her türün huyu farklı.
  oak('Meşe', 'Oak', [(seedCost, 2), (40, 5), (60, 8), (80, 10), (100, 12)]),
  // Kolay yetişir.
  pine('Çam', 'Pine', [(seedCost, 3), (30, 4), (50, 6), (60, 8), (80, 9)]),
  // Sonu pahalı.
  sakura('Sakura', 'Sakura',
      [(seedCost, 2), (50, 3), (80, 6), (110, 12), (150, 15)]),
  apple('Elma ağacı', 'Apple tree',
      [(seedCost, 2), (35, 4), (55, 7), (90, 11), (120, 14)]),
  // Ucuz ama sabır ister.
  willow('Söğüt', 'Willow',
      [(seedCost, 4), (25, 6), (40, 9), (60, 12), (80, 15)]),
  // Pahalı ama hızlı.
  maple('Akçaağaç', 'Maple',
      [(seedCost, 1), (60, 3), (80, 5), (90, 7), (100, 9)]);

  const TreeKind(this._tr, this._en, this.stages);
  final List<(int, int)> stages;

  int get totalCost => stages.fold(0, (sum, s) => sum + s.$1);
  int get totalHours => stages.fold(0, (sum, s) => sum + s.$2);

  final String _tr;
  final String _en;

  String get label => S.tr ? _tr : _en;
}

class Tree {
  const Tree({
    required this.id,
    required this.kind,
    required this.seed,
    required this.golden,
    required this.stage,
    required this.plantedDate,
    this.finishedDate,
    this.minutes = 0,
  });

  final int id;
  final TreeKind kind;

  /// Dalların ve yaprakların dizilişini belirler; her ağaç farklı görünür.
  final int seed;
  final bool golden;

  /// Kredisi ödenmiş son aşama (1..5).
  final int stage;
  final String plantedDate;

  /// Ormana eklendiği gün.
  final String? finishedDate;

  /// Bu aşamanın ödemesinden beri tamamlanan görev süresi.
  final int minutes;

  bool get isFinished => finishedDate != null;
  int get neededMinutes => kind.stages[stage - 1].$2 * 60;
  bool get ready => !isFinished && minutes >= neededMinutes;
  bool get isLastStage => stage == stageCount;

  /// Sıradaki aşamanın fiyatı (son aşamada yok).
  int? get nextCost => isLastStage ? null : kind.stages[stage].$1;
  int? get nextMinutes => isLastStage ? null : kind.stages[stage].$2 * 60;

  /// Çizim için 0..5 arası sürekli büyüme.
  double get growth => isFinished
      ? stageCount.toDouble()
      : stage - 1 + (minutes / neededMinutes).clamp(0.0, 1.0);

  /// Tür, ağaç biraz büyüyene kadar gizli kalır.
  bool get revealed => isFinished || stage >= 3;

  String get label => !revealed
      ? S.mysteryTree
      : golden
          ? S.goldenTree(kind.label)
          : kind.label;
}

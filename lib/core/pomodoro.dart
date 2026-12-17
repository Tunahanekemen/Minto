/// Pomodoro sayacının saf mantığı (arayüz ve telefondan bağımsız).
///
/// Sayaç her saniye bir şey yazmaz: çalışırken yalnızca aşamanın biteceği an
/// saklanır. Uygulama kapalı kalsa da [PomodoroState.resolve] şu anki durumu
/// bu andan hesaplar.
library;

enum PomodoroAlert { alarm, sound, vibrate, silent }

enum PhaseKind { work, shortBreak, longBreak }

class PomodoroSettings {
  const PomodoroSettings({
    this.work = 25,
    this.shortBreak = 5,
    this.longBreak = 30,
    this.rounds = 4,
    this.autoNext = true,
    this.alert = PomodoroAlert.sound,
    this.showInSleep = true,
  });

  /// Dakika cinsinden süreler.
  final int work;
  final int shortBreak;
  final int longBreak;

  /// Uzun molaya kadar kaç çalışma var.
  final int rounds;

  /// Aşama bitince sıradaki kendiliğinden başlasın mı.
  final bool autoNext;
  final PomodoroAlert alert;

  /// Uyku modunda sayaç ekranda görünsün mü.
  final bool showInSleep;

  /// Varsayılanla: 25+5+25+5+25+5+25+30.
  List<PhaseKind> get phases => [
        for (var r = 0; r < rounds; r++) ...[
          PhaseKind.work,
          r < rounds - 1 ? PhaseKind.shortBreak : PhaseKind.longBreak,
        ],
      ];

  int minutesOf(PhaseKind k) => switch (k) {
        PhaseKind.work => work,
        PhaseKind.shortBreak => shortBreak,
        PhaseKind.longBreak => longBreak,
      };

  /// [index] aşamasının süresi (milisaniye).
  int durationMs(int index) => minutesOf(phases[index]) * 60 * 1000;

  PomodoroSettings copyWith({
    int? work,
    int? shortBreak,
    int? longBreak,
    int? rounds,
    bool? autoNext,
    PomodoroAlert? alert,
    bool? showInSleep,
  }) =>
      PomodoroSettings(
        work: work ?? this.work,
        shortBreak: shortBreak ?? this.shortBreak,
        longBreak: longBreak ?? this.longBreak,
        rounds: rounds ?? this.rounds,
        autoNext: autoNext ?? this.autoNext,
        alert: alert ?? this.alert,
        showInSleep: showInSleep ?? this.showInSleep,
      );

  Map<String, Object> toJson() => {
        'work': work,
        'short': shortBreak,
        'long': longBreak,
        'rounds': rounds,
        'autoNext': autoNext,
        'alert': alert.name,
        'showInSleep': showInSleep,
      };

  factory PomodoroSettings.fromJson(Map<String, Object?> m) {
    int n(String key, int fallback, int max) {
      final v = m[key];
      return v is int && v >= 1 && v <= max ? v : fallback;
    }

    return PomodoroSettings(
      work: n('work', 25, 180),
      shortBreak: n('short', 5, 180),
      longBreak: n('long', 30, 180),
      rounds: n('rounds', 4, 8),
      autoNext: m['autoNext'] as bool? ?? true,
      alert: PomodoroAlert.values.asNameMap()[m['alert']] ?? PomodoroAlert.sound,
      showInSleep: m['showInSleep'] as bool? ?? true,
    );
  }
}

/// Bir aşamanın zaman çizelgesindeki yeri (bildirim/alarm kurmak için).
class PhaseSlot {
  const PhaseSlot(this.index, this.start, this.end);
  final int index;
  final int start;
  final int end;
}

/// Üç durum: hazır ([endsAt] ve [remaining] boş), çalışıyor ([endsAt] dolu),
/// duraklatılmış ([remaining] dolu).
class PomodoroState {
  const PomodoroState({this.index = 0, this.endsAt, this.remaining});

  final int index;

  /// Çalışan aşamanın biteceği an (epoch ms).
  final int? endsAt;

  /// Duraklatılmışken kalan süre (ms).
  final int? remaining;

  bool get running => endsAt != null;
  bool get paused => remaining != null;
  bool get idle => !running && !paused;

  /// Hazır ve döngünün başında (henüz hiç başlamamış).
  bool get fresh => idle && index == 0;

  int remainingMs(PomodoroSettings s, int now) {
    if (running) return endsAt! > now ? endsAt! - now : 0;
    return remaining ?? s.durationMs(index);
  }

  /// [now] anındaki gerçek durum: süresi dolan aşamalar ilerletilir.
  PomodoroState resolve(PomodoroSettings s, int now) {
    final count = s.phases.length;
    if (index >= count) return const PomodoroState();
    if (!running || now < endsAt!) return this;
    var i = index;
    var end = endsAt!;
    while (now >= end) {
      if (i + 1 >= count) return const PomodoroState();
      i++;
      if (!s.autoNext) return PomodoroState(index: i);
      end += s.durationMs(i);
    }
    return PomodoroState(index: i, endsAt: end);
  }

  /// Başlatır ya da duraklatılanı sürdürür.
  PomodoroState start(PomodoroSettings s, int now) => running
      ? this
      : PomodoroState(index: index, endsAt: now + remainingMs(s, now));

  PomodoroState pause(PomodoroSettings s, int now) => running
      ? PomodoroState(index: index, remaining: remainingMs(s, now))
      : this;

  /// Sıradaki aşamaya geçer; sayaç çalışıyorsa hemen onu başlatır. Son
  /// aşamadan sonra döngü biter.
  PomodoroState skip(PomodoroSettings s, int now) {
    if (index + 1 >= s.phases.length) return const PomodoroState();
    final next = PomodoroState(index: index + 1);
    return running ? next.start(s, now) : next;
  }

  /// Çalışırken kurulacak aşamalar: şimdiki ve (otomatik geçişte) sonrakiler.
  List<PhaseSlot> timeline(PomodoroSettings s) {
    if (!running) return const [];
    var end = endsAt!;
    final slots = [PhaseSlot(index, end - s.durationMs(index), end)];
    if (!s.autoNext) return slots;
    for (var i = index + 1; i < s.phases.length; i++) {
      final start = end;
      end = start + s.durationMs(i);
      slots.add(PhaseSlot(i, start, end));
    }
    return slots;
  }

  Map<String, Object?> toJson() =>
      {'index': index, 'endsAt': endsAt, 'remaining': remaining};

  factory PomodoroState.fromJson(Map<String, Object?> m) => PomodoroState(
        index: m['index'] as int? ?? 0,
        endsAt: m['endsAt'] as int?,
        remaining: m['remaining'] as int?,
      );
}

/// "24:59"; saniyeler yukarı yuvarlanır ki 0:00 yalnızca bitince görünsün.
String formatClock(int ms) {
  final total = (ms + 999) ~/ 1000;
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

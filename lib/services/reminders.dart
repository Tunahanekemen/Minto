import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/dates.dart';
import '../core/pomodoro.dart';
import '../core/report.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/strings.dart';

/// Gün sonu raporunun varsayılan saati.
const defaultReportTime = '21:30';

/// Bildirimdeki "Kapat" düğmesi uygulamayı açmadan çalışır; bir şey yapmaz.
@pragma('vm:entry-point')
void reminderBackgroundHandler(NotificationResponse response) {}

/// Alarm çalmaya ilişkin telefon durumu (Ayarlar'da uyarı göstermek için).
class AlarmStatus {
  const AlarmStatus({
    required this.fullScreen,
    required this.battery,
    required this.alarmVolume,
    this.maker = '',
  });

  /// Telefon markası (küçük harf), örn. "xiaomi", "samsung".
  final String maker;

  /// Kilit ekranında tam sayfa alarm açılabiliyor mu (Android 14+ izni).
  final bool fullScreen;

  /// Pil kısıtlaması kaldırılmış mı (bazı telefonlar yoksa alarmı öldürür).
  final bool battery;

  /// Telefonun alarm ses seviyesi; 0 ise alarm duyulmaz.
  final int alarmVolume;

  static const ok = AlarmStatus(fullScreen: true, battery: true, alarmVolume: 1);
}

/// Brand-specific settings that keep alarms from being wiped when the app is
/// swiped away from the recents list.
String backgroundTip(String maker) => S.backgroundTip(maker);

/// Görev saatlerinde telefonun kendi zamanlayıcısıyla bildirim veya alarm
/// kurar. İnternet ya da sunucu kullanılmaz.
///
/// "Bildirim" türü flutter_local_notifications ile gönderilir. "Alarm" türü
/// Android tarafındaki AlarmService ile çalınır: ses ALARM akışından geldiği
/// için telefon sessizdeyken de duyulur, kilit ekranında tam sayfa açılır ve
/// kapatılınca bildirim olarak kalır.
class Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();
  static const _native = MethodChannel('minto/alarm');
  bool _ready = false;

  /// Bildirimdeki "Tamamlandı" düğmesine basılınca çağrılır (görev id, gün).
  void Function(int taskId, String day)? onComplete;

  /// Uygulama açıkken alarmdan "Tamamlandı" basılınca çağrılır.
  void Function()? onPendingChanged;

  NotificationResponse? _launchResponse;

  static const _daysAhead = 14;
  static const _maxScheduled = 400;

  static AndroidNotificationDetails get _notifyChannel =>
      AndroidNotificationDetails(
        'minto_reminder',
        S.channelReminders,
        channelDescription: S.channelRemindersDesc,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        icon: 'ic_notification',
        color: const Color(0xFF2E9E6A),
        actions: [
          AndroidNotificationAction('complete', S.done,
              showsUserInterface: true, cancelNotification: true),
        ],
      );

  /// Uzun metin bildirimde kesilmesin diye açılınca tamamı görünür.
  static AndroidNotificationDetails _reportChannel(String body) =>
      AndroidNotificationDetails(
        'minto_report',
        S.channelReport,
        channelDescription: S.channelReportDesc,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        icon: 'ic_notification',
        color: const Color(0xFF2E9E6A),
        styleInformation: BigTextStyleInformation(body),
      );

  /// Görev hatırlatmalarıyla çakışmayan bildirim numarası (bugün, yarın).
  static const _reportId = 2100000000;

  /// Gün sonu raporuna dokunulunca çağrılır (Raporlar açılır).
  void Function()? onOpenReport;

  /// Pomodoro bildirimine dokunulunca çağrılır.
  void Function()? onOpenPomodoro;

  /// Aşama numarasıyla toplanır: süren sayaç bildirimi / aşama sonu uyarısı.
  static const _pomoCountdownId = 2050000000;
  static const _pomoEndId = 2050000100;
  static const _pomoAlarmId = 3000000;

  /// En çok 8 tur → 16 aşama.
  static const _pomoPhases = 16;

  static AndroidNotificationDetails _pomoCountdown(
          PomodoroSettings s, PhaseSlot slot, int nowMs) =>
      AndroidNotificationDetails(
        'minto_pomo_timer',
        S.channelPomoTimer,
        channelDescription: S.channelPomoTimerDesc,
        importance: Importance.low,
        priority: Priority.low,
        icon: 'ic_notification',
        color: const Color(0xFF2E9E6A),
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        when: slot.end,
        usesChronometer: true,
        chronometerCountDown: true,
        timeoutAfter: slot.end - (slot.start > nowMs ? slot.start : nowMs),
        visibility: s.showInSleep
            ? NotificationVisibility.public
            : NotificationVisibility.secret,
      );

  static AndroidNotificationDetails _pomoEnd(PomodoroAlert alert) {
    final sound = alert == PomodoroAlert.sound;
    final vibrate = sound || alert == PomodoroAlert.vibrate;
    return AndroidNotificationDetails(
      // Android kanal ayarları sonradan değişmediği için her türün ayrı kanalı.
      'minto_pomo_${alert.name}',
      S.channelPomoEnd(alert),
      channelDescription: S.channelPomoEndDesc,
      importance: vibrate ? Importance.high : Importance.low,
      priority: vibrate ? Priority.high : Priority.low,
      playSound: sound,
      enableVibration: vibrate,
      icon: 'ic_notification',
      color: const Color(0xFF2E9E6A),
    );
  }

  /// Süren pomodoronun sayaç bildirimini ve aşama sonu uyarılarını kurar.
  /// "Alarm" türünde uyarılar [alarms] listesine eklenir.
  Future<void> _schedulePomodoro(
      Repo repo, List<Map<String, Object>> alarms) async {
    final s = await repo.pomodoroSettings();
    final nowMs = repo.clock().millisecondsSinceEpoch;
    final state = (await repo.pomodoroState()).resolve(s, nowMs);
    final slots = state.timeline(s);
    final current = slots.isEmpty ? -1 : slots.first.index;
    for (var i = 0; i < _pomoPhases; i++) {
      if (i != current) await _plugin.cancel(id: _pomoCountdownId + i);
    }
    final phases = s.phases;
    for (final slot in slots) {
      final title = S.phaseName(phases[slot.index]);
      final details = NotificationDetails(
          android: _pomoCountdown(s, slot, nowMs));
      final body = S.pomoRunningBody(slot.index, phases.length);
      if (slot.start <= nowMs) {
        await _plugin.show(
          id: _pomoCountdownId + slot.index,
          title: title,
          body: body,
          payload: 'pomodoro',
          notificationDetails: details,
        );
      } else {
        await _plugin.zonedSchedule(
          id: _pomoCountdownId + slot.index,
          scheduledDate:
              tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, slot.start),
          title: title,
          body: body,
          payload: 'pomodoro',
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
      }

      final next = slot.index + 1 < phases.length
          ? S.pomoNext(phases[slot.index + 1], s.minutesOf(phases[slot.index + 1]))
          : S.pomoCycleDone;
      final endTitle = S.phaseEnded(phases[slot.index]);
      if (s.alert == PomodoroAlert.alarm) {
        alarms.add({
          'id': _pomoAlarmId + slot.index,
          'at': slot.end,
          'title': endTitle,
          'body': next,
          'payload': 'pomodoro',
        });
      } else {
        await _plugin.zonedSchedule(
          id: _pomoEndId + slot.index,
          scheduledDate:
              tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, slot.end),
          title: endTitle,
          body: next,
          payload: 'pomodoro',
          notificationDetails:
              NotificationDetails(android: _pomoEnd(s.alert)),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
      }
    }
  }

  /// Uyku modu ekranı için: ekran açık kalsın mı, parlaklık kısılsın mı.
  Future<void> setScreen({required bool keepOn, bool dim = false}) async {
    if (!_ready) return;
    try {
      await _native.invokeMethod('screen', {'keepOn': keepOn, 'dim': dim});
    } catch (_) {}
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification')),
      onDidReceiveNotificationResponse: _onResponse,
      onDidReceiveBackgroundNotificationResponse: reminderBackgroundHandler,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _launchResponse = launch!.notificationResponse;
    }
    _native.setMethodCallHandler((call) async {
      if (call.method == 'pendingChanged') onPendingChanged?.call();
    });
    // v0.2'deki bildirim tabanlı alarm kanalı artık kullanılmıyor.
    try {
      await _android?.deleteNotificationChannel(channelId: 'minto_alarm');
    } catch (_) {}
    _ready = true;
  }

  /// Uygulama bildirimden açıldıysa bekleyen işlemi uygular.
  void handleLaunch() {
    final r = _launchResponse;
    _launchResponse = null;
    if (r != null) _onResponse(r);
  }

  void _onResponse(NotificationResponse r) {
    if (r.payload == 'report') {
      onOpenReport?.call();
      return;
    }
    if (r.payload == 'pomodoro') {
      onOpenPomodoro?.call();
      return;
    }
    if (r.actionId != 'complete' || r.payload == null) return;
    final parts = r.payload!.split('|');
    if (parts.length != 2) return;
    final id = int.tryParse(parts[0]);
    if (id != null) onComplete?.call(id, parts[1]);
  }

  /// Alarm ekranından/bildiriminden basılan "Tamamlandı"lar ("görevId|gün").
  /// Okununca silinir.
  Future<List<String>> takePendingCompletions() async {
    if (!_ready) return const [];
    try {
      final r = await _native.invokeListMethod<String>('takePending');
      return r ?? const [];
    } catch (_) {
      return const [];
    }
  }

  /// Bildirim izni ister. Android 13 ve sonrası için gerekir.
  Future<bool> ensurePermissions() async {
    final a = _android;
    if (!_ready || a == null) return false;
    final granted = await a.requestNotificationsPermission() ?? false;
    if (!(await a.canScheduleExactNotifications() ?? true)) {
      await a.requestExactAlarmsPermission();
    }
    return granted;
  }

  Future<bool> notificationsEnabled() async =>
      await _android?.areNotificationsEnabled() ?? false;

  Future<AlarmStatus> status() async {
    if (!_ready) return AlarmStatus.ok;
    try {
      final m = await _native.invokeMapMethod<String, Object?>('status');
      if (m == null) return AlarmStatus.ok;
      return AlarmStatus(
        fullScreen: m['fullScreen'] as bool? ?? true,
        battery: m['battery'] as bool? ?? true,
        alarmVolume: m['alarmVolume'] as int? ?? 1,
        maker: m['maker'] as String? ?? '',
      );
    } catch (_) {
      return AlarmStatus.ok;
    }
  }

  Future<void> openFullScreenSettings() =>
      _native.invokeMethod('openFullScreenSettings');

  Future<void> requestBatteryExemption() =>
      _native.invokeMethod('requestBattery');

  /// Markanın "otomatik başlatma" ekranını, yoksa uygulama bilgisini açar.
  Future<void> openAutostart() => _native.invokeMethod('openAutostart');

  static int _idFor(Task t, int dayOffset) =>
      (t.id! % 100000) * _daysAhead + dayOffset;

  static String _body(Task t) => S.reminderBody(t.time!, t.minutes, t.credit);

  /// Önümüzdeki 14 günün hatırlatmalarını baştan kurar. Tamamlanan
  /// görevlerin hatırlatmaları kurulmaz, ekrandakiler kaldırılır.
  ///
  /// Önceden kurulmuş alarmları telefon silmişse (uygulama zorla
  /// durdurulduysa) yeniden kurar ve true döner.
  Future<bool> reschedule(Repo repo) async {
    if (!_ready) return false;
    await _plugin.cancelAllPendingNotifications();
    final now = tz.TZDateTime.now(tz.local);
    final today = repo.today;
    final alarms = <Map<String, Object>>[];
    final doneAlarms = <int>[];
    var count = 0;
    for (var off = 0; off < _daysAhead && count < _maxScheduled; off++) {
      final day = addDaysKey(today, off);
      final d = parseDay(day);
      for (final item in await repo.itemsOn(day)) {
        final t = item.task;
        if (!t.hasReminder) continue;
        final alarm = t.reminder == Reminder.alarm;
        if (!item.isOpen) {
          if (off == 0) {
            await _plugin.cancel(id: _idFor(t, 0));
            if (alarm) doneAlarms.add(_idFor(t, 0));
          }
          continue;
        }
        final hm = t.time!.split(':');
        final when = tz.TZDateTime(tz.local, d.year, d.month, d.day,
            int.parse(hm[0]), int.parse(hm[1]));
        if (!when.isAfter(now)) continue;
        if (alarm) {
          alarms.add({
            'id': _idFor(t, off),
            'at': when.millisecondsSinceEpoch,
            'title': t.title,
            'body': _body(t),
            'payload': '${t.id}|$day',
          });
        } else {
          await _plugin.zonedSchedule(
            id: _idFor(t, off),
            scheduledDate: when,
            title: t.title,
            body: _body(t),
            payload: '${t.id}|$day',
            notificationDetails:
                NotificationDetails(android: _notifyChannel),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          );
        }
        if (++count >= _maxScheduled) break;
      }
    }
    await _scheduleReport(repo, now);
    try {
      await _schedulePomodoro(repo, alarms);
    } catch (e) {
      debugPrint('Pomodoro bildirimleri kurulamadı: $e');
    }
    try {
      final wiped = await _native.invokeMethod<bool>(
          'setAlarms', {'alarms': alarms, 'done': doneAlarms, 'labels': S.nativeLabels});
      return wiped ?? false;
    } catch (e) {
      debugPrint('Alarmlar kurulamadı: $e');
      return false;
    }
  }

  /// Bugün ve yarın için gün sonu raporunu kurar. Bugünkü metin şimdiki
  /// duruma göre yazılır; her işaretlemede yeniden kurulduğu için güncel kalır.
  Future<void> _scheduleReport(Repo repo, tz.TZDateTime now) async {
    if (await repo.getMeta('report_on') == 'off') return;
    final hm = (await repo.getMeta('report_time') ?? defaultReportTime).split(':');
    for (var off = 0; off < 2; off++) {
      final day = addDaysKey(repo.today, off);
      final d = parseDay(day);
      final when = tz.TZDateTime(tz.local, d.year, d.month, d.day,
          int.parse(hm[0]), int.parse(hm[1]));
      if (!when.isAfter(now)) continue;
      final text = dailyReportText(
        await repo.itemsOn(day),
        steps: off == 0 ? await repo.stepsDoneOn(day) : const [],
        notes: off == 0 ? (await repo.journalOn(day)).length : 0,
        current: off == 0,
      );
      if (text == null) continue;
      await _plugin.zonedSchedule(
        id: _reportId + off,
        scheduledDate: when,
        title: text.$1,
        body: text.$2,
        payload: 'report',
        notificationDetails:
            NotificationDetails(android: _reportChannel(text.$2)),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  /// Bugünkü raporu hemen gösterir (Ayarlar'daki deneme). Görev yoksa false.
  Future<bool> showReportNow(Repo repo) async {
    if (!_ready) return false;
    final text = dailyReportText(
      await repo.itemsOn(repo.today),
      steps: await repo.stepsDoneOn(repo.today),
      notes: (await repo.journalOn(repo.today)).length,
    );
    if (text == null) return false;
    await _plugin.show(
      id: _reportId + 5,
      title: text.$1,
      body: text.$2,
      payload: 'report',
      notificationDetails: NotificationDetails(android: _reportChannel(text.$2)),
    );
    return true;
  }

  /// Ayarlardaki test düğmesi: birkaç saniye sonra örnek bildirim/alarm.
  Future<void> test({required bool alarm, int seconds = 5}) async {
    if (!_ready) return;
    final when = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
    if (alarm) {
      await _native.invokeMethod('testAlarm', {
        'id': 0,
        'at': when.millisecondsSinceEpoch,
        'title': S.alarmTestTitle,
        'body': S.alarmTestBody,
        'labels': S.nativeLabels,
        'payload': '',
      });
      return;
    }
    await _plugin.zonedSchedule(
      id: 999999,
      scheduledDate: when,
      title: S.notificationTestTitle,
      body: S.notificationTestBody,
      notificationDetails: NotificationDetails(android: _notifyChannel),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }
}

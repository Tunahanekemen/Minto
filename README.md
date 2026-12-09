# Minto

**A small, offline task app for Android that turns your daily to-do list into a credit game.**

Every task has a difficulty and a time estimate, and together they decide how many credits it is worth. Finish it and you earn the credits. Leave it undone and you lose a few. There is no account, no server and no internet permission: everything stays on your phone.

Minto is available in **English** and **Türkçe** (Turkish). It follows the phone language by default and can be switched in Settings.

<p align="center">
  <img src="docs/screenshots/today.png" width="220" alt="Today screen">
  <img src="docs/screenshots/day.png" width="220" alt="Detailed day report">
  <img src="docs/screenshots/month.png" width="220" alt="Monthly report">
</p>

## Download

Grab the latest APK from the [Releases page](../../releases/latest), copy it to your phone and open it. Android will ask you to allow installs from your browser or file manager the first time.

Requires Android 8.0 (API 26) or newer.

## Features

### Daily tasks and credits

- Add a task by typing a title and pressing **+** (quick add), or use the sliders icon for full control: difficulty, estimated time, repeat rule, time of day and reminder.
- Tasks can be **one-off**, **every day** or **on chosen weekdays**.
- Credits are `minutes ÷ 10 × difficulty multiplier` (easy ×1, medium ×2, hard ×3), in steps of **0.5**.
  Medium + 30 min = 6 credits, hard + 45 min = 13.5 credits.
- Enter **0 minutes** and the task is worth 0 credits. It costs nothing if you miss it, so it works as a plain reminder.
- When a day ends, every unfinished task loses half its credit. An unfinished one-off task moves to the next day.
- Long-press a task to enter the time it really took before completing it. Reports use the real time.
- Browse any past or future day with the arrows at the top of the Today screen.

### Reminders and alarms

- Give a task a time and choose **none**, **notification** or **alarm**.
- Alarms are scheduled with the Android alarm manager and ring on the alarm volume like a clock app: audible on silent, full screen on the lock screen, with **Done** and **Dismiss** buttons.
- Reminders survive reboots and re-arm themselves if the phone force-stops the app (some manufacturers do this when you swipe it out of recents; Settings shows a tip for your brand).

### Long-term tasks

- Big jobs with a deadline ("Finish the novel") split into steps. Each step earns its own credit.
- Finishing the whole task adds a bonus of 25% of the steps. Going past the deadline costs 5% per day.

### Journal

- A quick notebook for things that are not tasks.
- Write `#tags` in a note. Tags are **case-insensitive**: `#Fitness`, `#fitness` and `#FITNESS` are one tag. A strip at the top filters notes by tag and shows counts.
- Notes can be searched.

### Reports

- **Day**, **Week** and **Month** views: time worked, tasks done and missed, completion rate, credits earned and lost, long-task steps, a breakdown by difficulty and per-day charts.
- Tap a day in the week or month chart to open its detailed day report.
- An optional **end-of-day notification** summarises the day (done, left, credit at risk, steps, journal notes). Tapping it opens the day report.

### Backup

- Save everything (tasks, credits, long-term tasks, journal, settings) to one JSON file and restore it later, for example on a new phone.

<p align="center">
  <img src="docs/screenshots/form.png" width="220" alt="New task form with half credits">
  <img src="docs/screenshots/longdetail.png" width="220" alt="Long-term task with steps">
  <img src="docs/screenshots/journal.png" width="220" alt="Journal with grouped hashtags">
  <img src="docs/screenshots/week.png" width="220" alt="Weekly report">
  <img src="docs/screenshots/settings.png" width="220" alt="Settings with language choice">
</p>

## Privacy

Minto has no analytics and no network code. The release build does not even declare the `INTERNET` permission. Data lives in a local SQLite database; the only way it leaves the phone is the backup file you save yourself.

Permissions it asks for, and why:

| Permission | Used for |
| --- | --- |
| Notifications | task reminders and the end-of-day report |
| Exact alarms, full-screen intent, wake lock, foreground service | alarms that ring on time and open on the lock screen |
| Receive boot completed | re-arming alarms after a reboot |
| Ignore battery optimisations | optional, so alarms are not delayed |

## Build from source

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.44 or newer, Dart 3.12) and the Android SDK.

```sh
git clone https://github.com/Tunahanekemen/Minto.git
cd Minto
flutter pub get
flutter test
flutter run                    # debug build on a connected device or emulator
flutter build apk --release    # release APK in build/app/outputs/flutter-apk/
```

Without a keystore the release build is signed with the debug key, which is fine for local use. To sign your own builds, create `android/key.properties`:

```properties
storePassword=...
keyPassword=...
keyAlias=...
storeFile=../minto-release.jks
```

Both `key.properties` and the keystore are git-ignored. Keep the same keystore between versions, otherwise Android refuses to install an update over the old app.

### Project layout

```
lib/
  core/      credit formula, date helpers, day report text
  data/      SQLite schema, models, repository (all business rules)
  l10n/      Strings class: Turkish and English text
  services/  notifications, alarms, backup files
  state/     AppState (provider)
  ui/        screens and widgets
android/app/src/main/kotlin/   native alarm scheduler, service and alarm screen
test/        unit tests for credits, repository, reports and backup
```

### Adding a language

All text lives in `lib/l10n/strings.dart` as `_t('Türkçe', 'English')` pairs. Add a language code to `Strings`, extend `_t`, and add it to the language selector in `lib/ui/settings_page.dart`. Pull requests are welcome.

## Türkçe özet

Minto, günlük görevlerini kredi oyununa çeviren, internetsiz çalışan bir Android uygulamasıdır. Görevin zorluğu ve süresi kredisini belirler (0,5'lik adımlarla; süreye 0 yazarsan kredi 0 olur ve görev saf bir hatırlatıcıya dönüşür). Yaptığın görev kredi kazandırır, gün biterken yapılmayan görev kredinin yarısını düşürür. Uzun süreli görevler, `#etiketli` günlük (büyük/küçük harf fark etmez), gün/hafta/ay raporları, bildirim ve alarm, JSON yedekleme ve Türkçe/İngilizce dil seçeneği vardır. Ayarlar'dan dili değiştirebilirsin. Verilerin yalnızca telefonunda kalır.

## License

[MIT](LICENSE)

# Minto

**A small, offline task app for Android that turns your daily to-do list into a credit game.**

Every task has a difficulty and a time estimate, and together they decide how many credits it is worth. Finish it and you earn the credits. Leave it undone and you lose a few. Spend what you earn on growing trees or on rewards you set for yourself. There is no account, no server and no internet permission: everything stays on your phone.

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
- A **monthly calendar** shows on which days a repeating task was done or missed, with a month summary and streak. Open it from the calendar icon on the task or from Reports.
- Mark a task as **failed** with the ✕ button when you know you will not do it. It costs the same as missing it.

### Pomodoro

- Sits at the top of the Today screen and has its own page. The default cycle is 25+5, 25+5, 25+5, 25+30 minutes; all durations can be changed.
- Choose how a phase ends: **alarm**, **sound**, **vibration** or **silent**. The next phase can start by itself.
- After 30 seconds without a touch the page dims into a sleep screen. You decide whether the timer stays visible on it.
- The countdown keeps going and still alerts you when the app is closed.

### Spending credits: trees

- Grow **one tree at a time** through five stages. Each stage is paid in credits first, then needs a set number of hours of completed tasks. Time worked before paying does not count.
- There are six kinds (oak, pine, sakura, apple, willow, maple), each with its own prices and hours, from 225 to 410 credits and 25 to 46 hours in total. The seed always costs 20.
- The kind stays a mystery until stage three, and a rare golden tree can appear. The **i** button lists every kind's stages.
- Grown trees are kept in your **forest**.

### Your own rewards

- Write down real-life rewards ("one episode", "coffee break") with a price and buy them with credits. A purchase can be undone.

### Reminders and alarms

- Give a task a time and choose **none**, **notification** or **alarm**.
- Alarms are scheduled with the Android alarm manager and ring on the alarm volume like a clock app: audible on silent, full screen on the lock screen, with **Done** and **Dismiss** buttons.
- Reminders survive reboots and re-arm themselves if the phone force-stops the app (some manufacturers do this when you swipe it out of recents; Settings shows a tip for your brand).

### Long-term tasks

- Big jobs with a deadline ("Finish the novel") split into steps. Each step earns its own credit.
- Finishing the whole task adds a bonus of 25% of the steps. Going past the deadline costs 5% per day.
- A step or a whole task can be marked as **failed**. Failing the whole task costs half the credit of its open steps (at least 5).

### Journal

- A quick notebook for things that are not tasks.
- Write `#tags` in a note. Tags are **case-insensitive**: `#Fitness`, `#fitness` and `#FITNESS` are one tag. A strip at the top filters notes by tag and shows counts.
- Notes can be searched.

### Reports

- **Day**, **Week** and **Month** views: time worked, tasks done and missed, completion rate, credits earned and lost, long-task steps, a breakdown by difficulty and per-day charts.
- Tap a day in the week or month chart to open its detailed day report.
- An optional **end-of-day notification** summarises the day (done, left, credit at risk, steps, journal notes). Tapping it opens the day report.

### Backup

- Save everything (tasks, credits, long-term tasks, journal, trees, rewards, settings) to one JSON file and restore it later, for example on a new phone.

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
| Exact alarms, full-screen intent, wake lock, foreground service | alarms and Pomodoro alerts that ring on time and open on the lock screen |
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
  core/      credit formula, date helpers, Pomodoro and tree rules, day report text
  data/      SQLite schema, models, repository (all business rules)
  l10n/      Strings class: Turkish and English text
  services/  notifications, alarms, backup files
  state/     AppState (provider)
  ui/        screens and widgets
android/app/src/main/kotlin/   native alarm scheduler, service and alarm screen
test/        unit tests for credits, repository, reports, backup, Pomodoro and trees
```

### Adding a language

All text lives in `lib/l10n/strings.dart` as `_t('Türkçe', 'English')` pairs. Add a language code to `Strings`, extend `_t`, and add it to the language selector in `lib/ui/settings_page.dart`. Pull requests are welcome.

## Türkçe özet

Minto, günlük görevlerini kredi oyununa çeviren, internetsiz çalışan bir Android uygulamasıdır. Görevin zorluğu ve süresi kredisini belirler (0,5'lik adımlarla; süreye 0 yazarsan kredi 0 olur ve görev saf bir hatırlatıcıya dönüşür). Yaptığın görev kredi kazandırır, gün biterken yapılmayan görev kredinin yarısını düşürür. Uzun süreli görevler, `#etiketli` günlük (büyük/küçük harf fark etmez), gün/hafta/ay raporları, günlük görevler için aylık takvim, "Başarısız" işareti, ayarlanabilir Pomodoro sayacı, bildirim ve alarm, JSON yedekleme ve Türkçe/İngilizce dil seçeneği vardır. Kazandığın kredilerle aynı anda tek bir ağaç yetiştirirsin (beş aşama; her biri önce kredi, sonra görev süresi ister ve yetişen ağaçlar ormanında birikir) ya da kendi belirlediğin ödülleri alırsın. Ayarlar'dan dili değiştirebilirsin. Verilerin yalnızca telefonunda kalır.

## License

[MIT](LICENSE)

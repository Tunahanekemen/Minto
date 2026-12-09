import '../l10n/strings.dart';

/// Gün anahtarları `yyyy-MM-dd` biçiminde saklanır; bu sayede string
/// karşılaştırması tarih karşılaştırmasıyla aynı sonucu verir.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String key) {
  final p = key.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

/// Yaz saati geçişlerinden etkilenmemek için takvim günü üzerinden toplar.
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

String addDaysKey(String key, int n) => dayKey(addDays(parseDay(key), n));

String formatMinutes(int minutes) => S.minutesText(minutes);

/// İki gün anahtarı arasındaki gün farkı (b - a). Yaz saatinden etkilenmez.
int daysBetween(String a, String b) {
  final da = parseDay(a), db = parseDay(b);
  return DateTime.utc(db.year, db.month, db.day)
      .difference(DateTime.utc(da.year, da.month, da.day))
      .inDays;
}

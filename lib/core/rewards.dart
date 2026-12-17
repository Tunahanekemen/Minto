/// Kendi belirlediğin gerçek hayat ödülü ("1 bölüm dizi", "kahve molası"…).
class Reward {
  const Reward({this.id, required this.title, required this.price});
  final int? id;
  final String title;
  final int price;

  Map<String, Object?> toMap() =>
      {if (id != null) 'id': id, 'title': title, 'price': price};

  factory Reward.fromMap(Map<String, Object?> m) => Reward(
      id: m['id'] as int,
      title: m['title'] as String,
      price: m['price'] as int);
}

/// Alınmış bir ödül (kredi defterindeki harcama kaydı).
class Purchase {
  const Purchase(
      {required this.ledgerId,
      required this.date,
      required this.title,
      required this.price});
  final int ledgerId;
  final String date;
  final String title;
  final double price;
}

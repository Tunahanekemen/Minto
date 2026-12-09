import 'package:flutter/services.dart';

/// Android'in kendi dosya seçicisiyle (Dosyalar, Drive vb.) metin dosyası
/// kaydeder ve açar. İzin gerekmez; dosyayı kullanıcı seçer.
class Files {
  static const _ch = MethodChannel('minto/files');

  /// Kaydedildiyse true, kullanıcı vazgeçtiyse false.
  static Future<bool> saveText(String name, String text) async =>
      await _ch.invokeMethod<bool>('save', {'name': name, 'text': text}) ??
      false;

  /// Seçilen dosyanın içeriği; vazgeçildiyse null.
  static Future<String?> openText() => _ch.invokeMethod<String>('open');
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/ai_asistan.dart';

void main() {
  group('AiAsistan.komutCozumle testleri', () {
    test('Mahalle ve rakamla pafta bölme komutu', () {
      final sonuc = AiAsistan.komutCozumle('Yavuz Selim 3 paftaya böl ve başlat');
      expect(sonuc.aksiyon, 'bol_ve_baslat');
      expect(sonuc.paftaSayisi, 3);
      expect(sonuc.mahalle, isNotNull);
      expect(sonuc.mahalle!.contains('yavuz selim'), isTrue);
    });

    test('Yazıyla söylenen sayıyı (iki / üç / dört) rakama çevirme', () {
      final sonuc2 = AiAsistan.komutCozumle('Aksu iki paftaya böl');
      expect(sonuc2.aksiyon, 'bol_ve_baslat');
      expect(sonuc2.paftaSayisi, 2);

      final sonuc4 = AiAsistan.komutCozumle('Bertiz dört paftaya böl');
      expect(sonuc4.aksiyon, 'bol_ve_baslat');
      expect(sonuc4.paftaSayisi, 4);
    });

    test('Mevcut bir paftaya gitme komutu (pafta_sec)', () {
      final sonuc = AiAsistan.komutCozumle('2 numaralı paftaya git');
      expect(sonuc.aksiyon, 'pafta_sec');
      expect(sonuc.secilenPaftaNo, 2);
    });

    test('Pafta sayısı olmadan sadece adres/rota komutu', () {
      final sonuc = AiAsistan.komutCozumle('Şerefoğlu götür');
      expect(sonuc.aksiyon, 'rota_ciz');
      expect(sonuc.paftaSayisi, isNull);
      expect(sonuc.mahalle, isNotNull);
      expect(sonuc.mahalle!.contains('şerefoğlu'), isTrue);
    });
  });
}

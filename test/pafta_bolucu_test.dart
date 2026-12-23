import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mobile_app/pafta_bolucu.dart';

void main() {
  group('PaftaBolucu.enUygunBaslangic testleri', () {
    test('Boş sokak/nokta listesinde null veya güvenli değer döndürme', () {
      final sonuc = PaftaBolucu.enUygunBaslangic(
        [],
        const LatLng(37.5847, 36.9371), // Kahramanmaraş merkez
      );
      expect(sonuc, isNull);
    });

    test('Tek nokta verildiğinde doğrudan o noktayı döndürme', () {
      const tekNokta = LatLng(37.5850, 36.9380);
      final sonuc = PaftaBolucu.enUygunBaslangic(
        [tekNokta],
        const LatLng(37.5800, 36.9300),
      );
      expect(sonuc, isNotNull);
      expect(sonuc!.latitude, closeTo(tekNokta.latitude, 0.0001));
      expect(sonuc.longitude, closeTo(tekNokta.longitude, 0.0001));
    });

    test('Birden fazla nokta arasında araç konumuna en yakın başlangıç noktasını seçme', () {
      const aracKonumu = LatLng(37.5847, 36.9371);
      const yakinNokta = LatLng(37.5852, 36.9375);
      const uzakNokta1 = LatLng(37.5950, 36.9500);
      const uzakNokta2 = LatLng(37.5700, 36.9200);

      final sonuc = PaftaBolucu.enUygunBaslangic(
        [uzakNokta1, yakinNokta, uzakNokta2],
        aracKonumu,
      );

      expect(sonuc, isNotNull);
      expect(sonuc!.latitude, closeTo(yakinNokta.latitude, 0.0001));
      expect(sonuc.longitude, closeTo(yakinNokta.longitude, 0.0001));
    });
  });
}

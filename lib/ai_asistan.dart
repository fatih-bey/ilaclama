class AiKomutSonuc {
  final String? mahalle;
  final int? paftaSayisi;
  final String aksiyon; // 'bol_ve_baslat', 'rota_ciz', 'pafta_sec'
  final int? secilenPaftaNo;

  AiKomutSonuc({
    this.mahalle,
    this.paftaSayisi,
    required this.aksiyon,
    this.secilenPaftaNo,
  });
}

class AiAsistan {
  // Türkçe sesli komutu (ör: "Yavuz Selim Mahallesi'ni 3 paftaya böl ve başlat") analiz eder
  static AiKomutSonuc komutCozumle(String hamMetin) {
    final metin = hamMetin.toLowerCase().trim();

    // 1. Yazıyla söylenen sayıları rakama çevir
    final sayiSozluk = {
      'iki': '2',
      'üç': '3',
      'uc': '3',
      'dört': '4',
      'dort': '4',
      'beş': '5',
      'bes': '5',
      'bir': '1',
    };
    String islenmis = metin;
    sayiSozluk.forEach((k, v) {
      islenmis = islenmis.replaceAll(RegExp('\\b$k\\b'), v);
    });

    // 2. Pafta sayısını yakala (ör: "3 pafta", "3 paftaya")
    int? paftaSayisi;
    final paftaMatch = RegExp(r'([2-4])\s*pafta').firstMatch(islenmis);
    if (paftaMatch != null) {
      paftaSayisi = int.tryParse(paftaMatch.group(1)!);
    }

    // 3. Tek bir pafta numarasına gitme komutu (ör: "2 numaralı paftaya git", "2. pafta")
    int? secilenPaftaNo;
    final secimMatch = RegExp(r'([1-4])\s*(\.|numaralı|numarali)?\s*pafta').firstMatch(islenmis);
    if (secimMatch != null && !islenmis.contains('böl') && !islenmis.contains('bol')) {
      secilenPaftaNo = int.tryParse(secimMatch.group(1)!);
      return AiKomutSonuc(
        aksiyon: 'pafta_sec',
        secilenPaftaNo: secilenPaftaNo,
      );
    }

    // 4. Mahalle / adres adını temizleyip çıkar
    String temiz = islenmis
        .replaceAll(RegExp(r'([1-4])\s*pafta\w*'), '')
        .replaceAll(RegExp(r'\b(böl|bol|paftaya|pafta|ve|en|yakınından|yakinindan|başlat|baslat|beni|götür|gotur|yönlendir|yonlendir|rota|çiz|ciz|git|lütfen|lutfen|ac|aç)\b'), ' ')
        .replaceAll(RegExp(r'[^\w\sçğıöşüÇĞİÖŞÜ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (paftaSayisi != null) {
      return AiKomutSonuc(
        mahalle: temiz.isNotEmpty ? temiz : null,
        paftaSayisi: paftaSayisi,
        aksiyon: 'bol_ve_baslat',
      );
    }

    return AiKomutSonuc(
      mahalle: temiz.isNotEmpty ? temiz : null,
      aksiyon: 'rota_ciz',
    );
  }
}

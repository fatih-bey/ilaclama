import 'dart:math' as m;
import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';

class PaftaBolucu {
  static Future<List<List<LatLng>>> bol(List<LatLng> sinir, int adet) async {
    if (sinir.length < 3 || adet < 2) return [];
    final a = sinir.map((p) => p.latitude).reduce(m.min), b = sinir.map((p) => p.latitude).reduce(m.max);
    final c = sinir.map((p) => p.longitude).reduce(m.min), d = sinir.map((p) => p.longitude).reduce(m.max);
    final q = '[out:json][timeout:20];(way["building"]($a,$c,$b,$d);way["highway"~"residential|living_street|unclassified"]($a,$c,$b,$d););out center 1500;';
    final pts = <LatLng>[];
    try {
      final r = await Dio().post('https://overpass-api.de/api/interpreter', data: q, options: Options(contentType: Headers.textPlainContentType));
      for (final e in (r.data['elements'] as List? ?? [])) {
        final ct = e['center'];
        if (ct != null) {
          final p = LatLng(double.parse('${ct['lat']}'), double.parse('${ct['lon']}'));
          if (_icinde(p, sinir)) pts.add(p);
        }
      }
    } catch (_) { return []; }
    if (pts.length < adet * 3) return [];
    final rng = m.Random(42);
    var mrk = List.generate(adet, (_) => pts[rng.nextInt(pts.length)]);
    var kum = List.generate(adet, (_) => <LatLng>[]);
    for (int i = 0; i < 12; i++) {
      kum = List.generate(adet, (_) => <LatLng>[]);
      for (final p in pts) {
        int en = 0; double md = double.infinity;
        for (int k = 0; k < adet; k++) {
          final dd = m.pow(p.latitude - mrk[k].latitude, 2) + m.pow(p.longitude - mrk[k].longitude, 2);
          if (dd < md) { md = dd.toDouble(); en = k; }
        }
        kum[en].add(p);
      }
      for (int k = 0; k < adet; k++) {
        if (kum[k].isNotEmpty) mrk[k] = LatLng(kum[k].map((e) => e.latitude).reduce((x, y) => x + y) / kum[k].length, kum[k].map((e) => e.longitude).reduce((x, y) => x + y) / kum[k].length);
      }
    }
    return kum.where((k) => k.length >= 3).map(_hull).where((h) => h.length >= 3).toList();
  }

  static List<LatLng> _hull(List<LatLng> pts) {
    final s = List<LatLng>.from(pts)..sort((x, y) => x.longitude != y.longitude ? x.longitude.compareTo(y.longitude) : x.latitude.compareTo(y.latitude));
    double cr(LatLng o, LatLng a, LatLng b) => (a.longitude - o.longitude) * (b.latitude - o.latitude) - (a.latitude - o.latitude) * (b.longitude - o.longitude);
    final l = <LatLng>[], u = <LatLng>[];
    for (final p in s) { while (l.length >= 2 && cr(l[l.length - 2], l.last, p) <= 0) l.removeLast(); l.add(p); }
    for (final p in s.reversed) { while (u.length >= 2 && cr(u[u.length - 2], u.last, p) <= 0) u.removeLast(); u.add(p); }
    l.removeLast(); u.removeLast();
    return [...l, ...u];
  }

  static bool _icinde(LatLng p, List<LatLng> poly) {
    bool c = false;
    for (int i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      if ((poly[i].latitude > p.latitude) != (poly[j].latitude > p.latitude) &&
          p.longitude < (poly[j].longitude - poly[i].longitude) * (p.latitude - poly[i].latitude) / (poly[j].latitude - poly[i].latitude) + poly[i].longitude) c = !c;
    }
    return c;
  }

  /// Verilen pafta noktaları içinden aracın o anki konumuna en yakın başlangıç noktasını döndürür.
  static LatLng enUygunBaslangic(List<LatLng> pafta, LatLng mevcutKonum) {
    if (pafta.isEmpty) return mevcutKonum;
    const distance = Distance();
    LatLng enYakin = pafta.first;
    double minMesafe = distance.as(LengthUnit.Meter, mevcutKonum, enYakin);
    for (final nokta in pafta.skip(1)) {
      final d = distance.as(LengthUnit.Meter, mevcutKonum, nokta);
      if (d < minMesafe) {
        minMesafe = d;
        enYakin = nokta;
      }
    }
    return enYakin;
  }
}

import 'dart:math' as m;
import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';

class PaftaBolucu {
  static Future<List<List<LatLng>>> bol(List<LatLng> sinir, int adet) async {
    if (sinir.length < 3 || adet < 2) return [];
    final a = sinir.map((p) => p.latitude).reduce(m.min), b = sinir.map((p) => p.latitude).reduce(m.max);
    final c = sinir.map((p) => p.longitude).reduce(m.min), d = sinir.map((p) => p.longitude).reduce(m.max);
    final q = '[out:json][timeout:12];(way["building"]($a,$c,$b,$d);way["highway"~"residential|living_street|unclassified|tertiary|secondary"]($a,$c,$b,$d););out center 1500;';

    final pts = <LatLng>[];
    final endpoints = [
      'https://overpass-api.de/api/interpreter',
      'https://overpass.kumi.systems/api/interpreter',
      'https://lz4.overpass-api.de/api/interpreter',
    ];

    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 12),
    ));

    for (final url in endpoints) {
      try {
        final r = await dio.post(
          url,
          data: q,
          options: Options(contentType: Headers.textPlainContentType),
        );
        for (final e in (r.data['elements'] as List? ?? [])) {
          final ct = e['center'];
          if (ct != null) {
            final p = LatLng(double.parse('${ct['lat']}'), double.parse('${ct['lon']}'));
            if (_icinde(p, sinir)) pts.add(p);
          }
        }
        if (pts.length >= adet * 3) break;
      } catch (_) {}
    }

    if (pts.length < adet * 3) {
      pts.clear();
      const int adim = 18;
      for (int i = 0; i <= adim; i++) {
        for (int j = 0; j <= adim; j++) {
          final p = LatLng(a + (b - a) * (i / adim), c + (d - c) * (j / adim));
          if (_icinde(p, sinir)) pts.add(p);
        }
      }
      if (pts.length < adet * 3) {
        for (int i = 0; i <= adim; i++) {
          for (int j = 0; j <= adim; j++) {
            pts.add(LatLng(a + (b - a) * (i / adim), c + (d - c) * (j / adim)));
          }
        }
      }
    }

    final rng = m.Random(42);
    var mrk = List.generate(adet, (_) => pts[rng.nextInt(pts.length)]);
    var kum = List.generate(adet, (_) => <LatLng>[]);
    for (int i = 0; i < 12; i++) {
      kum = List.generate(adet, (_) => <LatLng>[]);
      for (final p in pts) {
        int en = 0;
        double md = double.infinity;
        for (int k = 0; k < adet; k++) {
          final dd = m.pow(p.latitude - mrk[k].latitude, 2) + m.pow(p.longitude - mrk[k].longitude, 2);
          if (dd < md) {
            md = dd.toDouble();
            en = k;
          }
        }
        kum[en].add(p);
      }
      for (int k = 0; k < adet; k++) {
        if (kum[k].isNotEmpty) {
          mrk[k] = LatLng(
            kum[k].map((e) => e.latitude).reduce((x, y) => x + y) / kum[k].length,
            kum[k].map((e) => e.longitude).reduce((x, y) => x + y) / kum[k].length,
          );
        }
      }
    }
    return kum.where((k) => k.length >= 3).map(_hull).where((h) => h.length >= 3).toList();
  }

  static List<LatLng> _hull(List<LatLng> pts) {
    final s = List<LatLng>.from(pts)
      ..sort((x, y) => x.longitude != y.longitude ? x.longitude.compareTo(y.longitude) : x.latitude.compareTo(y.latitude));
    double cr(LatLng o, LatLng a, LatLng b) =>
        (a.longitude - o.longitude) * (b.latitude - o.latitude) - (a.latitude - o.latitude) * (b.longitude - o.longitude);
    final l = <LatLng>[], u = <LatLng>[];
    for (final p in s) {
      while (l.length >= 2 && cr(l[l.length - 2], l.last, p) <= 0) l.removeLast();
      l.add(p);
    }
    for (final p in s.reversed) {
      while (u.length >= 2 && cr(u[u.length - 2], u.last, p) <= 0) u.removeLast();
      u.add(p);
    }
    l.removeLast();
    u.removeLast();
    return [...l, ...u];
  }

  static bool _icinde(LatLng p, List<LatLng> poly) {
    bool c = false;
    for (int i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      if ((poly[i].latitude > p.latitude) != (poly[j].latitude > p.latitude) &&
          p.longitude <
              (poly[j].longitude - poly[i].longitude) * (p.latitude - poly[i].latitude) / (poly[j].latitude - poly[i].latitude) +
                  poly[i].longitude) {
        c = !c;
      }
    }
    return c;
  }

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

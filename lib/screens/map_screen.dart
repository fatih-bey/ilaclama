import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import '../ai_asistan.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import '../api_client.dart';
import '../db_helper.dart';
import '../pafta_bolucu.dart';
import '../main.dart';

class MapScreen extends StatefulWidget {
  final int taskId;
  final List streets;
  const MapScreen({Key? key, required this.taskId, required this.streets}) : super(key: key);
  @override
  _MapScreenState createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController mapController = MapController();
  StreamSubscription<Position>? positionStream;
  List polylineHistory = [];
  List<LatLng> routeToDestination = [];
  List dynamicStreets = [];
  LatLng? zoneCenter;
  List<List<LatLng>> zonePolygons = [];
  bool cizimModu = false;
  bool gezinmeModu = true;
  List<LatLng> cizilenNoktalar = [];
  List<List<LatLng>> subPaftalar = [];
  int? seciliPaftaIndex;
  bool paftaBolunuyor = false;
  double zoneRadiusKm = 1.5;
  final Dio dio = getApiDio();
  LatLng currentCenter = const LatLng(37.5753, 36.9228);
  List completedStreets = [];
  final FlutterTts flutterTts = FlutterTts();
  final ImagePicker _picker = ImagePicker();
  double currentSpeed = 0.0;
  bool isTracking = true;
  bool isMachineOn = false;
  String mapLayerType = 'street';
  bool showRainRadar = false;
  bool aiRouteActive = false;
  BluetoothDevice? connectedDevice;
  StreamSubscription? bleSubscription;

  double _calculateBearing(double startLat, double startLng, double destLat, double destLng) {
    var startLatRad = startLat * (math.pi / 180.0);
    var startLngRad = startLng * (math.pi / 180.0);
    var destLatRad = destLat * (math.pi / 180.0);
    var destLngRad = destLng * (math.pi / 180.0);

    var y = math.sin(destLngRad - startLngRad) * math.cos(destLatRad);
    var x = math.cos(startLatRad) * math.sin(destLatRad) -
        math.sin(startLatRad) * math.cos(destLatRad) * math.cos(destLngRad - startLngRad);

    var brng = math.atan2(y, x);
    return (brng * 180.0 / math.pi + 360.0) % 360.0;
  }

  void showBleScanDialog() async {
    await [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.location].request();
    showDialog(
      context: context,
      builder: (ctx) {
        FlutterBluePlus.startScan(timeout: const Duration(seconds: 4));
        return AlertDialog(
          title: const Text("İlaçlama Makineleri"),
          content: SizedBox(
            height: 300,
            width: double.maxFinite,
            child: StreamBuilder<List<ScanResult>>(
              stream: FlutterBluePlus.scanResults,
              builder: (c, snapshot) {
                if (snapshot.hasData) {
                  return ListView.builder(
                    itemCount: snapshot.data!.length,
                    itemBuilder: (c, i) {
                      var res = snapshot.data![i];
                      return ListTile(
                        leading: const Icon(Icons.bluetooth),
                        title: Text(res.device.platformName.isEmpty ? "Bilinmeyen Cihaz" : res.device.platformName),
                        subtitle: Text(res.device.remoteId.toString()),
                        onTap: () async {
                          FlutterBluePlus.stopScan();
                          Navigator.pop(ctx);
                          connectToMachine(res.device);
                        },
                      );
                    },
                  );
                }
                return const Center(child: CircularProgressIndicator());
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                FlutterBluePlus.stopScan();
                Navigator.pop(ctx);
              },
              child: const Text("İptal"),
            ),
          ],
        );
      },
    );
  }

  void connectToMachine(BluetoothDevice device) async {
    setState(() => isMachineOn = false);
    try {
      await device.connect();
      setState(() => connectedDevice = device);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("${device.platformName} makinesine bağlanıldı!")));

      List<BluetoothService> services = await device.discoverServices();
      for (var s in services) {
        for (var c in s.characteristics) {
          if (c.properties.notify || c.properties.read) {
            await c.setNotifyValue(true);
            bleSubscription = c.lastValueStream.listen((value) {
              if (value.isNotEmpty) {
                bool isOn = value[0] == 1;
                if (isMachineOn != isOn) {
                  setState(() => isMachineOn = isOn);
                  _konus(isOn ? "İlaç pompası açıldı." : "İlaç pompası kapatıldı.");
                }
              }
            });
            break;
          }
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bağlantı hatası!")));
    }
  }

  @override
  void dispose() {
    bleSubscription?.cancel();
    connectedDevice?.disconnect();
    positionStream?.cancel();
    super.dispose();
  }

  LatLngBounds _getPolygonBounds(List<List<LatLng>> polygons) {
    double minLat = polygons[0][0].latitude;
    double maxLat = polygons[0][0].latitude;
    double minLng = polygons[0][0].longitude;
    double maxLng = polygons[0][0].longitude;
    for (var poly in polygons) {
      for (var p in poly) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }
    }
    return LatLngBounds(LatLng(minLat, minLng), LatLng(maxLat, maxLng));
  }

  @override
  void initState() {
    super.initState();
    initTts();
    dynamicStreets = List.from(widget.streets);
    fetchTaskDetails();
    requestPermissions();

    Connectivity().onConnectivityChanged.listen((List<ConnectivityResult> result) {
      if (!result.contains(ConnectivityResult.none)) {
        syncOfflineLocations();
      }
    });
  }

  void fetchTaskDetails() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    int userId = prefs.getInt('user_id') ?? 0;
    try {
      var res = await dio.get("$API_URL/get_my_task.php?user_id=$userId");
      if (res.data['status'] == 'success') {
        var data = res.data['data'];

        if (data['zone_id'] != null) {
          try {
            var nomRes = await dio.get("$API_URL/get_neighborhood_polygon.php?zone_id=${data['zone_id']}");
            if (nomRes.data['status'] == 'success' && nomRes.data['geojson'] != null) {
              var geo = nomRes.data['geojson'];
              if (geo['type'] == 'Polygon') {
                List coords = geo['coordinates'][0];
                List<LatLng> polygon = [];
                for (var point in coords) {
                  polygon.add(LatLng(point[1], point[0]));
                }
                zonePolygons = [polygon];
              } else if (geo['type'] == 'MultiPolygon') {
                List coords = geo['coordinates'][0][0];
                List<LatLng> polygon = [];
                for (var point in coords) {
                  polygon.add(LatLng(point[1], point[0]));
                }
                zonePolygons = [polygon];
              }
              if (zonePolygons.isNotEmpty) {
                Future.delayed(const Duration(milliseconds: 500), () {
                  mapController.fitCamera(
                    CameraFit.bounds(
                      bounds: _getPolygonBounds(zonePolygons),
                      padding: const EdgeInsets.all(30.0),
                    ),
                  );
                });
              }
            } else {
              print("TKGM Polygon not found for zone");
            }
          } catch (e) {
            print("Error parsing local polygon: $e");
          }
        }

        if (mounted) {
          setState(() {
            if (data['streets'] != null) {
              dynamicStreets = data['streets'];
            }
            if (data['center_lat'] != null && data['center_lng'] != null) {
              zoneCenter = LatLng(double.parse(data['center_lat'].toString()), double.parse(data['center_lng'].toString()));
              zoneRadiusKm = double.parse((data['radius_km'] ?? 1.5).toString());
              if (currentCenter.latitude != 37.5753) {
                fetchRouteToZone(currentCenter, zoneCenter!);
              }
            }
          });
        }
      }
    } catch (e) {}
  }

  final AudioPlayer _audioPlayer = AudioPlayer();

  Future<void> _konus(String metin) async {
    try {
      await _audioPlayer.stop();
      await flutterTts.stop();
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(milliseconds: 2500),
        receiveTimeout: const Duration(milliseconds: 4000),
        responseType: ResponseType.bytes,
      ));
      final resp = await dio.post<List<int>>(
        "https://kumanda.fsconnect.com.tr/tts",
        data: {"metin": metin, "ses": "tr-TR-EmelNeural"},
        options: Options(headers: {"X-Kumanda-Token": "b10e0502ab92172d6c6f85256c320c5174d0e7a7195e8101"}),
      );
      if (resp.statusCode == 200 && resp.data != null && resp.data!.isNotEmpty) {
        await _audioPlayer.setVolume(1.0);
        await _audioPlayer.play(BytesSource(Uint8List.fromList(resp.data!)));
        return;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("TTS Hata: $e"), duration: const Duration(seconds: 3)));
      }
    }
    await flutterTts.speak(metin);
  }

  void initTts() async {
    await flutterTts.setLanguage("tr-TR");
    await flutterTts.setPitch(0.88);
    await flutterTts.setSpeechRate(0.45);
    await flutterTts.setVolume(1.0);
  }

  void requestPermissions() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
      startTracking();
    }
  }

  Future<void> fetchRouteToZone(LatLng current, LatLng dest) async {
    try {
      var res = await dio.get("https://router.project-osrm.org/route/v1/driving/${current.longitude},${current.latitude};${dest.longitude},${dest.latitude}?overview=full&geometries=geojson");
      if (res.data['code'] == 'Ok') {
        List coords = res.data['routes'][0]['geometry']['coordinates'];
        setState(() {
          routeToDestination = coords.map((c) => LatLng(double.parse(c[1].toString()), double.parse(c[0].toString()))).toList();
        });
      }
    } catch (e) {}
  }

  void startTracking() async {
    try {
      Position? initialPos = await Geolocator.getLastKnownPosition();
      initialPos ??= await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high, timeLimit: const Duration(seconds: 5));
      setState(() {
        currentCenter = LatLng(initialPos!.latitude, initialPos.longitude);
        polylineHistory.add({"lat": currentCenter.latitude, "lng": currentCenter.longitude, "is_inside": false});
      });
      mapController.move(currentCenter, 18.0);
      if (zoneCenter != null) {
        fetchRouteToZone(currentCenter, zoneCenter!);
      }
      sendLocationToBackend(initialPos.latitude, initialPos.longitude, 0.0);
    } catch (e) {}

    LocationSettings locationSettings;
    if (defaultTargetPlatform == TargetPlatform.android) {
      locationSettings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        forceLocationManager: true,
        intervalDuration: const Duration(seconds: 3),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationText: "Arka planda konumunuzu takip ediliyor.",
          notificationTitle: "İlaçlama Takip",
          enableWakeLock: true,
        ),
      );
    } else {
      locationSettings = const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      );
    }
    positionStream = Geolocator.getPositionStream(locationSettings: locationSettings).listen((Position position) {
      LatLng currentLatLng = LatLng(position.latitude, position.longitude);
      double speedKmH = position.speed * 3.6;

      setState(() {
        currentCenter = currentLatLng;
        currentSpeed = speedKmH;
        bool isInside = zonePolygons.any((poly) => _isPointInPolygon(currentLatLng, poly));
        polylineHistory.add({"lat": currentLatLng.latitude, "lng": currentLatLng.longitude, "is_inside": isInside});
      });
      if (isTracking) {
        mapController.move(currentLatLng, mapController.camera.zoom);
        if (speedKmH > 5.0 && position.heading >= 0) {
          try {
            mapController.rotate(position.heading);
          } catch (e) {}
        }
      }

      if (speedKmH > 35.0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("DİKKAT: Hız sınırını aştınız! Lütfen yavaşlayın.", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
      }

      sendLocationToBackend(position.latitude, position.longitude, speedKmH);
    });
  }

  bool _isPointInPolygon(LatLng point, List<LatLng> polygon) {
    if (polygon.isEmpty) return true;
    int intersectCount = 0;
    for (int j = 0; j < polygon.length - 1; j++) {
      if (_rayCastIntersect(point, polygon[j], polygon[j + 1])) {
        intersectCount++;
      }
    }
    return (intersectCount % 2) == 1;
  }

  bool _rayCastIntersect(LatLng point, LatLng vertA, LatLng vertB) {
    double aY = vertA.latitude;
    double bY = vertB.latitude;
    double aX = vertA.longitude;
    double bX = vertB.longitude;
    double pY = point.latitude;
    double pX = point.longitude;
    if ((aY > pY && bY > pY) || (aY < pY && bY < pY) || (aX < pX && bX < pX)) {
      return false;
    }
    double m = (aY == bY) ? 0 : (bX - aX) / (bY - aY);
    double bee = -aY * m + aX;
    double x = pY * m + bee;
    return x > pX;
  }

  void sendLocationToBackend(double lat, double lng, double speed) async {
    if (isMachineOn) {
      for (var street in dynamicStreets) {
        if (street['lat'] != null && street['lng'] != null && street['id'] != null) {
          if (!completedStreets.contains(street['id'])) {
            double sLat = double.parse(street['lat'].toString());
            double sLng = double.parse(street['lng'].toString());
            double dist = Geolocator.distanceBetween(lat, lng, sLat, sLng);
            if (dist < 40.0) {
              setState(() => completedStreets.add(street['id']));
              _sokakTamamlaGonder(street['id']);
              _konus("${street['street_name']} tamamlandı");
            }
          }
        }
      }
    }

    bool isInside = true;
    if (zonePolygons.isNotEmpty) {
      isInside = zonePolygons.any((poly) => _isPointInPolygon(LatLng(lat, lng), poly));
    }

    Map<String, dynamic> newLoc = {
      "latitude": lat,
      "longitude": lng,
      "speed": speed,
      "is_inside": isInside ? 1 : 0,
      "task_id": widget.taskId,
    };

    await DatabaseHelper.instance.insertLocation(newLoc);
    syncOfflineLocations();
  }

  Future<void> syncOfflineLocations() async {
    var connectivityResults = await Connectivity().checkConnectivity();
    if (connectivityResults.contains(ConnectivityResult.none)) return;

    var unsynced = await DatabaseHelper.instance.getUnsyncedLocations();
    if (unsynced.isEmpty) return;

    try {
      var response = await dio.post("$API_URL/update_location.php", data: {
        "task_id": widget.taskId,
        "locations": unsynced
            .map((e) => {
                  "latitude": e['latitude'],
                  "longitude": e['longitude'],
                  "speed": e['speed'],
                  "is_inside": e['is_inside'],
                  "timestamp": DateTime.now().toIso8601String(),
                })
            .toList(),
      });

      if (response.data['status'] == 'success') {
        await DatabaseHelper.instance.clearSyncedLocations();
      }
    } catch (e) {}
  }

  Future<void> _sendSOS() async {
    bool confirm = await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text("ACİL DURUM!"),
            content: const Text("Merkeze SOS Panik alarmı göndermek istediğinize emin misiniz?"),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("İptal")),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text("EVET, GÖNDER", style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirm) return;

    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      int companyId = prefs.getInt('company_id') ?? 0;
      var res = await dio.post('$API_URL/send_sos.php', data: {
        "company_id": companyId,
        "task_id": widget.taskId,
        "message": "🚨 ŞOFÖR ACİL DURUM (SOS) BİLDİRDİ!",
      });
      if (res.data['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("SOS Sinyali Merkeze İletildi!", style: TextStyle(color: Colors.white)), backgroundColor: Colors.red),
        );
        _konus("Acil durum sinyali merkeze iletildi.");
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Hata: ${res.data['message']}")));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Sunucu Hatası: $e")));
    }
  }

  void reportIssue() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.camera, imageQuality: 50);
    if (image == null) return;
    TextEditingController noteCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Olay Bildirimi"),
        content: TextField(controller: noteCtrl, decoration: const InputDecoration(hintText: "Sorunu Yazın (Örn: Yol kapalı)"), maxLines: 3),
        actions: [
          TextButton(child: const Text("İptal"), onPressed: () => Navigator.pop(context)),
          ElevatedButton(
            child: const Text("Gönder"),
            onPressed: () async {
              Navigator.pop(context);
              try {
                FormData formData = FormData.fromMap({
                  "task_id": widget.taskId,
                  "latitude": currentCenter.latitude,
                  "longitude": currentCenter.longitude,
                  "note": noteCtrl.text,
                  "photo": await MultipartFile.fromFile(image.path, filename: "photo.jpg"),
                });
                var response = await dio.post("$API_URL/upload_report.php", data: formData);
                if (response.data['status'] == 'success') {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bildirildi!"), backgroundColor: Colors.green));
                }
              } catch (e) {}
            },
          ),
        ],
      ),
    );
  }

  void endTask() async {
    bool confirm = await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text("Görevi Bitir"),
            content: const Text("Bu görevi bitirmek istediğinize emin misiniz?"),
            actions: [
              TextButton(child: const Text("İptal"), onPressed: () => Navigator.pop(context, false)),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(context, true),
                child: const Text("Bitir", style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirm) return;

    positionStream?.cancel();
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('active_task_id');
    await dio.post("$API_URL/end_task.php", data: {"task_id": widget.taskId});

    Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => TaskSummaryScreen(taskId: widget.taskId)));
  }
  void _kendimCizToggle() {
    setState(() {
      cizimModu = !cizimModu;
      if (cizimModu) {
        cizilenNoktalar.clear();
        gezinmeModu = true;
        if (zonePolygons.isNotEmpty) {

          mapController.fitCamera(CameraFit.bounds(bounds: _getPolygonBounds(zonePolygons), padding: const EdgeInsets.all(40)));

        } else {

          mapController.move(zoneCenter ?? currentCenter, 17.0);

        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Çizim modu açık: Önce haritada gezinin, sonra 'Nokta Ekle'ye basın.")),
        );
      }
    });
  }

  void _cizimiKaydet() {
    if (cizilenNoktalar.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("En az 3 köşe noktası seçmelisiniz.")),
      );
      return;
    }
    setState(() {
      subPaftalar.add(List<LatLng>.from(cizilenNoktalar));
      cizilenNoktalar.clear();
      cizimModu = false;
      gezinmeModu = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Kendi paftanız kaydedildi! Göreve başlayabilirsiniz.")),
    );
  }
  Future<void> _paftayaBolDialog() async {

    if (zonePolygons.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Önce mahalle sınırı yüklenmeli.")));
      return;
    }
    int? secim = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text("Kaç paftaya bölünsün?"),
        children: [2, 3, 4].map((n) => SimpleDialogOption(onPressed: () => Navigator.pop(ctx, n), child: Text("$n Pafta (Sadece Yerleşim)"))).toList(),
      ),
    );
    if (secim == null) return;
    setState(() => paftaBolunuyor = true);
    final sonuc = await PaftaBolucu.bol(zonePolygons.first, secim);
    setState(() { paftaBolunuyor = false; subPaftalar = sonuc; });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(sonuc.isEmpty ? "Yerleşim alanı bulunamadı." : "${sonuc.length} pafta oluşturuldu!")));
  }

  Future<void> _sokakTamamlaGonder(int streetId) async {
    try {
      await dio.post("$API_URL/complete_street.php", data: {"task_id": widget.taskId, "street_id": streetId});
      await _offlineSokaklariGonder();
    } catch (_) {
      await DatabaseHelper.instance.insertCompletedStreet(widget.taskId, streetId);
    }
  }

  Future<void> _offlineSokaklariGonder() async {
    try {
      final bekleyenler = await DatabaseHelper.instance.getUnsyncedStreets();
      if (bekleyenler.isEmpty) return;
      for (final s in bekleyenler) {
        await dio.post("$API_URL/complete_street.php", data: {
          "task_id": s['task_id'],
          "street_id": s['street_id'],
        });
      }
      await DatabaseHelper.instance.clearSyncedStreets();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("TTS Hata: $e"), duration: const Duration(seconds: 3)));
      }
    }
  }

  Future<void> _aiAsistanDialog() async {
    final speech = stt.SpeechToText();
    final hazir = await speech.initialize();
    if (!hazir) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Mikrofon izni gerekli veya ses tanıma kullanılamıyor.")),
      );
      return;
    }

    String algilanan = "";
    bool basladi = false;
    bool kapandi = false;

    final sonucMetin = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            if (!basladi) {
              basladi = true;
              speech.listen(
                localeId: 'tr_TR',
                listenFor: const Duration(seconds: 12),
                pauseFor: const Duration(seconds: 2),
                onResult: (val) {
                  algilanan = val.recognizedWords;
                  if (ctx.mounted) {
                    setDialogState(() {});
                  }
                  if (val.finalResult && !kapandi && algilanan.trim().isNotEmpty) {
                    kapandi = true;
                    speech.stop();
                    Navigator.pop(ctx, algilanan.trim());
                  }
                },
              );
            }
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.auto_awesome, color: Colors.amber),
                  SizedBox(width: 8),
                  Text("AI Asistan"),
                ],
              ),
              content: Text(
                algilanan.isEmpty
                    ? "Dinliyorum... Örn: 'Yavuz Selim 2 paftaya böl ve başlat'"
                    : algilanan,
                style: const TextStyle(fontSize: 16),
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    kapandi = true;
                    await speech.stop();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text("İptal"),
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.send),
                  label: const Text("Çalıştır"),
                  onPressed: () async {
                    kapandi = true;
                    await speech.stop();
                    if (ctx.mounted) Navigator.pop(ctx, algilanan.trim());
                  },
                ),
              ],
            );
          },
        );
      },
    );

    await speech.stop();
    if (sonucMetin == null || sonucMetin.isEmpty) return;

    final komut = await AiAsistan.akilliCozumle(sonucMetin, apiToken: 'b10e0502ab92172d6c6f85256c320c5174d0e7a7195e8101');

    // 1. Durum: "2 numaralı paftaya git"
    if (komut.aksiyon == 'pafta_sec' && komut.secilenPaftaNo != null) {
      final idx = komut.secilenPaftaNo! - 1;
      if (idx >= 0 && idx < subPaftalar.length) {
        final baslangic = PaftaBolucu.enUygunBaslangic(subPaftalar[idx], currentCenter);
        await fetchRouteToZone(currentCenter, baslangic);
        mapController.move(baslangic, 17.5);
        await flutterTts.stop();
        _konus("${komut.secilenPaftaNo} numaralı pafta başlangıç noktasına rota çiziliyor");
      } else {
        await flutterTts.stop();
        _konus("Belirttiğiniz numarada pafta bulunamadı");
      }
      return;
    }

    // 2. Durum: Mahalle / adres + pafta bölme
    LatLng? hedefKonum = zoneCenter;
    if (komut.mahalle != null && komut.mahalle!.isNotEmpty) {
      try {
        final res = await Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
          headers: {'User-Agent': 'ilaclama_takip_app/1.0'},
        )).get(
          'https://nominatim.openstreetmap.org/search',
          queryParameters: {
            'q': '${komut.mahalle}, Kahramanmaraş, Türkiye',
            'format': 'json',
            'limit': 1,
          },
        );
        final liste = res.data as List? ?? [];
        if (liste.isNotEmpty) {
          hedefKonum = LatLng(
            double.parse(liste.first['lat'].toString()),
            double.parse(liste.first['lon'].toString()),
          );
          mapController.move(hedefKonum, 16.5);
        }
      } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("TTS Hata: $e"), duration: const Duration(seconds: 3)));
      }
    }
    }

    if (komut.aksiyon == 'bol_ve_baslat' && komut.paftaSayisi != null) {
      if (zonePolygons.isNotEmpty) {
        setState(() => paftaBolunuyor = true);
        final bolunen = await PaftaBolucu.bol(zonePolygons.first, komut.paftaSayisi!);
        setState(() {
          paftaBolunuyor = false;
          subPaftalar = bolunen;
        });
        if (bolunen.isNotEmpty) {
          final baslangic = PaftaBolucu.enUygunBaslangic(bolunen.first, currentCenter);
          await fetchRouteToZone(currentCenter, baslangic);
          mapController.move(baslangic, 17.0);
          await flutterTts.stop();
          _konus("${bolunen.length} pafta oluşturuldu. 1 numaralı paftaya rota çiziliyor");
        } else {
          await flutterTts.stop();
          _konus("Pafta bölme işlemi tamamlanamadı");
        }
      } else if (hedefKonum != null) {
        await fetchRouteToZone(currentCenter, hedefKonum);
        await flutterTts.stop();
        _konus("${komut.mahalle ?? 'Hedef'} için rota çiziliyor");
      }
      return;
    }

    if (hedefKonum != null) {
      await fetchRouteToZone(currentCenter, hedefKonum);
      await flutterTts.stop();
      _konus("${komut.mahalle ?? 'Hedef'} için rota çiziliyor");
    }
  }
  Future<void> _adresAraDialog() async {
    final controller = TextEditingController();
    final speech = stt.SpeechToText();
    bool dinliyor = false;

    final sorgu = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text("Adres Ara ve Rota Çiz"),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: dinliyor ? "Dinleniyor, konuşun..." : "Mahalle, cadde veya sokak...",
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: "Sesli Komut",
                icon: Icon(
                  dinliyor ? Icons.mic : Icons.mic_none,
                  color: dinliyor ? Colors.redAccent : Colors.blueGrey,
                ),
                onPressed: () async {
                  if (!dinliyor) {
                    final hazir = await speech.initialize();
                    if (hazir) {
                      setDialogState(() => dinliyor = true);
                      speech.listen(
                        localeId: 'tr_TR',
                        onResult: (val) {
                          setDialogState(() {
                            controller.text = val.recognizedWords;
                            controller.selection = TextSelection.fromPosition(
                              TextPosition(offset: controller.text.length),
                            );
                          });
                        },
                      );
                    }
                  } else {
                    await speech.stop();
                    setDialogState(() => dinliyor = false);
                  }
                },
              ),
            ),
            onSubmitted: (v) {
              speech.stop();
              Navigator.pop(ctx, v.trim());
            },
          ),
          actions: [
            TextButton(
              onPressed: () {
                speech.stop();
                Navigator.pop(ctx);
              },
              child: const Text("İptal"),
            ),
            ElevatedButton(
              onPressed: () {
                speech.stop();
                Navigator.pop(ctx, controller.text.trim());
              },
              child: const Text("Rota Çiz"),
            ),
          ],
        ),
      ),
    );
    await speech.stop();
    if (sorgu == null || sorgu.isEmpty) return;

    try {
      final res = await Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'User-Agent': 'ilaclama_takip_app/1.0'},
      )).get(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: {
          'q': '$sorgu, Kahramanmaraş, Türkiye',
          'format': 'json',
          'limit': 1,
        },
      );
      final liste = res.data as List? ?? [];
      if (liste.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("'$sorgu' bulunamadı.")),
        );
        return;
      }
      final lat = double.parse(liste.first['lat'].toString());
      final lon = double.parse(liste.first['lon'].toString());
      final hedef = LatLng(lat, lon);
      mapController.move(hedef, 17.5);
      fetchRouteToZone(currentCenter, hedef);
      _konus("$sorgu için rota çiziliyor");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Hedef: $sorgu — rota çiziliyor.")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Adres aranırken bağlantı hatası oluştu.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    final ColorFilter mapDarkFilter = const ColorFilter.matrix([
      -1, 0, 0, 0, 255,
      0, -1, 0, 0, 255,
      0, 0, -1, 0, 255,
      0, 0, 0, 1, 0,
    ]);
    return Scaffold(
      appBar: AppBar(
        title: const Text("Görev Takibi"),
        actions: [
          IconButton(
            iconSize: 28,
            tooltip: "AI Asistan",
            icon: const Icon(Icons.auto_awesome, color: Colors.amberAccent),
            onPressed: _aiAsistanDialog,
          ),
          IconButton(iconSize: 28, 
            tooltip: "Adres Ara",
            icon: const Icon(Icons.search),
            onPressed: _adresAraDialog,
          ),
          IconButton(iconSize: 28, 
            tooltip: "Paftaya Böl",
            icon: paftaBolunuyor ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.grid_view),
            onPressed: paftaBolunuyor ? null : _paftayaBolDialog,
          ),
          IconButton(iconSize: 28, 
            tooltip: "Kendim Çiz",
            icon: Icon(cizimModu ? Icons.check_circle : Icons.edit_location_alt, color: cizimModu ? Colors.amberAccent : Colors.white),
            onPressed: _kendimCizToggle,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ElevatedButton.icon(
              icon: const Icon(Icons.stop_circle, color: Colors.white),
              label: const Text("Bitir"),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, elevation: 0),
              onPressed: endTask,
            ),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.15),
        child: FloatingActionButton(
          heroTag: "track",
          backgroundColor: isTracking ? Colors.green : Colors.grey,
          child: const Icon(Icons.my_location),
          onPressed: () {
            setState(() {
              isTracking = !isTracking;
            });
            if (isTracking) {
              mapController.move(currentCenter, 18.0);
            }
          },
        ),
      ),
      body: Stack(
        children: [
          ColorFiltered(
            colorFilter: isDark ? mapDarkFilter : const ColorFilter.mode(Colors.transparent, BlendMode.multiply),
            child: FlutterMap(
              mapController: mapController,
              options: MapOptions(
                initialCenter: currentCenter,
                initialZoom: 18.0,
                onTap: (tapPos, point) {
                  if (cizimModu && !gezinmeModu) {
                    setState(() => cizilenNoktalar.add(point));
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: mapLayerType == 'street'
                      ? 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}'
                      : 'https://mt1.google.com/vt/lyrs=y&x={x}&y={y}&z={z}',
                  userAgentPackageName: 'com.example.mobile_app',
                ),
                if (false)
                  TileLayer(
                    urlTemplate: 'https://tile.openweathermap.org/map/precipitation_new/{z}/{x}/{y}.png?appid=YOUR_FAKE_KEY',
                  ),
                if (cizimModu && cizilenNoktalar.isNotEmpty)
                  PolygonLayer(
                    polygons: [
                      Polygon(
                        points: cizilenNoktalar,
                        color: Colors.amber.withOpacity(0.25),
                        borderColor: Colors.amberAccent,
                        borderStrokeWidth: 3,
                      ),
                    ],
                  ),
                if (cizimModu && cizilenNoktalar.isNotEmpty)
                  MarkerLayer(
                    markers: cizilenNoktalar.map((p) => Marker(
                      point: p,
                      width: 14,
                      height: 14,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.amberAccent,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black, width: 2),
                        ),
                      ),
                    )).toList(),
                  ),
                if (subPaftalar.isNotEmpty)
                  PolygonLayer(
                    polygons: subPaftalar.asMap().entries.map((e) {
                      final colors = [Colors.blue, Colors.orange, Colors.purple, Colors.teal];
                      final c = colors[e.key % colors.length];
                      return Polygon(points: e.value, color: c.withOpacity(0.20), borderColor: c, borderStrokeWidth: 3);
                    }).toList(),
                  ),
                if (subPaftalar.isNotEmpty)
                  MarkerLayer(
                    markers: subPaftalar.asMap().entries.map((e) {
                      final colors = [Colors.blue, Colors.orange, Colors.purple, Colors.teal];
                      final c = colors[e.key % colors.length];
                      final pafta = e.value;
                      final lat = pafta.map((p) => p.latitude).reduce((a, b) => a + b) / pafta.length;
                      final lng = pafta.map((p) => p.longitude).reduce((a, b) => a + b) / pafta.length;
                      final no = e.key + 1;
                      return Marker(
                        point: LatLng(lat, lng),
                        width: 44,
                        height: 44,
                        child: GestureDetector(
                          onTap: () {
                            final baslangic = PaftaBolucu.enUygunBaslangic(pafta, currentCenter);
                            fetchRouteToZone(currentCenter, baslangic);
                            mapController.move(baslangic, 17.5);
                            _konus("$no numaralı pafta başlangıç noktasına rota çiziliyor");
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text("$no. pafta: En uygun başlangıç noktasına yönlendiriliyor.")),
                            );
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              "$no",
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                if (zonePolygons.isNotEmpty)
                  PolygonLayer(
                    polygons: zonePolygons
                        .map((poly) => Polygon(
                              points: poly,
                              color: Colors.redAccent.withOpacity(0.22),
                              borderColor: Colors.redAccent,
                              borderStrokeWidth: 5,
                            ))
                        .toList(),
                  ),
                if (zoneCenter != null && zonePolygons.isEmpty)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: zoneCenter!,
                        color: Colors.blue.withOpacity(0.15),
                        borderStrokeWidth: 2,
                        borderColor: Colors.blueAccent,
                        useRadiusInMeter: true,
                        radius: zoneRadiusKm * 1000,
                      ),
                    ],
                  ),
                if (routeToDestination.isNotEmpty)
                  PolylineLayer(
                    polylines: [Polyline(points: routeToDestination, color: Colors.blueAccent.withOpacity(0.5), strokeWidth: 8.0)],
                  ),
                PolylineLayer(
                  polylines: polylineHistory.length < 2
                      ? <Polyline>[]
                      : List.generate(polylineHistory.length - 1, (i) {
                          return Polyline(
                            points: [
                              LatLng(polylineHistory[i]['lat'] as double, polylineHistory[i]['lng'] as double),
                              LatLng(polylineHistory[i + 1]['lat'] as double, polylineHistory[i + 1]['lng'] as double),
                            ],
                            color: polylineHistory[i]['is_inside'] == true ? Colors.green : Colors.grey.withOpacity(0.5),
                            strokeWidth: polylineHistory[i]['is_inside'] == true ? 6.0 : 4.0,
                          );
                        }).toList(),
                ),
                MarkerLayer(
                  markers: [
                  Marker(
                    point: currentCenter,
                    width: 56,
                    height: 56,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withOpacity(0.18),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 2))],
                          ),
                          child: const Icon(Icons.navigation, color: Colors.white, size: 16),
                        ),
                      ],
                    ),
                  ),
                    ...dynamicStreets.where((s) => s['lat'] != null && s['lng'] != null).map(
                          (s) => Marker(
                            point: LatLng(double.parse(s['lat'].toString()), double.parse(s['lng'].toString())),
                            width: 30,
                            height: 30,
                            child: Icon(Icons.flag, color: completedStreets.contains(s['id']) ? Colors.green : Colors.orange, size: 30),
                          ),
                        ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark ? const Color(0xFF1E1E1E).withOpacity(0.9) : Colors.white.withOpacity(0.9),
                border: Border.all(color: currentSpeed > 35.0 ? Colors.red : (currentSpeed > 5.0 ? Colors.green : Colors.blue), width: 3),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    currentSpeed.toStringAsFixed(0),
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: currentSpeed > 35.0 ? Colors.red : (isDark ? Colors.white : Colors.black87)),
                  ),
                  const Text("km/h", style: TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
          ),
          if (dynamicStreets.isNotEmpty)
            if (!cizimModu) DraggableScrollableSheet(
              initialChildSize: 0.12,
              minChildSize: 0.10,
              maxChildSize: 0.50,
              builder: (BuildContext context, ScrollController scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
                    boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 15, offset: Offset(0, -5))],
                  ),
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 12),
                        width: 50,
                        height: 5,
                        decoration: BoxDecoration(color: Colors.grey[400], borderRadius: BorderRadius.circular(5)),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 4.0),
                        child: Text("Sokak Listesi (Yukarı Kaydır)", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kPrimaryColor)),
                      ),
                      Expanded(
                        child: ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                          itemCount: dynamicStreets.length,
                          separatorBuilder: (c, i) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            var street = dynamicStreets[index];
                            bool isCompleted = completedStreets.contains(street['id']);
                            return ListTile(
                              dense: true,
                              leading: Icon(isCompleted ? Icons.check_circle : Icons.radio_button_unchecked, color: isCompleted ? Colors.green : Colors.grey),
                              title: Text(
                                street['street_name'] ?? 'İsimsiz Sokak',
                                style: TextStyle(
                                  fontSize: 17,
                                  decoration: isCompleted ? TextDecoration.lineThrough : null,
                                  fontWeight: isCompleted ? FontWeight.normal : FontWeight.w600,
                                ),
                              ),
                              onTap: () {
                                if (!isCompleted && street['id'] != null) {
                                  setState(() => completedStreets.add(street['id']));
                                  _sokakTamamlaGonder(street['id']);
                                  _konus("${street['street_name'] ?? 'Sokak'} tamamlandı");
                                }
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          if (cizimModu)
            Positioned(
              left: 12,
              right: 12,
              bottom: 24,
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(16),
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: gezinmeModu ? Colors.blueGrey : Colors.amber.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: Icon(gezinmeModu ? Icons.pan_tool_alt : Icons.add_location_alt, size: 18),
                          label: Text(gezinmeModu ? "Gezin" : "Nokta Ekle", style: const TextStyle(fontSize: 15)),
                          onPressed: () => setState(() => gezinmeModu = !gezinmeModu),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: "Geri Al",
                        icon: const Icon(Icons.undo),
                        onPressed: cizilenNoktalar.isEmpty
                            ? null
                            : () => setState(() => cizilenNoktalar.removeLast()),
                      ),
                      IconButton(
                        tooltip: "Temizle",
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        onPressed: cizilenNoktalar.isEmpty
                            ? null
                            : () => setState(() => cizilenNoktalar.clear()),
                      ),
                      const SizedBox(width: 4),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green.shade600,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        icon: const Icon(Icons.check, size: 18),
                        label: Text("Kaydet (${cizilenNoktalar.length})", style: const TextStyle(fontSize: 15)),
                        onPressed: cizilenNoktalar.length < 3 ? null : _cizimiKaydet,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ==========================================
// 6. GÖREV ÖZETİ (STATS) EKRANI
// ==========================================

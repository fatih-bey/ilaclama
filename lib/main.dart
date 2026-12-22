import 'pafta_bolucu.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_app/screens/webview_screen.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:dio/dio.dart';
import 'package:mobile_app/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'db_helper.dart';
import 'screens/history_screen.dart';
import 'screens/messages_screen.dart';
import 'screens/operation_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/operations_screen.dart';

const String API_URL = "https://test.gevezeler.com.tr/api";
const Color kPrimaryColor = Color(0xFF00B4D8);
const Color kAccentColor = Color(0xFFF59E0B);
const Color kBgColor = Color(0xFFF5F7FA);

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const AndroidInitializationSettings initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initializationSettings = InitializationSettings(android: initializationSettingsAndroid);
  await flutterLocalNotificationsPlugin.initialize(initializationSettings);

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'İlaçlama Operasyon',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        brightness: Brightness.light,
        primarySwatch: Colors.blue,
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: Colors.white,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.blue,
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: const Color(0xFF121212),
        cardColor: const Color(0xFF1E1E1E),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: Color(0xFF1E1E1E),
          selectedItemColor: Colors.blueAccent,
          unselectedItemColor: Colors.grey,
        ),
      ),
      home: const AuthScreen(),
    );
  }
}

class DonutChartPainter extends CustomPainter {
  final double progress;
  final bool isDark;
  DonutChartPainter({required this.progress, this.isDark = false});

  @override
  void paint(Canvas canvas, Size size) {
    double strokeWidth = 20.0;
    Offset center = Offset(size.width / 2, size.height / 2);
    double radius = (size.width - strokeWidth) / 2;

    Paint bgPaint = Paint()
      ..color = const Color(0xFFF87171)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    Paint progressPaint = Paint()
      ..color = const Color(0xFF4ADE80)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);

    double sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2, sweepAngle, false, progressPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class TaskSelectionScreen extends StatefulWidget {
  final bool showAppBar;
  const TaskSelectionScreen({Key? key, this.showAppBar = false}) : super(key: key);
  @override
  _TaskSelectionScreenState createState() => _TaskSelectionScreenState();
}

class _TaskSelectionScreenState extends State<TaskSelectionScreen> {
  final Dio dio = getApiDio();

  List allDistricts = [];
  List allNeighborhoods = [];
  List allZones = [];
  List allZoneStreets = [];

  int? selectedDistrictId;
  int? selectedNeighborhoodId;
  int? selectedZoneId;
  String? selectedType;

  Map<String, dynamic>? assignedTask;
  bool isLoading = true;
  int predefinedTaskId = 0;
  List streets = [];
  Timer? _notificationTimer;
  int lastNotifiedTaskId = 0;
  int lastNotifiedMessageId = 0;

  @override
  void initState() {
    super.initState();
    flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    checkAssignedTask();
    startNotificationChecker();
  }

  @override
  void dispose() {
    _notificationTimer?.cancel();
    super.dispose();
  }

  Future<void> showNotification(String title, String body) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'ilaclama_channel',
      'İlaçlama Bildirimleri',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: false,
    );
    const NotificationDetails platformChannelSpecifics = NotificationDetails(android: androidPlatformChannelSpecifics);
    await flutterLocalNotificationsPlugin.show(0, title, body, platformChannelSpecifics);
  }

  void startNotificationChecker() {
    _notificationTimer = Timer.periodic(const Duration(seconds: 15), (timer) async {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      int userId = prefs.getInt('user_id') ?? 0;
      if (userId == 0) return;

      try {
        var taskRes = await dio.get("$API_URL/get_my_task.php?user_id=$userId");
        if (taskRes.data['status'] == 'success') {
          int taskId = int.parse(taskRes.data['data']['id'].toString());
          if (taskId != lastNotifiedTaskId && predefinedTaskId != taskId) {
            lastNotifiedTaskId = taskId;
            showNotification("Yeni Görev Atandı!", "Bölge: ${taskRes.data['data']['zone_name']}");
            checkAssignedTask();
          }
        }
      } catch (e) {}
    });
  }

  void checkAssignedTask() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    int userId = prefs.getInt('user_id') ?? 0;

    try {
      var response = await dio.get("$API_URL/get_my_task.php?user_id=$userId");
      if (response.data['status'] == 'success') {
        var data = response.data['data'];
        setState(() {
          assignedTask = data;
          predefinedTaskId = int.parse(data['id'].toString());
          streets = data['streets'] ?? [];
          isLoading = false;
        });
      } else {
        fetchLocations();
      }
    } catch (e) {
      fetchLocations();
    }
  }

  void fetchLocations() async {
    try {
      var response = await dio.get("$API_URL/get_locations.php");
      if (response.data['status'] == 'success') {
        setState(() {
          allDistricts = response.data['data']['districts'];
          allNeighborhoods = response.data['data']['neighborhoods'];
          allZones = response.data['data']['zones'];
          allZoneStreets = response.data['data']['zone_streets'] ?? [];
          isLoading = false;
        });
      }
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  void startTask(int? zoneId) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    int userId = prefs.getInt('user_id') ?? 0;

    if (predefinedTaskId != 0) {
      Navigator.push(context, MaterialPageRoute(builder: (context) => MapScreen(taskId: predefinedTaskId, streets: streets)));
      return;
    }

    if (zoneId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bölge seçmediniz!")));
      return;
    }
    try {
      var response = await dio.post("$API_URL/start_task.php", data: {
        "user_id": userId,
        "zone_id": zoneId,
      });
      if (response.data['status'] == 'success') {
        int taskId = int.parse(response.data['task_id'].toString());
        var locRes = await dio.get("$API_URL/get_locations.php");
        List str = [];
        if (locRes.data['status'] == 'success') {
          List allSt = locRes.data['data']['zone_streets'] ?? [];
          str = allSt.where((s) => s['zone_id'] == zoneId).toList();
        }
        if (mounted) Navigator.push(context, MaterialPageRoute(builder: (context) => MapScreen(taskId: taskId, streets: str)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Hata 1: ${response.data['message']}")));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Hata 2: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    Widget content;
    if (assignedTask != null) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 5,
            child: Padding(
              padding: const EdgeInsets.all(30.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: Colors.blue.withOpacity(0.1), shape: BoxShape.circle),
                    child: const Icon(Icons.map, size: 60, color: Colors.blue),
                  ),
                  const SizedBox(height: 20),
                  const Text("Yeni Göreviniz Hazır", style: TextStyle(fontSize: 16, color: Colors.grey)),
                  const SizedBox(height: 10),
                  Text("${assignedTask!['zone_name']}", style: const TextStyle(fontSize: 28, color: kPrimaryColor, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  Text("${streets.length} Sokak İlaçlanacak", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: const Text("GÖREVE BAŞLA", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      onPressed: () => startTask(null),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      List filteredNeighborhoods = allNeighborhoods.where((n) => n['district_id'] == selectedDistrictId).toList();
      List filteredZones = allZones.where((z) => z['neighborhood_id'] == selectedNeighborhoodId).toList();
      List filteredStreets = allZoneStreets.where((s) => s['zone_id'] == selectedZoneId).toList();

      content = Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: "1. İlçe Seçin"),
              value: selectedDistrictId,
              items: allDistricts.map((d) => DropdownMenuItem<int>(value: int.parse(d['id'].toString()), child: Text(d['name']))).toList(),
              onChanged: (val) => setState(() {
                selectedDistrictId = val;
                selectedNeighborhoodId = null;
                selectedZoneId = null;
              }),
            ),
            const SizedBox(height: 15),
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: "2. Mahalle Seçin"),
              value: selectedNeighborhoodId,
              items: filteredNeighborhoods.map((n) => DropdownMenuItem<int>(value: int.parse(n['id'].toString()), child: Text(n['name']))).toList(),
              onChanged: selectedDistrictId == null
                  ? null
                  : (val) => setState(() {
                        selectedNeighborhoodId = val;
                        selectedZoneId = null;
                      }),
            ),
            const SizedBox(height: 15),
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: "3. Bölge Seçin"),
              value: selectedZoneId,
              items: filteredZones.map((z) => DropdownMenuItem<int>(value: int.parse(z['id'].toString()), child: Text(z['name']))).toList(),
              onChanged: selectedNeighborhoodId == null ? null : (val) => setState(() => selectedZoneId = val),
            ),
            const SizedBox(height: 20),
            if (filteredStreets.isNotEmpty) ...[
              const Text("Gidilecek Sokaklar:", style: TextStyle(fontWeight: FontWeight.bold, color: kPrimaryColor)),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  itemCount: filteredStreets.length,
                  itemBuilder: (context, i) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.streetview, color: kPrimaryColor),
                      title: Text(filteredStreets[i]['street_name']),
                    ),
                  ),
                ),
              ),
            ] else
              const Spacer(),
            SizedBox(
              height: 55,
              child: ElevatedButton(
                onPressed: selectedZoneId == null ? null : () => startTask(selectedZoneId),
                child: const Text("TURA BAŞLA", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      );
    }

    if (widget.showAppBar) {
      return Scaffold(
        backgroundColor: Colors.grey[100],
        appBar: AppBar(title: const Text("Görev Seçimi")),
        body: content,
      );
    } else {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(child: content),
      );
    }
  }
}

// ==========================================
// 5. HARİTA (GÖREV) EKRANI
// ==========================================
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
                  flutterTts.speak(isOn ? "İlaç pompası açıldı." : "İlaç pompası kapatıldı.");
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

  void initTts() async {
    await flutterTts.setLanguage("tr-TR");
    await flutterTts.setPitch(1.0);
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
      var res = await dio.get("http://router.project-osrm.org/route/v1/driving/${current.longitude},${current.latitude};${dest.longitude},${dest.latitude}?overview=full&geometries=geojson");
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
              dio.post("$API_URL/complete_street.php", data: {"task_id": widget.taskId, "street_id": street['id']});
              flutterTts.speak("${street['street_name']} tamamlandı");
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
        flutterTts.speak("Acil durum sinyali merkeze iletildi.");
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
        final hedef = zoneCenter ?? currentCenter;
        mapController.move(hedef, 18.5);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Çizim modu açık: Haritaya dokunarak pafta köşelerini seçin.")),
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
            tooltip: "Paftaya Böl",
            icon: paftaBolunuyor ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.grid_view),
            onPressed: paftaBolunuyor ? null : _paftayaBolDialog,
          ),
          IconButton(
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
                  if (cizimModu) {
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
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: currentSpeed > 35.0 ? Colors.red : (isDark ? Colors.white : Colors.black87)),
                  ),
                  const Text("km/h", style: TextStyle(fontSize: 10, color: Colors.grey)),
                ],
              ),
            ),
          ),
          if (dynamicStreets.isNotEmpty)
            DraggableScrollableSheet(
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
                        child: Text("Sokak Listesi (Yukarı Kaydır)", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kPrimaryColor)),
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
                                  fontSize: 15,
                                  decoration: isCompleted ? TextDecoration.lineThrough : null,
                                  fontWeight: isCompleted ? FontWeight.normal : FontWeight.w600,
                                ),
                              ),
                              onTap: () {
                                if (!isCompleted && street['id'] != null) {
                                  setState(() => completedStreets.add(street['id']));
                                  dio.post("$API_URL/complete_street.php", data: {"task_id": widget.taskId, "street_id": street['id']});
                                  flutterTts.speak("${street['street_name'] ?? 'Sokak'} tamamlandı");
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
        ],
      ),
    );
  }
}

// ==========================================
// 6. GÖREV ÖZETİ (STATS) EKRANI
// ==========================================
class TaskSummaryScreen extends StatefulWidget {
  final int taskId;
  const TaskSummaryScreen({Key? key, required this.taskId}) : super(key: key);
  @override
  _TaskSummaryScreenState createState() => _TaskSummaryScreenState();
}

class _TaskSummaryScreenState extends State<TaskSummaryScreen> {
  final Dio dio = getApiDio();
  Map<String, dynamic>? stats;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchStats();
  }

  void fetchStats() async {
    try {
      var res = await dio.get("$API_URL/get_stats.php?task_id=${widget.taskId}");
      if (res.data['status'] == 'success') {
        setState(() {
          stats = res.data['data'];
          isLoading = false;
        });
      }
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text("Görev Özeti")),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.verified_rounded, size: 100, color: Colors.green),
              const SizedBox(height: 20),
              const Text("Görev Tamamlandı!", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.green)),
              const SizedBox(height: 10),
              const Text("İşte bugünkü performansınız:", style: TextStyle(fontSize: 16, color: Colors.grey)),
              const SizedBox(height: 40),
              if (stats != null) ...[
                Row(
                  children: [
                    _buildStatCard(Icons.directions_run, "Mesafe", "${stats!['distance_km']} km", Colors.blue),
                    const SizedBox(width: 15),
                    _buildStatCard(Icons.timer, "Süre", "${stats!['duration']}", Colors.orange),
                  ],
                ),
                const SizedBox(height: 15),
                Row(
                  children: [
                    _buildStatCard(Icons.speed, "Maks Hız", "${stats!['max_speed']} km/s", Colors.red),
                    const SizedBox(width: 15),
                    _buildStatCard(Icons.water_drop, "Harcanan İlaç", "${stats!['pesticide_used']} Lt", Colors.teal),
                  ],
                ),
              ],
              const SizedBox(height: 50),
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.home),
                  label: const Text("ANA EKRANA DÖN", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  onPressed: () => Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => const MainNavScreen()), (Route<dynamic> route) => false),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(IconData icon, String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 10),
            Text(title, style: TextStyle(fontSize: 14, color: Colors.grey[700])),
            const SizedBox(height: 5),
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }
}

class DashboardTab extends StatefulWidget {
  const DashboardTab({Key? key}) : super(key: key);
  @override
  _DashboardTabState createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  final Dio dio = getApiDio();
  Map<String, dynamic>? dashboardData;
  LatLng? currentCenter;
  StreamSubscription<Position>? positionStream;
  bool isOnline = true;
  StreamSubscription<List<ConnectivityResult>>? connectivityStream;

  @override
  void initState() {
    super.initState();
    fetchDashboard();
    _initLocation();

    Connectivity().checkConnectivity().then((result) {
      if (mounted) setState(() => isOnline = !result.contains(ConnectivityResult.none));
    });
    connectivityStream = Connectivity().onConnectivityChanged.listen((result) {
      if (mounted) setState(() => isOnline = !result.contains(ConnectivityResult.none));
    });
  }

  @override
  void dispose() {
    positionStream?.cancel();
    connectivityStream?.cancel();
    super.dispose();
  }

  void _initLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    Position pos = await Geolocator.getCurrentPosition();
    if (mounted) setState(() => currentCenter = LatLng(pos.latitude, pos.longitude));

    positionStream = Geolocator.getPositionStream().listen((Position position) {
      if (mounted) setState(() => currentCenter = LatLng(position.latitude, position.longitude));
    });
  }

  void fetchDashboard() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    int userId = prefs.getInt('user_id') ?? 0;
    try {
      var res = await dio.get("$API_URL/get_driver_dashboard.php?user_id=$userId");
      if (res.data['status'] == 'success') {
        if (mounted) setState(() => dashboardData = res.data['data']);
      }
    } catch (e) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    int activeTasks = int.tryParse(dashboardData?['active_tasks']?.toString() ?? '0') ?? 0;
    double progress = activeTasks > 0 ? 0.3 : 1.0;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      body: Stack(
        children: [
          if (currentCenter != null)
            FlutterMap(
              options: MapOptions(
                initialCenter: currentCenter!,
                initialZoom: 16.0,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.gevezeler.ilaclama',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: currentCenter!,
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
                  ],
                ),
              ],
            )
          else
            Container(
              color: Colors.grey.shade200,
              child: const Center(child: CircularProgressIndicator()),
            ),
          Positioned(
            top: 50,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E).withOpacity(0.9) : Colors.white.withOpacity(0.9),
                borderRadius: BorderRadius.circular(30),
                boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, 10))],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("${dashboardData?['greeting'] ?? 'Merhaba'},", style: TextStyle(fontSize: 14, color: isDark ? Colors.grey.shade400 : Colors.black54)),
                      Text("${dashboardData?['name'] ?? 'Yükleniyor...'}", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isOnline ? (isDark ? Colors.green.withOpacity(0.2) : Colors.green.shade50) : (isDark ? Colors.red.withOpacity(0.2) : Colors.red.shade50),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: isOnline ? Colors.green : Colors.red, shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Text(isOnline ? "Çevrimiçi" : "Çevrimdışı", style: TextStyle(color: isOnline ? Colors.green : Colors.red, fontWeight: FontWeight.bold, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (dashboardData != null && dashboardData!['team_info'] != null)
            Positioned(
              top: 130,
              left: 20,
              right: 20,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.blueAccent.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.people_alt, color: isDark ? const Color(0xFF1E1E1E) : Colors.white, size: 16),
                      const SizedBox(width: 8),
                      Text("${dashboardData!['team_info']}", style: TextStyle(color: isDark ? const Color(0xFF1E1E1E) : Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ),
          DraggableScrollableSheet(
            initialChildSize: 0.38,
            minChildSize: 0.10,
            maxChildSize: 0.45,
            builder: (context, scrollController) => SingleChildScrollView(
              controller: scrollController,
              child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(25),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(35)),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, -5))],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 50, height: 5, decoration: BoxDecoration(color: isDark ? Colors.grey.shade700 : Colors.grey.shade300, borderRadius: BorderRadius.circular(10))),
                  const SizedBox(height: 25),
                  SizedBox(
                    width: double.infinity,
                    height: 60,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const Scaffold(appBar: null, body: TaskSelectionScreen(showAppBar: true))));
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        elevation: 5,
                        shadowColor: Colors.blue.withOpacity(0.5),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.play_arrow_rounded, size: 28, color: Colors.white),
                          SizedBox(width: 10),
                          Text("YENİ GÖREVE BAŞLA", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 1.2)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      onPressed: () async {
                        try {
                          final prefs = await SharedPreferences.getInstance();
                          final userId = prefs.getInt('user_id') ?? 2;
                          final url = 'https://test.gevezeler.com.tr/pafta_bol.php?driver_id=$userId';
                          Navigator.push(context, MaterialPageRoute(builder: (context) => WebViewScreen(url: url)));
                        } catch (e) {
                          debugPrint(e.toString());
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple.shade600,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        elevation: 4,
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.grid_on, size: 24, color: Colors.white),
                          SizedBox(width: 10),
                          Text("Saha Şefi: Pafta Böl", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 25),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 30,
                            height: 30,
                            child: CustomPaint(
                              painter: DonutChartPainter(progress: progress, isDark: isDark),
                              child: Center(child: Text("$activeTasks", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                            ),
                          ),
                          const SizedBox(width: 15),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text("Günlük İlerleme", style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                              Text(activeTasks > 0 ? "Göreviniz devam ediyor" : "Bekleyen görev yok", style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.black54)),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          _buildMiniActionButton(Icons.history, Colors.purple, () => Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen()))),
                          const SizedBox(width: 10),
                          _buildMiniActionButton(
                            Icons.chat_bubble,
                            Colors.orange,
                            () => Navigator.push(context, MaterialPageRoute(builder: (context) => const MessagesScreen())).then((_) => fetchDashboard()),
                            badge: dashboardData?['unread_messages']?.toString(),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniActionButton(IconData icon, Color color, VoidCallback onTap, {String? badge}) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 22),
          ),
          if (badge != null && badge != "0")
            Positioned(
              right: -5,
              top: -5,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                child: Text(badge, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ),
        ],
      ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({Key? key}) : super(key: key);
  @override
  _AuthScreenState createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  @override
  void initState() {
    super.initState();
    _checkLogin();
  }

  _checkLogin() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    int userId = prefs.getInt('user_id') ?? 0;
    if (userId != 0) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const MainNavScreen()));
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const LoginScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);
  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;

  void _login() async {
    setState(() => _isLoading = true);
    try {
      final dio = getApiDio();
      final response = await dio.post('$API_URL/login.php', data: {
        'phone': _phoneController.text.trim(),
        'password': _passwordController.text.trim(),
      });
      if (response.data['status'] == 'success') {
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setInt('user_id', int.parse(response.data['data']['id'].toString()));
        if (response.data['data']['company_id'] != null) {
          await prefs.setInt('company_id', int.parse(response.data['data']['company_id'].toString()));
        }
        await prefs.setString('role', response.data['data']['role'].toString());
        await prefs.setString('name', response.data['data']['name'].toString());
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const MainNavScreen()));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(response.data['message'] ?? 'Hata')));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Bağlantı hatası: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.security, size: 80, color: Colors.blue),
              const SizedBox(height: 30),
              TextField(
                controller: _phoneController,
                decoration: const InputDecoration(labelText: 'Telefon Numarası', border: OutlineInputBorder()),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 15),
              TextField(
                controller: _passwordController,
                decoration: const InputDecoration(labelText: 'Şifre', border: OutlineInputBorder()),
                obscureText: true,
              ),
              const SizedBox(height: 30),
              _isLoading
                  ? const CircularProgressIndicator()
                  : ElevatedButton(
                      onPressed: _login,
                      style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
                      child: const Text('Giriş Yap', style: TextStyle(fontSize: 18)),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class MainNavScreen extends StatefulWidget {
  const MainNavScreen({Key? key}) : super(key: key);
  @override
  _MainNavScreenState createState() => _MainNavScreenState();
}

class _MainNavScreenState extends State<MainNavScreen> {
  int _currentIndex = 0;
  final List<Widget> _screens = [
    const DashboardTab(),
    const TaskSelectionScreen(showAppBar: true),
    const OperationScreen(),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        type: BottomNavigationBarType.fixed,
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        selectedItemColor: Colors.blueAccent,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Ana Ekran'),
          BottomNavigationBarItem(icon: Icon(Icons.list_alt), label: 'İşlemler'),
          BottomNavigationBarItem(icon: Icon(Icons.directions_car), label: 'Araç'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
    );
  }
}

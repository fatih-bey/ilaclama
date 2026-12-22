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

  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initializationSettings =
      InitializationSettings(android: initializationSettingsAndroid);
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
    flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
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
    const NotificationDetails platformChannelSpecifics =
        NotificationDetails(android: androidPlatformChannelSpecifics);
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
            showNotification("Yeni Görev Atandı!", "Bölge: \${taskRes.data['data']['zone_name']}");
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
        if (mounted) {
          setState(() {
            assignedTask = data;
            predefinedTaskId = int.parse(data['id'].toString());
            streets = data['streets'] ?? [];
            isLoading = false;
          });
        }
      } else {
        fetchLocations();
      }
    } catch (e) {
      fetchLocations();
    }
  }

  void fetchLocations() async {
    try {
      var response = await dio.get("\$API_URL/get_locations.php");
      if (response.data['status'] == 'success' && mounted) {
        setState(() {
          allDistricts = response.data['data']['districts'];
          allNeighborhoods = response.data['data']['neighborhoods'];
          allZones = response.data['data']['zones'];
          allZoneStreets = response.data['data']['zone_streets'] ?? [];
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void startTask(int? zoneId) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    int userId = prefs.getInt('user_id') ?? 0;

    if (predefinedTaskId != 0) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => MapScreen(taskId: predefinedTaskId, streets: streets)),
      );
      return;
    }

    if (zoneId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bölge seçmediniz!")));
      return;
    }
    try {
      var response = await dio.post("\$API_URL/start_task.php", data: {
        "user_id": userId,
        "zone_id": zoneId,
      });
      if (response.data['status'] == 'success') {
        int taskId = int.parse(response.data['task_id'].toString());
        var locRes = await dio.get("\$API_URL/get_locations.php");
        List str = [];
        if (locRes.data['status'] == 'success') {
          List allSt = locRes.data['data']['zone_streets'] ?? [];
          str = allSt.where((s) => s['zone_id'] == zoneId).toList();
        }
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => MapScreen(taskId: taskId, streets: str)),
          );
        }
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Hata 1: \${response.data['message']}")));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Hata 2: \$e")));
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
                  Text(
                    "\${assignedTask!['zone_name']}",
                    style: const TextStyle(fontSize: 28, color: kPrimaryColor, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text("\${streets.length} Sokak İlaçlanacak",
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: const Text("GÖREVE BAŞLA",
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      onPressed: () => startTask(null),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green, foregroundColor: Colors.white),
                    ),
                  )
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      List filteredNeighborhoods =
          allNeighborhoods.where((n) => n['district_id'] == selectedDistrictId).toList();
      List filteredZones =
          allZones.where((z) => z['neighborhood_id'] == selectedNeighborhoodId).toList();
      List filteredStreets = allZoneStreets.where((s) => s['zone_id'] == selectedZoneId).toList();

      content = Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: "1. İlçe Seçin"),
              value: selectedDistrictId,
              items: allDistricts
                  .map((d) => DropdownMenuItem<int>(
                      value: int.parse(d['id'].toString()), child: Text(d['name'])))
                  .toList(),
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
              items: filteredNeighborhoods
                  .map((n) => DropdownMenuItem<int>(
                      value: int.parse(n['id'].toString()), child: Text(n['name'])))
                  .toList(),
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
              items: filteredZones
                  .map((z) => DropdownMenuItem<int>(
                      value: int.parse(z['id'].toString()), child: Text(z['name'])))
                  .toList(),
              onChanged: selectedNeighborhoodId == null
                  ? null
                  : (val) => setState(() => selectedZoneId = val),
            ),
            const SizedBox(height: 20),
            if (filteredStreets.isNotEmpty) ...[
              const Text("Gidilecek Sokaklar:",
                  style: TextStyle(fontWeight: FontWeight.bold, color: kPrimaryColor)),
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
                child: const Text("TURA BAŞLA",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
            )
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
  List> polylineHistory = [];
  List<LatLng> routeToDestination = [];
  List dynamicStreets = [];
  LatLng? zoneCenter;
  List<List<LatLng>> zonePolygons = [];
  double zoneRadiusKm = 1.5;
  final Dio dio = getApiDio();
  LatLng currentCenter = const LatLng(37.5753, 36.9228);
  List completedStreets = [];
  final FlutterTts flutterTts = FlutterTts();
  final ImagePicker _picker = ImagePicker();
  double currentSpeed = 0.0;
  bool isTracking = false;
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
    if (!mounted) return;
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
                        title: Text(res.device.platformName.isEmpty
                            ? "Bilinmeyen Cihaz"
                            : res.device.platformName),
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
            )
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("\${device.platformName} makinesine bağlanıldı!")));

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
              var geo = nomRes.data['

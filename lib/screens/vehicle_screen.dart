import 'package:flutter/material.dart';
import 'package:mobile_app/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class VehicleScreen extends StatefulWidget {
  const VehicleScreen({Key? key}) : super(key: key);
  @override
  _VehicleScreenState createState() => _VehicleScreenState();
}

class _VehicleScreenState extends State<VehicleScreen> {
  Map<String, dynamic>? vehicle;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchVehicle();
  }

  void fetchVehicle() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    int userId = prefs.getInt('user_id') ?? 0;
    try {
      var res = await getApiDio().get(
        "https://test.gevezeler.com.tr/api/get_vehicle.php?user_id=$userId",
      );
      if (mounted) {
        setState(() {
          if (res.data['status'] == 'success') {
            vehicle = res.data['data'];
          }
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Araç ve Depo Durumu")),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : vehicle == null
              ? const Center(child: Text("Araç bilgisi bulunamadı."))
              : Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      const Icon(Icons.local_shipping,
                          size: 80, color: Colors.orange),
                      const SizedBox(height: 20),
                      Text(
                        "Plaka: ${vehicle!['plate'] ?? '-'}",
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 40),
                      ListTile(
                        leading: const Icon(Icons.speed, color: Colors.blue),
                        title: const Text("Güncel Kilometre"),
                        trailing: Text(
                          "${vehicle!['current_km'] ?? '-'} KM",
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.build),
                        title: const Text("Bakım Hedefi"),
                        trailing: Text("${vehicle!['maintenance_km'] ?? '-'} KM"),
                      ),
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.shield, color: Colors.green),
                        title: const Text("Sigorta / Kasko"),
                        trailing: Text(
                          vehicle!['insurance_date']?.toString() ?? "Girilmedi",
                          style: const TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

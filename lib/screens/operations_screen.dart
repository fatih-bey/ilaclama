import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/screens/history_screen.dart';
import 'package:mobile_app/screens/vehicle_screen.dart';

class OperationsScreen extends StatelessWidget {
  const OperationsScreen({Key? key}) : super(key: key);

  static const platform = MethodChannel('com.ilaclama/browser');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(title: const Text("İşlemler Menüsü")),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _buildActionCard(
            context,
            "Yeni Saha Görevi Başlat",
            "Aktif bölgelere gidip ilaçlama yapın",
            Icons.map,
            Colors.green,
            () async {
              try {
                final prefs = await SharedPreferences.getInstance();
                final userId = prefs.getInt('user_id') ?? 2;
                final url =
                    'https://test.gevezeler.com.tr/driver_app.php?driver_id=\$userId';
                await platform.invokeMethod('openBrowser', {'url': url});
              } catch (e) {
                debugPrint(e.toString());
              }
            },
          ),
          _buildActionCard(
            context,
            "Saha Şefi: Pafta Böl",
            "Mahalleyi bölüp ekibe görev dağıtın (Yetki Gerekir)",
            Icons.grid_on,
            Colors.purple,
            () async {
              try {
                final prefs = await SharedPreferences.getInstance();
                final userId = prefs.getInt('user_id') ?? 2;
                final url =
                    'https://test.gevezeler.com.tr/pafta_bol.php?driver_id=\$userId';
                await platform.invokeMethod('openBrowser', {'url': url});
              } catch (e) {
                debugPrint(e.toString());
              }
            },
          ),
          _buildActionCard(
            context,
            "Geçmiş Görevlerim",
            "Daha önce tamamladığınız görevleri inceleyin",
            Icons.history,
            Colors.blue,
            () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HistoryScreen()),
              );
            },
          ),
          _buildActionCard(
            context,
            "Araç ve Depo Bilgisi",
            "İlaç seviyesini ve araç plakasını görüntüleyin",
            Icons.local_shipping,
            Colors.orange,
            () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const VehicleScreen()),
              );
            },
          ),
          _buildActionCard(
            context,
            "Sorun Bildir",
            "Sahada karşılaştığınız engelleri merkeze iletin",
            Icons.warning,
            Colors.red,
            () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Aktif bir görev başlatmalısınız."),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      margin: const EdgeInsets.only(bottom: 16),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.2),
          radius: 25,
          child: Icon(icon, color: color, size: 28),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: Text(
            subtitle,
            style: TextStyle(color: Colors.grey[600], fontSize: 13),
          ),
        ),
        trailing:
            const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }
}

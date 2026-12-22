import 'dart:io';
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:mobile_app/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../main.dart' show API_URL;

class OperationScreen extends StatefulWidget {
  const OperationScreen({super.key});

  @override
  State<OperationScreen> createState() => _OperationScreenState();
}

class _OperationScreenState extends State<OperationScreen> {
  bool isChecklistDone = false;
  bool isRecording = false;
  final Record _audioRecorder = Record();
  String? _recordPath;

  @override
  void dispose() {
    _audioRecorder.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    var status = await Permission.microphone.request();
    if (status != PermissionStatus.granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Mikrofon izni gerekli!")),
        );
      }
      return;
    }

    try {
      if (await _audioRecorder.hasPermission()) {
        Directory dir = await getApplicationDocumentsDirectory();
        _recordPath =
            '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

        await _audioRecorder.start(
          encoder: AudioEncoder.aacLc,
          path: _recordPath!,
        );
        if (mounted) setState(() => isRecording = true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Kayıt hatası: $e")),
        );
      }
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _audioRecorder.stop();
      if (mounted) setState(() => isRecording = false);

      if (path != null) {
        _uploadVoice(path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Durdurma hatası: $e")),
        );
      }
    }
  }

  Future<void> _uploadVoice(String filePath) async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      int userId = prefs.getInt('user_id') ?? 0;

      FormData formData = FormData.fromMap({
        "user_id": userId,
        "voice": await MultipartFile.fromFile(
          filePath,
          filename: filePath.split('/').last,
        )
      });

      var response =
          await getApiDio().post("$API_URL/upload_voice.php", data: formData);
      if (response.data['status'] == 'success') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Sesli not gönderildi!"),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        throw Exception(response.data['message']);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Yükleme hatası: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void submitChecklist() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      int userId = prefs.getInt('user_id') ?? 0;
      var response = await getApiDio().post(
        "$API_URL/submit_vehicle_check.php",
        data: {
          "user_id": userId,
          "tires": 1,
          "pump": 1,
          "fuel": 1,
        },
      );
      if (response.data['status'] == 'success' && mounted) {
        setState(() => isChecklistDone = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Günlük Araç Formu Admine İletildi!",
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {}
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Operasyon Merkezi",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15)),
              color: isChecklistDone
                  ? (isDark ? Colors.green[900] : Colors.green[100])
                  : (isDark ? const Color(0xFF1E1E1E) : Colors.white),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: CircleAvatar(
                  backgroundColor: isChecklistDone ? Colors.green : Colors.blue,
                  radius: 30,
                  child: Icon(
                    isChecklistDone ? Icons.check : Icons.car_repair,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
                title: const Text(
                  "Günlük Araç Kontrolü",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                subtitle: const Text(
                    "Lastik, fren, ilaç pompası ve yakıt durumunu onayla."),
                trailing: isChecklistDone
                    ? const Icon(Icons.done_all, color: Colors.green, size: 30)
                    : ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: submitChecklist,
                        child: const Text(
                          "Onayla",
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 30),
            Expanded(
              child: Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15)),
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.wifi_tethering,
                          size: 50, color: Colors.orange),
                      const SizedBox(height: 10),
                      const Text(
                        "Saha Telsiz (Bas-Konuş)",
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        "Admine acil sesli mesaj göndermek için butona basılı tutun.",
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 40),
                      GestureDetector(
                        onTapDown: (_) => _startRecording(),
                        onTapUp: (_) => _stopRecording(),
                        onTapCancel: () => _stopRecording(),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: isRecording ? 160 : 140,
                          height: isRecording ? 160 : 140,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isRecording ? Colors.red : Colors.orange,
                            boxShadow: [
                              BoxShadow(
                                color: (isRecording
                                        ? Colors.red
                                        : Colors.orange)
                                    .withOpacity(0.5),
                                blurRadius: isRecording ? 30 : 15,
                                spreadRadius: isRecording ? 10 : 2,
                              )
                            ],
                          ),
                          child: Icon(
                            Icons.mic,
                            size: isRecording ? 80 : 60,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        isRecording
                            ? "Kaydediliyor... (Bırakınca Gönderir)"
                            : "Konuşmak İçin Basılı Tut",
                        style: TextStyle(
                          color: isRecording
                              ? Colors.red
                              : (isDark ? Colors.white : Colors.black),
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    ],
                  ),
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}

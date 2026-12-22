import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:mobile_app/api_client.dart';
import 'package:mobile_app/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'chat_detail_screen.dart'; // We will create this next

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({Key? key}) : super(key: key);
  @override
  _MessagesScreenState createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  List chatUsers = [];
  bool isLoading = true;
  int currentUserId = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    fetchUsers();
    // Poll every 5 seconds to get new messages/badges
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) => fetchUsers(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void fetchUsers({bool silent = false}) async {
    if (!silent) setState(() => isLoading = true);
    SharedPreferences prefs = await SharedPreferences.getInstance();
    currentUserId = prefs.getInt('user_id') ?? 0;
    try {
      var res = await getApiDio().get("https://test.gevezeler.com.tr/api/chat_users.php?user_id=$currentUserId");
      if (res.data['status'] == 'success') {
        if (mounted) {
          setState(() {
            chatUsers = res.data['data'];
            isLoading = false;
          });
        }
      }
    } catch(e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Sohbetler"),
        backgroundColor: const Color(0xFF075E54), // WhatsApp green
      ),
      body: isLoading 
        ? const Center(child: CircularProgressIndicator())
        : ListView.separated(
            itemCount: chatUsers.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              var user = chatUsers[index];
              String photoUrl = user['photo'] != null && user['photo'] != "" 
                  ? "https://test.gevezeler.com.tr/uploads/${user['photo']}" 
                  : "";
              int unread = int.tryParse(user['unread'].toString()) ?? 0;

              return ListTile(
                leading: CircleAvatar(
                  radius: 25,
                  backgroundColor: Colors.grey[300],
                  backgroundImage: photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                  child: photoUrl.isEmpty ? const Icon(Icons.person, color: Colors.white, size: 30) : null,
                ),
                title: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(user['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    Text(user['last_time'], style: TextStyle(color: unread > 0 ? const Color(0xFF25D366) : Colors.grey, fontSize: 12)),
                  ],
                ),
                subtitle: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text(user['last_message'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.grey))),
                    if (unread > 0)
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(color: Color(0xFF25D366), shape: BoxShape.circle),
                        child: Text(unread.toString(), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                      )
                  ],
                ),
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (context) => ChatDetailScreen(
                      currentUserId: currentUserId,
                      otherUserId: int.parse(user['id'].toString()),
                      otherUserName: user['name'],
                      otherUserPhoto: photoUrl,
                    )
                  )).then((_) => fetchUsers());
                },
              );
            }
          )
    );
  }
}

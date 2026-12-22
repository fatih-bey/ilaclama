import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_app/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'chat_detail_screen.dart';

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
    _timer = Timer.periodic(
      const Duration(seconds: 5),
      (timer) => fetchUsers(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void fetchUsers({bool silent = false}) async {
    if (!silent && mounted) setState(() => isLoading = true);
    SharedPreferences prefs = await SharedPreferences.getInstance();
    currentUserId = prefs.getInt('user_id') ?? 0;
    try {
      var res = await getApiDio().get(
        "https://test.gevezeler.com.tr/api/chat_users.php?user_id=$currentUserId",
      );
      if (mounted) {
        setState(() {
          if (res.data['status'] == 'success') {
            chatUsers = res.data['data'] ?? [];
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
      appBar: AppBar(
        title: const Text("Sohbetler"),
        backgroundColor: const Color(0xFF075E54),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.separated(
              itemCount: chatUsers.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                var user = chatUsers[index];
                String photoName = user['photo']?.toString() ?? '';
                String photoUrl = photoName.isNotEmpty
                    ? "https://test.gevezeler.com.tr/uploads/$photoName"
                    : "";
                int unread = int.tryParse(user['unread']?.toString() ?? '0') ?? 0;
                String name = user['name']?.toString() ?? 'Kullanıcı';
                String lastTime = user['last_time']?.toString() ?? '';
                String lastMessage = user['last_message']?.toString() ?? '';

                return ListTile(
                  leading: CircleAvatar(
                    radius: 25,
                    backgroundColor: Colors.grey[300],
                    backgroundImage:
                        photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                    child: photoUrl.isEmpty
                        ? const Icon(Icons.person, color: Colors.white, size: 30)
                        : null,
                  ),
                  title: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        lastTime,
                        style: TextStyle(
                          color: unread > 0
                              ? const Color(0xFF25D366)
                              : Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  subtitle: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          lastMessage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                      if (unread > 0)
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Color(0xFF25D366),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            unread.toString(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                    ],
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatDetailScreen(
                          currentUserId: currentUserId,
                          otherUserId:
                              int.tryParse(user['id']?.toString() ?? '0') ?? 0,
                          otherUserName: name,
                          otherUserPhoto: photoUrl,
                        ),
                      ),
                    ).then((_) => fetchUsers());
                  },
                );
              },
            ),
    );
  }
}

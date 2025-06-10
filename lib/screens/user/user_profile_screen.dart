import 'package:flutter/material.dart';
import '../../models/user_model.dart'; // Sesuaikan dengan path model kamu

class UserProfileScreen extends StatelessWidget {
  final UserModel userModel;

  const UserProfileScreen({Key? key, required this.userModel}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil Saya'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Nama: ${userModel.name}',
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'Email: ${userModel.email}',
              style: const TextStyle(fontSize: 18),
            ),
            // Tambahkan lebih banyak info jika ada
            const SizedBox(height: 8),
            Text(
              'UID: ${userModel.uid}',
              style: const TextStyle(fontSize: 18),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

class ClinicProfileScreen extends StatelessWidget {
  const ClinicProfileScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clinic Profile'),
      ),
      body: const Center(
        child: Text('This is the Clinic Profile screen'),
      ),
    );
  }
}

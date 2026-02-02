import 'package:flutter/material.dart';

class DataExportScreen extends StatelessWidget {
  const DataExportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Export Settings'),
        backgroundColor: Colors.black,
      ),
      backgroundColor: const Color(0xFF020202),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choose a method to export joystick data:',
              style: TextStyle(color: Colors.white, fontSize: 18),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.usb, color: Colors.cyanAccent, size: 32),
              title: const Text('Export via USB'),
              subtitle: const Text('Connect your device to a computer via USB to export data.', style: TextStyle(fontSize: 12, color: Colors.white54)),
              onTap: () {
                // TODO: Implement USB data export logic here
                print('Export via USB tapped');
              },
            ),
            ListTile(
              leading: const Icon(Icons.wifi, color: Colors.cyanAccent, size: 32),
              title: const Text('Export via WiFi'),
              subtitle: const Text('Connect to a WiFi network to stream or export data.', style: TextStyle(fontSize: 12, color: Colors.white54)),
              onTap: () {
                // TODO: Implement WiFi data export logic here
                print('Export via WiFi tapped');
              },
            ),
            // You can add more export options here (e.g., Bluetooth, Cloud, etc.)
          ],
        ),
      ),
    );
  }
}

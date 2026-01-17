import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../ble_service.dart';

class BluetoothPage extends StatefulWidget {
  const BluetoothPage({super.key});

  @override
  State<BluetoothPage> createState() => _BluetoothPageState();
}

class _BluetoothPageState extends State<BluetoothPage> {
  final Map<DeviceIdentifier, ScanResult> results = {};
  StreamSubscription<List<ScanResult>>? _sub;
  bool scanning = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _initAndScan();
  }

  @override
  void dispose() {
    stopScan();
    super.dispose();
  }

  Future<void> _initAndScan() async {
    await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();

    await startScan();
  }

  Future<void> startScan() async {
    results.clear();
    if (mounted) setState(() {
      scanning = true;
      _status = "Scanning...";
    });

    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));

      _sub?.cancel();
      _sub = FlutterBluePlus.scanResults.listen((list) {
        for (final r in list) {
          if (r.device.platformName.isNotEmpty) {
            results[r.device.remoteId] = r;
          }
        }
        if (mounted) setState(() {});
      });

      await Future.delayed(const Duration(seconds: 5));
    } catch (e) {
      if (mounted) {
        setState(() {
          _status = "Scan Error: $e";
        });
      }
    }
    stopScan();
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    _sub?.cancel();
    _sub = null;
    if (mounted) setState(() {
      scanning = false;
      _status = null;
    });
  }

  Future<void> connectTo(BluetoothDevice d) async {
    if (mounted) setState(() => _status = "Connecting to ${d.platformName}...");

    try {
      await stopScan();

      if (BleManager().connectedDevice != null) {
        await BleManager().disconnect();
      }
      await d.connect(timeout: const Duration(seconds: 15));


      if (mounted) setState(() => _status = "Discovering services...");
      final services = await d.discoverServices();

      BluetoothCharacteristic? chosen;

      for (final s in services) {
        for (final c in s.characteristics) {
          if (c.properties.write || c.properties.writeWithoutResponse) {
            chosen = c;
            break;
          }
        }
        if (chosen != null) break;
      }

      if (chosen == null) {
        await d.disconnect();
        if (mounted) {
          setState(() => _status = "No writable characteristic found");
        }
        return;
      }

      BleManager().connectedDevice = d;
      BleManager().writeChar = chosen;

      if (mounted) {
        setState(() => _status = "Connected!");
        Navigator.pop(context);
      }
    } catch (e) {
      try {
        await d.disconnect();
      } catch (_) {}
      if (mounted) {
        setState(() => _status = "Connection Failed: $e");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = results.values.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Bluetooth"),
        actions: [
          IconButton(
            onPressed: scanning ? null : startScan,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_status != null) Padding(
            padding: const EdgeInsets.all(8.0),
            child: Text(_status!),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) {
                final r = list[i];
                final name = r.device.platformName.isEmpty ? "Unknown" : r.device.platformName;

                return ListTile(
                  title: Text(name),
                  subtitle: Text(r.device.remoteId.toString()),
                  onTap: () => connectTo(r.device),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class BleManager {
  static final BleManager _instance = BleManager._internal();
  factory BleManager() => _instance;
  BleManager._internal();

  BluetoothDevice? connectedDevice;
  BluetoothCharacteristic? writeChar;

  bool get isConnected => connectedDevice != null && writeChar != null;

  Future<void> send(String data) async {
    if (!isConnected) return;
    try {
      await writeChar!.write(utf8.encode(data), withoutResponse: true);
    } catch (_) {}
  }

  Future<void> disconnect() async {
    try {
      await connectedDevice?.disconnect();
    } catch (_) {}
    connectedDevice = null;
    writeChar = null;
  }
}

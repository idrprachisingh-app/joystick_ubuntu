import 'dart:async';
import 'package:flutter/material.dart';

// Data model for the stream
class RCData {
  final Offset leftJoy, rightJoy;
  final int tri1, tri2, sw1, sw2;
  final int btnA, btnB;
  final bool powerOn;

  RCData({
    required this.leftJoy,
    required this.rightJoy,
    required this.tri1,
    required this.tri2,
    required this.sw1,
    required this.sw2,
    required this.btnA,
    required this.btnB,
    required this.powerOn,
  });
}

class RCDataScreen extends StatefulWidget {
  final Stream<RCData> dataStream;
  const RCDataScreen({super.key, required this.dataStream});

  @override
  State<RCDataScreen> createState() => _RCDataScreenState();
}

class _RCDataScreenState extends State<RCDataScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('RC Data Live Stream'),
        backgroundColor: Colors.black,
      ),
      backgroundColor: const Color(0xFF020202),
      body: StreamBuilder<RCData>(
        stream: widget.dataStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}", style: const TextStyle(color: Colors.red)));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data!;
          return Center(
            child: RCDataPanel(
              leftJoy: data.leftJoy,
              rightJoy: data.rightJoy,
              tri1: data.tri1,
              tri2: data.tri2,
              sw1: data.sw1,
              sw2: data.sw2,
              btnA: data.btnA,
              btnB: data.btnB,
              powerOn: data.powerOn,
            ),
          );
        },
      ),
    );
  }
}

class RCDataPanel extends StatelessWidget {
  final Offset leftJoy, rightJoy;
  final int tri1, tri2, sw1, sw2;
  final int btnA, btnB;
  final bool powerOn;

  const RCDataPanel({
    super.key,
    required this.leftJoy,
    required this.rightJoy,
    required this.tri1,
    required this.tri2,
    required this.sw1,
    required this.sw2,
    required this.btnA,
    required this.btnB,
    required this.powerOn,
  });

  @override
  Widget build(BuildContext context) {
    TextStyle t = const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.cyanAccent);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.cyanAccent.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("RC LIVE DATA", style: t.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),

          Text("L-JOY  X:${leftJoy.dx.toStringAsFixed(2)}  Y:${leftJoy.dy.toStringAsFixed(2)}", style: t),
          Text("R-JOY  X:${rightJoy.dx.toStringAsFixed(2)}  Y:${rightJoy.dy.toStringAsFixed(2)}", style: t),

          const SizedBox(height: 6),
          Text("MODE1: $tri1   MODE2: $tri2", style: t),
          Text("SW-A:  $sw1    SW-B:  $sw2", style: t),

          const SizedBox(height: 6),
          Text("BTN A: $btnA   BTN B: $btnB", style: t),
          Text("POWER: ${powerOn ? "ON" : "OFF"}", style: t.copyWith(color: powerOn ? Colors.greenAccent : Colors.redAccent)),
        ],
      ),
    );
  }
}

// This file is intentionally left blank to resolve conflicts.
// lib/screens/controller_ui.dart
import 'dart:async';

import 'package:flutter/material.dart';


import '../ble_service.dart';
import 'bluetooth_page.dart';

class HudItem {
  final String id;
  final Offset pos;
  final double scale;

  const HudItem({
    required this.id,
    required this.pos,
    this.scale = 1.0,
  });

  HudItem copyWith({Offset? pos, double? scale}) {
    return HudItem(
      id: id,
      pos: pos ?? this.pos,
      scale: scale ?? this.scale,
    );
  }

  Map<String, dynamic> toJson() => {
    'dx': pos.dx,
    'dy': pos.dy,
    'scale': scale,
  };
}

class ControllerUI extends StatefulWidget {
  const ControllerUI({super.key});

  @override
  State<ControllerUI> createState() => _ControllerUIState();
}

class _ControllerUIState extends State<ControllerUI> {
  bool powerOn = true;
  bool hudEdit = false;

  Offset leftJoy = Offset.zero;
  Offset rightJoy = Offset.zero;

  double arcLeft = 0.5;
  double arcRight = 0.5;

  late Map<String, HudItem> hud;
  Timer? tx;

  @override
  void initState() {
    super.initState();
    _initHud();

    tx = Timer.periodic(const Duration(milliseconds: 60), (_) {
      if (powerOn && BleManager().isConnected) {
        BleManager().send(_rcCsv());
      }
    });
  }

  @override
  void dispose() {
    tx?.cancel();
    super.dispose();
  }

  void _initHud() {
    hud = {
      "joyL": const HudItem(id: "joyL", pos: Offset(0.15, 0.45)),
      "joyR": const HudItem(id: "joyR", pos: Offset(0.70, 0.45)),
      "power": const HudItem(id: "power", pos: Offset(0.47, 0.05)),
      "bt": const HudItem(id: "bt", pos: Offset(0.05, 0.05)),
    };
  }

  String _rcCsv() {
    int m(double v) => (1500 + v.clamp(-1, 1) * 500).round();
    return "${m(-leftJoy.dy)},${m(leftJoy.dx)},${m(-rightJoy.dy)},${m(rightJoy.dx)}\n";
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: Stack(
        children: [
          _ArcGlow(left: true, value: arcLeft),
          _ArcGlow(left: false, value: arcRight),

          _hud(
            hud["bt"]!,
            size,
            _chip(
              BleManager().isConnected ? "LINKED" : "BT",
                  () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BluetoothPage()),
              ).then((_) => setState(() {})),
            ),
          ),

          _hud(
            hud["power"]!,
            size,
            _powerBtn(),
          ),

          _hud(
            hud["joyL"]!,
            size,
            _joystick((v) => setState(() => leftJoy = v)),
          ),

          _hud(
            hud["joyR"]!,
            size,
            _joystick((v) => setState(() => rightJoy = v)),
          ),
        ],
      ),
    );
  }

  Widget _hud(HudItem item, Size s, Widget child) {
    return Positioned(
      left: item.pos.dx * s.width,
      top: item.pos.dy * s.height,
      child: Transform.scale(
        scale: item.scale,
        child: IgnorePointer(
          ignoring: hudEdit,
          child: child,
        ),
      ),
    );
  }

  Widget _joystick(ValueChanged<Offset> onMove) {
    Offset pos = Offset.zero;
    const double size = 160;
    const double stickSize = 60;
    const double range = (size - stickSize) / 2;

    return StatefulBuilder(
      builder: (_, set) => GestureDetector(
        onPanUpdate: powerOn
            ? (d) {
          set(() {
            pos += d.delta;
            // Clamp movement to a square area
            pos = Offset(
              pos.dx.clamp(-range, range),
              pos.dy.clamp(-range, range),
            );
            onMove(Offset(pos.dx / range, pos.dy / range));
          });
        }
            : null,
        onPanEnd: (_) {
          set(() => pos = Offset.zero);
          onMove(Offset.zero);
        },
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.rectangle, // Changed to rectangle for square visual
            borderRadius: BorderRadius.circular(20), // Optional: rounded corners
            color: Colors.white.withOpacity(0.05),
            border: Border.all(color: Colors.white24),
          ),
          child: Center(
            child: Transform.translate(
              offset: pos,
              child: Container(
                width: stickSize,
                height: stickSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.25),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _powerBtn() {
    return GestureDetector(
      onTap: () => setState(() => powerOn = !powerOn),
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: powerOn ? Colors.greenAccent : Colors.white24,
            width: 3,
          ),
        ),
        child: Icon(
          Icons.power_settings_new,
          size: 36,
          color: powerOn ? Colors.greenAccent : Colors.white38,
        ),
      ),
    );
  }

  Widget _chip(String t, VoidCallback tap) {
    return GestureDetector(
      onTap: tap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: Colors.white.withOpacity(0.06),
        ),
        child: Text(t),
      ),
    );
  }
}

/* ================= ARC GLOW ================= */

class _ArcGlow extends StatelessWidget {
  final bool left;
  final double value;

  const _ArcGlow({required this.left, required this.value});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ArcPainter(left: left, value: value),
      size: MediaQuery.of(context).size,
    );
  }
}

class _ArcPainter extends CustomPainter {
  final bool left;
  final double value;

  _ArcPainter({required this.left, required this.value});

  @override
  void paint(Canvas c, Size s) {
    final center = left ? Offset(s.width * 0.22, 0) : Offset(s.width * 0.78, 0);
    final r = s.width * 0.35;
    final start = left ? 0.15 : 1.9;
    const sweep = 1.1;

    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = Colors.white.withOpacity(0.08);

    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = Colors.greenAccent.withOpacity(0.5);

    final rect = Rect.fromCircle(center: center, radius: r);
    c.drawArc(rect, start, sweep, false, base);
    c.drawArc(rect, start, sweep * value, false, glow);
  }

  @override
  bool shouldRepaint(covariant _ArcPainter old) => old.value != value;
}




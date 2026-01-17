import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/* ============================================================
    GLOBAL BLE MANAGER (Singleton)
   ============================================================ */
class BleManager {
  static final BleManager _instance = BleManager._internal();
  factory BleManager() => _instance;
  BleManager._internal();

  BluetoothDevice? connectedDevice;
  BluetoothCharacteristic? writeChar;

  bool get isReady => connectedDevice != null && writeChar != null;

  Future<void> sendRcCsv(String csv) async {
    if (isReady) {
      try {
        await writeChar!.write(utf8.encode(csv), withoutResponse: true);
      } catch (_) {}
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const ControllerApp());
}

class ControllerApp extends StatelessWidget {
  const ControllerApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF020202),
      ),
      home: const ControllerUI(),
    );
  }
}

/* ============================================================
    MODELS
   ============================================================ */
class HudItem {
  final String id;
  final Offset posPct;
  final double scale;
  const HudItem({required this.id, required this.posPct, this.scale = 1.0});

  HudItem copyWith({Offset? posPct, double? scale}) =>
      HudItem(id: id, posPct: posPct ?? this.posPct, scale: scale ?? this.scale);

  Map<String, dynamic> toJson() => {'id': id, 'dx': posPct.dx, 'dy': posPct.dy, 'scale': scale};
}

/* ============================================================
    MAIN UI
   ============================================================ */
class ControllerUI extends StatefulWidget {
  const ControllerUI({super.key});
  @override
  State<ControllerUI> createState() => _ControllerUIState();
}

class _ControllerUIState extends State<ControllerUI> {
  bool powerOn = true;
  bool hudEditMode = false;
  bool hudMoveEnabled = true;
  bool hudResizeEnabled = true;

  Offset leftJoy = Offset.zero, rightJoy = Offset.zero;
  int sw1 = 1500, sw2 = 980, sw3 = 980, sw4 = 1500;
  int sw1Dir = 1, sw4Dir = 1;

  double arcLeft = 0.5, arcRight = 0.5;
  int btnAValue = 980, btnBValue = 980;

  late Map<String, HudItem> hud;
  Timer? _txTimer;

  @override
  void initState() {
    super.initState();
    _resetHud();
    _loadLayout();
    _txTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (powerOn && BleManager().isReady) {
        BleManager().sendRcCsv(_getFormattedData());
      }
    });
  }

  void _resetHud() {
    setState(() {
      hud = {
        "bt": const HudItem(id: "bt", posPct: Offset(0.02, 0.05)),
        "power": const HudItem(id: "power", posPct: Offset(0.47, 0.02)),
        "swLeft": const HudItem(id: "swLeft", posPct: Offset(0.18, 0.12)),
        "swRight": const HudItem(id: "swRight", posPct: Offset(0.72, 0.12)),
        "joyLeft": const HudItem(id: "joyLeft", posPct: Offset(0.10, 0.42)),
        "joyRight": const HudItem(id: "joyRight", posPct: Offset(0.64, 0.42)),
        "btnA": const HudItem(id: "btnA", posPct: Offset(0.38, 0.72)),
        "btnB": const HudItem(id: "btnB", posPct: Offset(0.52, 0.72)),
        "monitor": const HudItem(id: "monitor", posPct: Offset(0.02, 0.88)),
      };
    });
  }

  Future<void> _saveLayout() async {
    final prefs = await SharedPreferences.getInstance();
    hud.forEach((key, item) => prefs.setString('hud_$key', jsonEncode(item.toJson())));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Layout Saved")));
  }

  Future<void> _loadLayout() async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, HudItem> loadedHud = Map.from(hud);
    hud.forEach((key, item) {
      String? data = prefs.getString('hud_$key');
      if (data != null) {
        var map = jsonDecode(data);
        loadedHud[key] = HudItem(id: map['id'], posPct: Offset(map['dx'], map['dy']), scale: map['scale']);
      }
    });
    setState(() => hud = loadedHud);
  }

  String _getFormattedData() {
    int mapV(double v) => (1500 + (v * 520)).round().clamp(980, 2020);
    return "${mapV(-leftJoy.dy)},${mapV(leftJoy.dx)},${mapV(-rightJoy.dy)},${mapV(rightJoy.dx)},$sw1,$sw2,$sw3,$sw4,${(1000 + arcLeft * 1000).round()},${(1000 + arcRight * 1000).round()},$btnAValue,$btnBValue\n";
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width, h = MediaQuery.of(context).size.height;
    return Scaffold(
      body: Stack(
        children: [
          // ✅ FIXED SLIDERS: TOP LEFT & TOP RIGHT ANCHORED
          _ArcSlider(enabled: powerOn && !hudEditMode, leftSide: true, value: arcLeft, onChanged: (v) => setState(() => arcLeft = v)),
          _ArcSlider(enabled: powerOn && !hudEditMode, leftSide: false, value: arcRight, onChanged: (v) => setState(() => arcRight = v)),

          HudWrapper(
            item: hud["bt"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["bt"] = ni),
            child: _ActionChip(label: BleManager().isReady ? "LINKED" : "BT UART", active: BleManager().isReady, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BluetoothPage())).then((_) => setState(() {}))),
          ),
          HudWrapper(
            item: hud["power"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["power"] = ni),
            child: _PowerBtn(isOn: powerOn, onTap: () => setState(() => powerOn = !powerOn)),
          ),

          // LEFT TOGGLES: SW1 (3-pos logic)
          HudWrapper(
            item: hud["swLeft"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["swLeft"] = ni),
            child: Row(children: [
              _DigitalSwitch(
                label: "SW1", options: 3, currentVal: sw1, enabled: powerOn,
                onToggle: (_) {
                  setState(() {
                    if (sw1 == 980) { sw1 = 1500; sw1Dir = 1; }
                    else if (sw1 == 1500) { sw1 = (sw1Dir == 1) ? 2020 : 980; }
                    else { sw1 = 1500; sw1Dir = -1; }
                  });
                },
              ),
              const SizedBox(width: 15),
              _DigitalSwitch(label: "SW2", options: 2, currentVal: sw2, onToggle: (v) => setState(() => sw2 = v), enabled: powerOn),
            ]),
          ),

          // RIGHT TOGGLES: SW4 (3-pos logic)
          HudWrapper(
            item: hud["swRight"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["swRight"] = ni),
            child: Row(children: [
              _DigitalSwitch(label: "SW3", options: 2, currentVal: sw3, onToggle: (v) => setState(() => sw3 = v), enabled: powerOn),
              const SizedBox(width: 15),
              _DigitalSwitch(
                label: "SW4", options: 3, currentVal: sw4, enabled: powerOn,
                onToggle: (_) {
                  setState(() {
                    if (sw4 == 980) { sw4 = 1500; sw4Dir = 1; }
                    else if (sw4 == 1500) { sw4 = (sw4Dir == 1) ? 2020 : 980; }
                    else { sw4 = 1500; sw4Dir = -1; }
                  });
                },
              ),
            ]),
          ),

          HudWrapper(
            item: hud["btnA"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["btnA"] = ni),
            child: _RoundBtn(label: "A", enabled: powerOn, active: btnAValue == 2020, onTap: () => setState(() => btnAValue = (btnAValue == 980 ? 2020 : 980))),
          ),
          HudWrapper(
            item: hud["btnB"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["btnB"] = ni),
            child: _RoundBtn(label: "B", enabled: powerOn, active: btnBValue == 2020, onTap: () => setState(() => btnBValue = (btnBValue == 980 ? 2020 : 980))),
          ),

          HudWrapper(
            item: hud["joyLeft"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["joyLeft"] = ni),
            child: _Joystick(enabled: powerOn && !hudEditMode, onMove: (v) => setState(() => leftJoy = v)),
          ),
          HudWrapper(
            item: hud["joyRight"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["joyRight"] = ni),
            child: _Joystick(enabled: powerOn && !hudEditMode, onMove: (v) => setState(() => rightJoy = v)),
          ),
          HudWrapper(
            item: hud["monitor"]!, containerW: w, containerH: h, editMode: hudEditMode, moveEnabled: hudMoveEnabled, resizeEnabled: hudResizeEnabled,
            onChanged: (ni) => setState(() => hud["monitor"] = ni),
            child: _LiveMonitor(data: _getFormattedData()),
          ),
          Positioned(top: 20, right: 20, child: IconButton(icon: const Icon(Icons.settings, size: 32, color: Colors.white12), onPressed: _openSettings)),
        ],
      ),
    );
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0A0A0A),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setMState) => Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("SYSTEM CALIBRATION", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white70)),
              SwitchListTile(title: const Text("Edit Layout"), value: hudEditMode, onChanged: (v) { setState(() => hudEditMode = v); setMState(() {}); }),
              if (hudEditMode) ...[
                CheckboxListTile(title: const Text("Allow Movement"), value: hudMoveEnabled, onChanged: (v) { setState(() => hudMoveEnabled = v!); setMState(() {}); }),
                CheckboxListTile(title: const Text("Allow Scaling"), value: hudResizeEnabled, onChanged: (v) { setState(() => hudResizeEnabled = v!); setMState(() {}); }),
                Row(children: [
                  Expanded(child: ElevatedButton(onPressed: _saveLayout, child: const Text("SAVE"))),
                  const SizedBox(width: 10),
                  Expanded(child: ElevatedButton(onPressed: () { _resetHud(); Navigator.pop(context); }, child: const Text("RESET"))),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/* ============================================================
    COMPONENTS (Strict Fixes for widgets.dart Crashes)
   ============================================================ */

class _ArcSlider extends StatelessWidget {
  final bool enabled, leftSide; final double value; final ValueChanged<double> onChanged;
  const _ArcSlider({required this.enabled, required this.leftSide, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        // Positioned at extreme upper edges
        final center = leftSide ? Offset(w * 0.04, 0) : Offset(w * 0.96, 0);
        final radius = min(w, 780) * 0.45;

        // Start angle for left is different to ensure it calculates drag correctly
        final startAngle = leftSide ? 0.90 : 1.25;
        const sweepAngle = 1.0;

        final knobPos = Offset(center.dx + radius * cos(startAngle + sweepAngle * value), center.dy + radius * sin(startAngle + sweepAngle * value));
        return Stack(children: [
          CustomPaint(painter: _ArcPainter(center: center, radius: radius, start: startAngle, sweep: sweepAngle, value: value)),
          if (enabled) Positioned.fill(child: GestureDetector(onPanUpdate: (d) {
            // Corrected drag calculation for left-side slider
            final angle = atan2(d.localPosition.dy - center.dy, d.localPosition.dx - center.dx);
            onChanged(((angle - startAngle) / sweepAngle).clamp(0.0, 1.0));
          }, child: Container(decoration: const BoxDecoration(color: Colors.transparent)))),
          Positioned(left: knobPos.dx - 14, top: knobPos.dy - 14, child: Container(width: 28, height: 28, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF35F6A3), boxShadow: [BoxShadow(color: const Color(0xFF35F6A3).withOpacity(0.6), blurRadius: 15)]))),
        ]);
      }),
    );
  }
}

class _ArcPainter extends CustomPainter {
  final Offset center; final double radius, start, sweep, value;
  _ArcPainter({required this.center, required this.radius, required this.start, required this.sweep, required this.value});
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    // Draw base arc
    canvas.drawArc(rect, start, sweep, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = Colors.white.withOpacity(0.04)..strokeCap = StrokeCap.round);
    // Draw progress arc
    canvas.drawArc(rect, start, sweep * value, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 10..color = const Color(0xFF35F6A3).withOpacity(0.4)..strokeCap = StrokeCap.round);
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _Joystick extends StatefulWidget {
  final bool enabled; final ValueChanged<Offset> onMove;
  const _Joystick({required this.enabled, required this.onMove});
  @override
  State<_Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<_Joystick> {
  Offset pos = Offset.zero;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 170, height: 170,
      decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withOpacity(0.05), // ✅ FIXED ASSERTION
          border: Border.all(color: Colors.white.withOpacity(0.08), width: 2)
      ),
      child: GestureDetector(
        onPanUpdate: widget.enabled ? (d) {
          setState(() {
            pos += d.delta;
            if (pos.distance > 75) pos = Offset.fromDirection(pos.direction, 75);
            double absX = pos.dx.abs(); double absY = pos.dy.abs();
            double maxComp = max(absX, absY);
            if (maxComp > 0) {
              double multiplier = pos.distance / maxComp;
              widget.onMove(Offset((pos.dx * multiplier) / 75, (pos.dy * multiplier) / 75).clamp(const Offset(-1, -1), const Offset(1, 1)));
            }
          });
        } : null,
        onPanEnd: (_) { setState(() => pos = Offset.zero); widget.onMove(Offset.zero); },
        child: Center(child: Transform.translate(offset: pos, child: Container(width: 75, height: 75, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(0.12), border: Border.all(color: Colors.white24, width: 2))))),
      ),
    );
  }
}

class _DigitalSwitch extends StatelessWidget {
  final String label; final int options, currentVal; final ValueChanged<int> onToggle; final bool enabled;
  const _DigitalSwitch({required this.label, required this.options, required this.currentVal, required this.onToggle, required this.enabled});
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text(label, style: const TextStyle(fontSize: 10, color: Colors.white24)),
      GestureDetector(
        onTap: enabled ? () {
          if (options == 2) onToggle(currentVal == 980 ? 2020 : 980);
          else onToggle(currentVal);
        } : null,
        child: Container(
          width: 48, height: 95, decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
          child: Stack(alignment: Alignment.center, children: [
            Container(width: 4, height: 50, decoration: const BoxDecoration(color: Colors.black)),
            AnimatedPositioned(duration: const Duration(milliseconds: 150), bottom: currentVal == 980 ? 10 : (options == 3 && currentVal == 1500 ? 34 : 56), child: Container(width: 32, height: 28, decoration: BoxDecoration(color: Colors.grey[850], borderRadius: BorderRadius.circular(4)))),
          ]),
        ),
      ),
    ]);
  }
}

class _RoundBtn extends StatelessWidget {
  final String label; final bool enabled, active; final VoidCallback onTap;
  const _RoundBtn({required this.label, required this.enabled, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 80, height: 80,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? Colors.cyan.withOpacity(0.3) : Colors.white.withOpacity(0.05), // ✅ FIXED ASSERTION
          border: Border.all(color: active ? Colors.cyanAccent : Colors.white12, width: 2),
        ),
        child: Center(child: Text(label, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white70))),
      ),
    );
  }
}

class HudWrapper extends StatefulWidget {
  final HudItem item; final double containerW, containerH; final bool editMode, moveEnabled, resizeEnabled;
  final ValueChanged<HudItem> onChanged; final Widget child;
  const HudWrapper({super.key, required this.item, required this.containerW, required this.containerH, required this.editMode, required this.moveEnabled, required this.resizeEnabled, required this.onChanged, required this.child});
  @override State<HudWrapper> createState() => _HudWrapperState();
}

class _HudWrapperState extends State<HudWrapper> {
  double _initScale = 1.0;
  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.item.posPct.dx * widget.containerW,
      top: widget.item.posPct.dy * widget.containerH,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: (_) => _initScale = widget.item.scale,
        onScaleUpdate: widget.editMode ? (d) {
          double nx = widget.item.posPct.dx, ny = widget.item.posPct.dy, ns = widget.item.scale;
          if (widget.moveEnabled && d.pointerCount == 1) {
            nx = (widget.item.posPct.dx + d.focalPointDelta.dx / widget.containerW).clamp(0.0, 0.95);
            ny = (widget.item.posPct.dy + d.focalPointDelta.dy / widget.containerH).clamp(0.0, 0.95);
          }
          if (widget.resizeEnabled && d.pointerCount == 2) ns = (_initScale * d.scale).clamp(0.4, 4.0);
          widget.onChanged(widget.item.copyWith(posPct: Offset(nx, ny), scale: ns));
        } : null,
        child: Transform.scale(scale: widget.item.scale, child: Container(decoration: BoxDecoration(border: widget.editMode ? Border.all(color: Colors.cyanAccent) : null), child: IgnorePointer(ignoring: widget.editMode, child: widget.child))),
      ),
    );
  }
}

class _PowerBtn extends StatelessWidget {
  final bool isOn; final VoidCallback onTap;
  const _PowerBtn({required this.isOn, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(onTap: onTap, child: AnimatedContainer(duration: const Duration(milliseconds: 200), padding: const EdgeInsets.all(12), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: isOn ? const Color(0xFF35F6A3) : Colors.white10, width: 3), boxShadow: isOn ? [const BoxShadow(color: Color(0xFF35F6A3), blurRadius: 30)] : []), child: Icon(Icons.power_settings_new, color: isOn ? const Color(0xFF35F6A3) : Colors.white12, size: 42)));
  }
}

class _LiveMonitor extends StatelessWidget {
  final String data;
  const _LiveMonitor({required this.data});
  @override
  Widget build(BuildContext context) {
    return Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(10)), child: Text(data.trim(), style: const TextStyle(fontSize: 13, fontFamily: 'monospace', color: Colors.cyanAccent)));
  }
}

class _ActionChip extends StatelessWidget {
  final String label; final bool active; final VoidCallback onTap;
  const _ActionChip({required this.label, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return ActionChip(label: Text(label), onPressed: onTap, backgroundColor: active ? Colors.cyan.withOpacity(0.2) : Colors.white10);
  }
}

class BluetoothPage extends StatefulWidget {
  const BluetoothPage({super.key});
  @override
  State<BluetoothPage> createState() => _BluetoothPageState();
}

class _BluetoothPageState extends State<BluetoothPage> {
  List<ScanResult> results = [];
  bool scanning = false;
  void _scan() async {
    await [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.location].request();
    setState(() => scanning = true);
    FlutterBluePlus.startScan(timeout: const Duration(seconds: 4));
    FlutterBluePlus.scanResults.listen((l) => setState(() => results = l));
    await Future.delayed(const Duration(seconds: 4));
    if (mounted) setState(() => scanning = false);
  }
  @override void initState() { super.initState(); _scan(); }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("System Link"), backgroundColor: Colors.black),
      body: ListView.builder(
        itemCount: results.length,
        itemBuilder: (c, i) => ListTile(
          title: Text(results[i].device.platformName.isEmpty ? "Unknown" : results[i].device.platformName),
          onTap: () async {
            await results[i].device.connect();
            var srv = await results[i].device.discoverServices();
            for (var s in srv) {
              for (var char in s.characteristics) {
                if (char.properties.write || char.properties.writeWithoutResponse) {
                  BleManager().connectedDevice = results[i].device;
                  BleManager().writeChar = char;
                  Navigator.pop(context); return;
                }
              }
            }
          },
        ),
      ),
    );
  }
}

extension OffsetClamp on Offset {
  Offset clamp(Offset min, Offset max) =>
      Offset(dx.clamp(min.dx, max.dx), dy.clamp(min.dy, max.dy));
}
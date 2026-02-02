import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'rc_data_screen.dart';
import 'data_export_screen.dart';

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
      } catch (_) { await disconnect(); }
    }
  }

  Future<void> disconnect() async {
    await connectedDevice?.disconnect();
    connectedDevice = null;
    writeChar = null;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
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
        canvasColor: const Color(0xFF0A0A0A),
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
  bool _isMenuOpen = false;
  bool _showDiscardConfirm = false;

  Offset leftJoy = Offset.zero, rightJoy = Offset.zero;
  double arcLeft = 0.5, arcRight = 0.5;
  int sw1 = 1500, sw2 = 980, sw3 = 980, sw4 = 1500;
  int btnAValue = 980, btnBValue = 980;
  int sw1Dir = 1, sw4Dir = 1;

  late Map<String, HudItem> hud;
  Timer? _txTimer;
  final _rcDataStreamController = StreamController<RCData>.broadcast();

  @override
  void initState() {
    super.initState();
    _resetHud();
    _loadLayout();
    _txTimer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      final data = RCData(
        leftJoy: leftJoy,
        rightJoy: rightJoy,
        tri1: sw1,
        tri2: sw4,
        sw1: sw2,
        sw2: sw3,
        btnA: btnAValue,
        btnB: btnBValue,
        powerOn: powerOn,
      );
      _rcDataStreamController.add(data);
      if (powerOn && BleManager().isReady) BleManager().sendRcCsv(_getFormattedData());
    });
  }

  @override
  void dispose() {
    _txTimer?.cancel();
    _rcDataStreamController.close();
    super.dispose();
  }

  void _resetHud() {
    setState(() {
      hud = {
        "settings": const HudItem(id: "settings", posPct: Offset(0.92, 0.04)),
        "bt": const HudItem(id: "bt", posPct: Offset(0.02, 0.05)),
        "power": const HudItem(id: "power", posPct: Offset(0.47, 0.05)),
        "arcL": const HudItem(id: "arcL", posPct: Offset(0.12, 0.05)),
        "arcR": const HudItem(id: "arcR", posPct: Offset(0.82, 0.05)),
        "swLeft": const HudItem(id: "swLeft", posPct: Offset(0.18, 0.15)),
        "swRight": const HudItem(id: "swRight", posPct: Offset(0.72, 0.15)),
        "joyLeft": const HudItem(id: "joyLeft", posPct: Offset(0.10, 0.45)),
        "joyRight": const HudItem(id: "joyRight", posPct: Offset(0.64, 0.45)),
        "btnA": const HudItem(id: "btnA", posPct: Offset(0.38, 0.75)),
        "btnB": const HudItem(id: "btnB", posPct: Offset(0.52, 0.75)),
        "monitor": const HudItem(id: "monitor", posPct: Offset(0.02, 0.88)),
        // New drone control buttons
        "droneBattery": const HudItem(id: "droneBattery", posPct: Offset(0.20, 0.25)),
        "flightMode": const HudItem(id: "flightMode", posPct: Offset(0.70, 0.25)),
        "takeoff": const HudItem(id: "takeoff", posPct: Offset(0.25, 0.35)),
        "land": const HudItem(id: "land", posPct: Offset(0.65, 0.35)),
        "rtl": const HudItem(id: "rtl", posPct: Offset(0.30, 0.45)),
        "hold": const HudItem(id: "hold", posPct: Offset(0.60, 0.45)),
        "track": const HudItem(id: "track", posPct: Offset(0.45, 0.55)),
      };
    });
  }

  Future<void> _saveLayout() async {
    final prefs = await SharedPreferences.getInstance();
    hud.forEach((k, v) => prefs.setString('hud_$k', jsonEncode(v.toJson())));
    setState(() { hudEditMode = false; _isMenuOpen = false; });
  }

  Future<void> _loadLayout() async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, HudItem> loaded = Map.from(hud);
    hud.forEach((k, v) {
      String? d = prefs.getString('hud_$k');
      if (d != null) {
        var m = jsonDecode(d);
        loaded[k] = HudItem(id: m['id'], posPct: Offset(m['dx'], m['dy']), scale: m['scale']);
      }
    });
    setState(() => hud = loaded);
  }

  String _getFormattedData() {
    int mJ(double v) => (1500 + (v * 520)).round().clamp(980, 2020);
    int mA(double v) => (1000 + (v * 1000)).round().clamp(1000, 2000);
    return "${mJ(-leftJoy.dy)},${mJ(leftJoy.dx)},${mJ(-rightJoy.dy)},${mJ(rightJoy.dx)},$sw1,$sw2,$sw3,$sw4,${mA(arcLeft)},${mA(arcRight)},$btnAValue,$btnBValue\n";
  }



    @override@override
Widget build(BuildContext context) {
  final w = MediaQuery.of(context).size.width;
  final h = MediaQuery.of(context).size.height;

  bool blockHud = _isMenuOpen || _showDiscardConfirm;

  return Scaffold(
    body: Stack(
      children: [

        // ===== HUD LAYER =====
        if (!blockHud)
          ...hud.entries.map((e) {
            return HudWrapper(
              key: ValueKey(e.value.id),
              item: e.value,
              containerW: w,
              containerH: h,
              editMode: hudEditMode,
              onChanged: (ni) => setState(() => hud[e.key] = ni),
              child: _buildHudWidget(e.key),
            );
          }).toList(),

        // Battery HUD
        if (!blockHud && !hudEditMode)
          Positioned(
            top: 10,
            left: w * 0.35,
            right: w * 0.35,
            child: const _BatteryHUD(voltage: 12.6, percent: 0.85),
          ),

        // Tap outside to close menu
        if (_isMenuOpen)
          Positioned.fill(
            child: GestureDetector(
              onTap: () => setState(() => _isMenuOpen = false),
              child: Container(color: Colors.black54),
            ),
          ),

        // ===== TOP SYSTEM TRAY =====
        AnimatedPositioned(
          duration: const Duration(milliseconds: 400),
          curve: Curves.fastOutSlowIn,
          top: _isMenuOpen ? 0 : -h,
          left: 0,
          right: 0,
          child: _SystemTray(
            onEdit: () => setState(() {
              hudEditMode = true;
              _isMenuOpen = false;
            }),
            onClose: () => setState(() => _isMenuOpen = false),
            onSave: _saveLayout,
            onExitWithoutSaving: () {
              _loadLayout();
              setState(() {
                hudEditMode = false;
                _isMenuOpen = false;
              });
            },
            onExit: () => setState(() {
              hudEditMode = false;
              _isMenuOpen = false;
            }),
            onRcData: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RCDataScreen(dataStream: _rcDataStreamController.stream),
              ),
            ),
            onDataExport: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DataExportScreen()),
            ),
          ),
        ),

        // ===== EDITOR BAR =====
        if (hudEditMode)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 60,
              decoration: BoxDecoration(
                color: Colors.black87,
                border: const Border(bottom: BorderSide(color: Colors.cyanAccent)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _HeaderBtn(
                    label: "DISCARD CHANGES",
                    color: Colors.redAccent,
                    onTap: () => setState(() => _showDiscardConfirm = true),
                  ),
                  const Text(
                    "LAYOUT EDITOR ACTIVE",
                    style: TextStyle(fontSize: 10, letterSpacing: 2, color: Colors.white38),
                  ),
                  _HeaderBtn(
                    label: "SAVE & LOCK",
                    color: Colors.cyanAccent,
                    onTap: _saveLayout,
                  ),
                ],
              ),
            ),
          ),

        // ===== DISCARD DIALOG =====
        if (_showDiscardConfirm)
          _ConfirmDialog(
            onCancel: () => setState(() => _showDiscardConfirm = false),
            onConfirm: () {
              _loadLayout();
              setState(() {
                hudEditMode = false;
                _showDiscardConfirm = false;
              });
            },
          ),

        // ===== TOP HANDLE =====
        if (!hudEditMode && !_isMenuOpen)
          Positioned(
            top: 0,
            left: w * 0.45,
            right: w * 0.45,
            child: GestureDetector(
              onTap: () => setState(() => _isMenuOpen = true),
              child: Container(
                height: 30,
                decoration: const BoxDecoration(
                  color: Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(15)),
                ),
                child: const Icon(Icons.arrow_drop_down, color: Colors.cyanAccent, size: 20),
              ),
            ),
          ),
      ],
    ),
  );
}

    Widget build(BuildContext context) {
      final w = MediaQuery.of(context).size.width;
      final h = MediaQuery.of(context).size.height;

      bool blockHud = _isMenuOpen || _showDiscardConfirm;

      return Scaffold(
        body: Stack(
          children: [

            // ===== HUD LAYER =====
            if (!blockHud)
              ...hud.entries.map((e) {
                return HudWrapper(
                  key: ValueKey(e.value.id),
                  item: e.value,
                  containerW: w,
                  containerH: h,
                  editMode: hudEditMode,
                  onChanged: (ni) => setState(() => hud[e.key] = ni),
                  child: _buildHudWidget(e.key),
                );
              }).toList(),

            // Battery HUD
            if (!blockHud && !hudEditMode)
              Positioned(
                top: 10,
                left: w * 0.35,
                right: w * 0.35,
                child: const _BatteryHUD(voltage: 12.6, percent: 0.85),
              ),

            // Tap outside to close menu
            if (_isMenuOpen)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _isMenuOpen = false),
                  child: Container(color: Colors.black54),
                ),
              ),

            // ===== TOP SYSTEM TRAY =====
            AnimatedPositioned(
              duration: const Duration(milliseconds: 400),
              curve: Curves.fastOutSlowIn,
              top: _isMenuOpen ? 0 : -h,
              left: 0,
              right: 0,
              child: _SystemTray(
                onEdit: () => setState(() {
                  hudEditMode = true;
                  _isMenuOpen = false;
                }),
                onClose: () => setState(() => _isMenuOpen = false),
                onSave: _saveLayout,
                onExitWithoutSaving: () {
                  _loadLayout();
                  setState(() {
                    hudEditMode = false;
                    _isMenuOpen = false;
                  });
                },
                onExit: () => setState(() {
                  hudEditMode = false;
                  _isMenuOpen = false;
                }),
                onRcData: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RCDataScreen(dataStream: _rcDataStreamController.stream),
                  ),
                ),
                onDataExport: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const DataExportScreen()),
                ),
              ),
            ),

            // ===== EDITOR BAR =====
            if (hudEditMode)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 60,
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    border: const Border(bottom: BorderSide(color: Colors.cyanAccent)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _HeaderBtn(
                        label: "DISCARD CHANGES",
                        color: Colors.redAccent,
                        onTap: () => setState(() => _showDiscardConfirm = true),
                      ),
                      const Text(
                        "LAYOUT EDITOR ACTIVE",
                        style: TextStyle(fontSize: 10, letterSpacing: 2, color: Colors.white38),
                      ),
                      _HeaderBtn(
                        label: "SAVE & LOCK",
                        color: Colors.cyanAccent,
                        onTap: _saveLayout,
                      ),
                    ],
                  ),
                ),
              ),

            // ===== DISCARD DIALOG =====
            if (_showDiscardConfirm)
              _ConfirmDialog(
                onCancel: () => setState(() => _showDiscardConfirm = false),
                onConfirm: () {
                  _loadLayout();
                  setState(() {
                    hudEditMode = false;
                    _showDiscardConfirm = false;
                  });
                },
              ),

            // ===== TOP HANDLE =====
            if (!hudEditMode && !_isMenuOpen)
              Positioned(
                top: 0,
                left: w * 0.45,
                right: w * 0.45,
                child: GestureDetector(
                  onTap: () => setState(() => _isMenuOpen = true),
                  child: Container(
                    height: 30,
                    decoration: const BoxDecoration(
                      color: Color(0xFF1A1A1A),
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(15)),
                    ),
                    child: const Icon(Icons.arrow_drop_down, color: Colors.cyanAccent, size: 20),
                  ),
                ),
              ),
          ],
        ),
      );
    }


    Widget _buildHudWidget(String id) {
    switch (id) {
      case "arcL": return _ArcSlider(enabled: powerOn && !hudEditMode, value: arcLeft, onChanged: (v) => setState(() => arcLeft = v));
      case "arcR": return _ArcSlider(enabled: powerOn && !hudEditMode, value: arcRight, onChanged: (v) => setState(() => arcRight = v));
      case "bt": return _ActionChip(label: BleManager().isReady ? "LINKED" : "BT UART", active: BleManager().isReady, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BluetoothPage())).then((_) => setState(() {})));
      case "power": return _PowerBtn(isOn: powerOn, onTap: () => setState(() => powerOn = !powerOn));
      case "settings": return IconButton(icon: const Icon(Icons.settings, size: 36, color: Colors.white24), onPressed: () => setState(() => _isMenuOpen = true));
      case "swLeft": return Row(mainAxisSize: MainAxisSize.min, children: [_DigitalSwitch(label: "SW1", options: 3, currentVal: sw1, enabled: powerOn, onToggle: (_) => setState(() { if (sw1 == 980) { sw1 = 1500; sw1Dir = 1; } else if (sw1 == 1500) { sw1 = (sw1Dir == 1) ? 2020 : 980; } else { sw1 = 1500; sw1Dir = -1; } })), const SizedBox(width: 15), _DigitalSwitch(label: "SW2", options: 2, currentVal: sw2, onToggle: (v) => setState(() => sw2 = v), enabled: powerOn)]);
      case "swRight": return Row(mainAxisSize: MainAxisSize.min, children: [_DigitalSwitch(label: "SW3", options: 2, currentVal: sw3, onToggle: (v) => setState(() => sw3 = v), enabled: powerOn), const SizedBox(width: 15), _DigitalSwitch(label: "SW4", options: 3, currentVal: sw4, enabled: powerOn, onToggle: (_) => setState(() { if (sw4 == 980) { sw4 = 1500; sw4Dir = 1; } else if (sw4 == 1500) { sw4 = (sw4Dir == 1) ? 2020 : 980; } else { sw4 = 1500; sw4Dir = -1; } }))]);
      case "btnA": return _RoundBtn(label: "A", enabled: powerOn, active: btnAValue == 2020, onTap: () => setState(() => btnAValue = (btnAValue == 980 ? 2020 : 980)));
      case "btnB": return _RoundBtn(label: "B", enabled: powerOn, active: btnBValue == 2020, onTap: () => setState(() => btnBValue = (btnBValue == 980 ? 2020 : 980)));
      case "joyLeft": return _Joystick(enabled: powerOn && !hudEditMode, onMove: (v) => setState(() => leftJoy = v));
      case "joyRight": return _Joystick(enabled: powerOn && !hudEditMode, onMove: (v) => setState(() => rightJoy = v));
      case "monitor": return _LiveMonitor(data: _getFormattedData());
      // New drone control buttons
      case "droneBattery": return _ActionChip(label: "DRONE BATTERY", active: false, onTap: () => {/* print("Drone Battery Pressed") */});
      case "flightMode": return _ActionChip(label: "FLIGHT MODE", active: false, onTap: () => {/* print("Flight Mode Pressed") */});
      case "takeoff": return _RoundBtn(label: "TAKEOFF", enabled: powerOn, active: false, onTap: () => {/* print("Takeoff Pressed") */});
      case "land": return _RoundBtn(label: "LAND", enabled: powerOn, active: false, onTap: () => {/* print("Land Pressed") */});
      case "rtl": return _RoundBtn(label: "RTL", enabled: powerOn, active: false, onTap: () => {/* print("RTL Pressed") */});
      case "hold": return _RoundBtn(label: "HOLD", enabled: powerOn, active: false, onTap: () => {/* print("Hold Pressed") */});
      case "track": return _RoundBtn(label: "TRACK", enabled: powerOn, active: false, onTap: () => {/* print("Track Pressed") */});
      default: return const SizedBox.shrink();
    }
  }
}

/* ============================================================
    CUSTOM COMPONENTS (Fitted for No Overflows)
   ============================================================ */

class _SystemTray extends StatelessWidget {
  final VoidCallback onEdit, onClose, onSave, onExitWithoutSaving, onExit, onRcData, onDataExport;
  const _SystemTray({super.key, required this.onEdit, required this.onClose, required this.onSave, required this.onExitWithoutSaving, required this.onExit, required this.onRcData, required this.onDataExport});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: Color(0xFF111111), borderRadius: BorderRadius.vertical(bottom: Radius.circular(40)), border: Border(bottom: BorderSide(color: Colors.cyanAccent, width: 2))),
      padding: const EdgeInsets.all(40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text("SYSTEM CONTROL", style: TextStyle(letterSpacing: 8, fontWeight: FontWeight.bold, color: Colors.cyanAccent)),
          const Divider(height: 50, color: Colors.white10),
          ListTile(
            leading: const Icon(Icons.layers_outlined, color: Colors.cyanAccent, size: 32),
            title: const Text("CUSTOM HUD EDITOR"),
            subtitle: const Text("Drag and pinch to customize your layout", style: TextStyle(fontSize: 10, color: Colors.white24)),
            onTap: onEdit,
          ),
          ListTile(
            leading: const Icon(Icons.data_usage, color: Colors.cyanAccent, size: 32),
            title: const Text("RC DATA"),
            subtitle: const Text("Live joystick and button data", style: TextStyle(fontSize: 10, color: Colors.white24)),
            onTap: onRcData,
          ),
          ListTile(
            leading: const Icon(Icons.upload_file, color: Colors.cyanAccent, size: 32),
            title: const Text("DATA EXPORT"),
            subtitle: const Text("Export joystick data via USB, WiFi, etc.", style: TextStyle(fontSize: 10, color: Colors.white24)),
            onTap: onDataExport,
          ),
          DropdownButton<String>(
            hint: const Text("Settings Options", style: TextStyle(color: Colors.white70)),
            onChanged: (String? newValue) {
              if (newValue == "Save") {
                onSave();
              } else if (newValue == "Exit Without Saving") {
                onExitWithoutSaving();
              } else if (newValue == "Exit") {
                onExit();
              }
            },
            items: <String>['Save', 'Exit Without Saving', 'Exit']
                .map<DropdownMenuItem<String>>((String value) {
              return DropdownMenuItem<String>(
                value: value,
                child: Text(value, style: const TextStyle(color: Colors.white)),
              );
            }).toList(),
          ),
          const Spacer(),
          ElevatedButton(onPressed: onClose, child: const Text("CLOSE PANEL")),
        ],
      ),
    );
  }
}

class _ConfirmDialog extends StatelessWidget {
  final VoidCallback onConfirm, onCancel;
  const _ConfirmDialog({super.key, required this.onConfirm, required this.onCancel});
  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Container(
        color: Colors.black87,
        child: Center(
          child: Container(
            width: 320, padding: const EdgeInsets.all(30),
            decoration: BoxDecoration(color: const Color(0xFF151515), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.redAccent)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("DISCARD CHANGES?", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                const SizedBox(height: 20),
                const Text("Are you sure? All unsaved positions will be lost.", textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.white54)),
                const SizedBox(height: 40),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  TextButton(onPressed: onCancel, child: const Text("CANCEL")),
                  ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red[900]), onPressed: onConfirm, child: const Text("EXIT")),
                ])
              ],
            ),
          ),
        ),
      ),
    );
  }
}



class HudWrapper extends StatefulWidget {
  final HudItem item; final double containerW, containerH; final bool editMode;
  final ValueChanged<HudItem> onChanged; final Widget child;
  const HudWrapper({super.key, required this.item, required this.containerW, required this.containerH, required this.editMode, required this.onChanged, required this.child});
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
          double nx = (widget.item.posPct.dx + d.focalPointDelta.dx / widget.containerW).clamp(0.0, 0.9);
          double ny = (widget.item.posPct.dy + d.focalPointDelta.dy / widget.containerH).clamp(0.0, 0.9);
          double ns = (_initScale * d.scale).clamp(0.5, 2.5);
          widget.onChanged(widget.item.copyWith(posPct: Offset(nx, ny), scale: ns));
        } : null,
        child: Transform.scale(
          scale: widget.item.scale,
          child: Container(
            decoration: BoxDecoration(border: widget.editMode ? Border.all(color: Colors.cyanAccent.withAlpha(127)) : null),
            child: FittedBox(child: IgnorePointer(ignoring: widget.editMode, child: widget.child)),
          ),
        ),
      ),
    );
  }
}

class _ArcSlider extends StatelessWidget {
  final bool enabled; final double value; final ValueChanged<double> onChanged;
  const _ArcSlider({super.key, required this.enabled, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(140, 70),
      painter: _ArcPainter(radius: 70, value: value),
      child: GestureDetector(
        onPanUpdate: enabled ? (d) => onChanged((d.localPosition.dx / 140).clamp(0.0, 1.0)) : null,
        child: Container(decoration: const BoxDecoration(color: Colors.transparent)),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  final double radius, value;
  _ArcPainter({required this.radius, required this.value});
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: Offset(size.width / 2, 0), radius: radius);
    canvas.drawArc(rect, 1.15, 0.85, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 6..color = Colors.white10..strokeCap = StrokeCap.round);
    canvas.drawArc(rect, 1.15, 0.85 * value, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = const Color(0xFF35F6A3).withAlpha(127)..strokeCap = StrokeCap.round);
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _Joystick extends StatefulWidget {
  final bool enabled; final ValueChanged<Offset> onMove;
  const _Joystick({super.key, required this.enabled, required this.onMove});
  @override State<_Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<_Joystick> {
  Offset pos = Offset.zero;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 170, height: 170,
      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(10), border: Border.all(color: Colors.white12, width: 2)),
      child: GestureDetector(
        onPanUpdate: widget.enabled ? (d) {
          setState(() {
            pos += d.delta;
            double absX = pos.dx.abs(), absY = pos.dy.abs(), maxComp = max(absX, absY);
            if (maxComp > 65) pos = pos / maxComp * 65;
            widget.onMove(Offset(pos.dx / 65, pos.dy / 65));
          });
        } : null,
        onPanEnd: (_) { setState(() => pos = Offset.zero); widget.onMove(Offset.zero); },
        child: Center(child: Transform.translate(offset: pos, child: Container(width: 75, height: 75, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(30), border: Border.all(color: Colors.white24, width: 2))))),
      ),
    );
  }
}

class _DigitalSwitch extends StatelessWidget {
  final String label; final int options, currentVal; final ValueChanged<int> onToggle; final bool enabled;
  const _DigitalSwitch({super.key, required this.label, required this.options, required this.currentVal, required this.onToggle, required this.enabled});
  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: const TextStyle(fontSize: 10, color: Colors.white24)),
      GestureDetector(
        onTap: enabled ? () => onToggle(currentVal) : null,
        child: Container(
          width: 48, height: 95, decoration: BoxDecoration(color: Colors.white.withAlpha(12), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
          child: Stack(alignment: Alignment.center, children: [
            Container(width: 3, height: 50, decoration: const BoxDecoration(color: Colors.black26)),
            AnimatedPositioned(duration: const Duration(milliseconds: 150), bottom: currentVal == 980 ? 10 : (options == 3 && currentVal == 1500 ? 34 : 56), child: Container(width: 32, height: 28, decoration: BoxDecoration(color: Colors.grey[850], borderRadius: BorderRadius.circular(4)))),
          ]),
        ),
      ),
    ]);
  }
}

class _RoundBtn extends StatelessWidget {
  final String label; final bool enabled, active; final VoidCallback onTap;
  const _RoundBtn({super.key, required this.label, required this.enabled, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(duration: const Duration(milliseconds: 150), width: 80, height: 80, decoration: BoxDecoration(shape: BoxShape.circle, color: active ? Colors.cyan.withAlpha(76) : Colors.white.withAlpha(12), border: Border.all(color: active ? Colors.cyanAccent : Colors.white12, width: 2)),
        child: Center(child: Text(label, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white70))),
      ),
    );
  }
}

class _PowerBtn extends StatelessWidget {
  final bool isOn; final VoidCallback onTap;
  const _PowerBtn({super.key, required this.isOn, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(onTap: onTap, child: AnimatedContainer(duration: const Duration(milliseconds: 200), padding: const EdgeInsets.all(12), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: isOn ? const Color(0xFF35F6A3) : Colors.white10, width: 3), boxShadow: isOn ? [BoxShadow(color: const Color(0xFF35F6A3), blurRadius: 40, spreadRadius: 2)] : []), child: Icon(Icons.power_settings_new, color: isOn ? const Color(0xFF35F6A3) : Colors.white12, size: 42)));
  }
}

class _LiveMonitor extends StatelessWidget {
  final String data;
  const _LiveMonitor({super.key, required this.data});
  @override
  Widget build(BuildContext context) {
    return Container(padding: const EdgeInsets.all(10), decoration: const BoxDecoration(color: Colors.black54), child: Text(data.trim(), style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: Colors.cyanAccent)));
  }
}

class _HeaderBtn extends StatelessWidget {
  final String label; final Color color; final VoidCallback onTap;
  const _HeaderBtn({super.key, required this.label, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return TextButton(onPressed: onTap, child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11)));
  }
}

class _BatteryHUD extends StatelessWidget {
  final double voltage, percent;
  const _BatteryHUD({super.key, required this.voltage, required this.percent});
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text("${voltage.toStringAsFixed(1)}V", style: const TextStyle(fontSize: 10, color: Colors.white54, fontWeight: FontWeight.bold)),
      const SizedBox(height: 4),
      Container(height: 5, width: 80, decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(3)), child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: percent, child: Container(decoration: BoxDecoration(color: const Color(0xFF35F6A3), borderRadius: BorderRadius.circular(3))))),
    ]);
  }
}

class _ActionChip extends StatelessWidget {
  final String label; final bool active; final VoidCallback onTap;
  const _ActionChip({super.key, required this.label, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return ActionChip(label: Text(label), onPressed: onTap, backgroundColor: active ? Colors.cyan.withAlpha(51) : Colors.white10);
  }
}

class BluetoothPage extends StatefulWidget {
  const BluetoothPage({super.key});
  @override State<BluetoothPage> createState() => _BluetoothPageState();
}

class _BluetoothPageState extends State<BluetoothPage> {
  final Map<DeviceIdentifier, ScanResult> _results = {};
  @override void initState() { super.initState(); _startScan(); }
  Future<void> _startScan() async {
    await [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.location].request();
    FlutterBluePlus.scanResults.listen((l) {
      for (var r in l) {
        if (r.device.platformName.isNotEmpty) {
          setState(() => _results[r.device.remoteId] = r);
        }
      }
    });
    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));
  }
  @override Widget build(BuildContext context) {
    final list = _results.values.toList();
    return Scaffold(
      appBar: AppBar(title: const Text("System Link"), backgroundColor: Colors.black),
      backgroundColor: Colors.black,
      body: ListView.builder(itemCount: list.length, itemBuilder: (c, i) => ListTile(title: Text(list[i].device.platformName), onTap: () async {
        await list[i].device.connect();
        if (!mounted) return;
        final srv = await list[i].device.discoverServices();
        BluetoothCharacteristic? wc;
        for (var s in srv) {
          for (var ch in s.characteristics) {
            if (ch.properties.write || ch.properties.writeWithoutResponse) {
              wc = ch;
            }
          }
        }
        if (wc != null && mounted) {
          BleManager().connectedDevice = list[i].device; 
          BleManager().writeChar = wc; 
          Navigator.pop(context); 
        }
      })),
    );
  }
}




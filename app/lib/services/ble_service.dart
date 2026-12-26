import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'ble_constants.dart';

/// Manages BLE connection and communication with the ESP32 Piano LED device
class BleService extends ChangeNotifier {
  // Connection state
  BluetoothDevice? _device;
  BluetoothConnectionState _connectionState = BluetoothConnectionState.disconnected;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  StreamSubscription<List<int>>? _statusSubscription;

  // Characteristics
  BluetoothCharacteristic? _songDataChar;
  BluetoothCharacteristic? _controlChar;
  BluetoothCharacteristic? _configChar;

  // Device state
  int _deviceStatus = BleConstants.statusIdle;
  int _countdownSeconds = 0;

  // Transfer state
  double _transferProgress = 0.0;
  bool _isTransferring = false;

  // Scanning
  bool _isScanning = false;
  List<ScanResult> _scanResults = [];

  // Getters
  bool get isConnected => _connectionState == BluetoothConnectionState.connected;
  BluetoothConnectionState get connectionState => _connectionState;
  int get deviceStatus => _deviceStatus;
  int get countdownSeconds => _countdownSeconds;
  double get transferProgress => _transferProgress;
  bool get isTransferring => _isTransferring;
  bool get isScanning => _isScanning;
  List<ScanResult> get scanResults => _scanResults;
  String? get deviceName => _device?.platformName;

  String get statusText {
    switch (_deviceStatus) {
      case BleConstants.statusIdle:
        return 'Idle';
      case BleConstants.statusReceiving:
        return 'Receiving data...';
      case BleConstants.statusReady:
        return 'Ready to play';
      case BleConstants.statusCountdown:
        return 'Starting in $_countdownSeconds...';
      case BleConstants.statusPlaying:
        return 'Playing';
      case BleConstants.statusPaused:
        return 'Paused';
      default:
        return 'Unknown';
    }
  }

  /// Start scanning for Piano LED devices
  Future<void> startScan() async {
    _isScanning = true;
    _scanResults = [];
    notifyListeners();

    FlutterBluePlus.scanResults.listen((results) {
      _scanResults = results.where((r) {
        return r.device.platformName.contains(BleConstants.deviceName) ||
            r.advertisementData.serviceUuids.contains(BleConstants.serviceUuid);
      }).toList();
      notifyListeners();
    });

    await FlutterBluePlus.startScan(
      timeout: const Duration(seconds: 10),
      androidScanMode: AndroidScanMode.lowLatency,
    );

    _isScanning = false;
    notifyListeners();
  }

  /// Stop scanning
  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    _isScanning = false;
    notifyListeners();
  }

  /// Connect to a specific device
  Future<bool> connect(BluetoothDevice device) async {
    try {
      _device = device;
      notifyListeners();

      await device.connect(timeout: const Duration(seconds: 10));

      // Listen for connection state changes
      _connectionSubscription = device.connectionState.listen((state) {
        _connectionState = state;
        if (state == BluetoothConnectionState.disconnected) {
          _cleanup();
        }
        notifyListeners();
      });

      _connectionState = BluetoothConnectionState.connected;

      // Request higher MTU for faster transfers
      await device.requestMtu(512);

      // Discover services and characteristics
      await _discoverServices();

      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('BLE Connect error: $e');
      _connectionState = BluetoothConnectionState.disconnected;
      notifyListeners();
      return false;
    }
  }

  /// Discover BLE services and cache characteristics
  Future<void> _discoverServices() async {
    if (_device == null) return;

    final services = await _device!.discoverServices();
    for (final service in services) {
      if (service.uuid == BleConstants.serviceUuid) {
        for (final char in service.characteristics) {
          if (char.uuid == BleConstants.songDataUuid) {
            _songDataChar = char;
          } else if (char.uuid == BleConstants.controlUuid) {
            _controlChar = char;
          } else if (char.uuid == BleConstants.statusUuid) {
            // Subscribe to status notifications
            await char.setNotifyValue(true);
            _statusSubscription = char.onValueReceived.listen(_onStatusUpdate);
          } else if (char.uuid == BleConstants.configUuid) {
            _configChar = char;
          }
        }
        break;
      }
    }
  }

  /// Handle status updates from ESP32
  void _onStatusUpdate(List<int> value) {
    if (value.isEmpty) return;
    _deviceStatus = value[0];

    if (_deviceStatus == BleConstants.statusCountdown && value.length > 1) {
      _countdownSeconds = value[1];
    }

    notifyListeners();
  }

  /// Send device configuration (num_leds, color1, color2, brightness, futureBrightness)
  Future<void> sendConfig({
    required int numLeds,
    int r1 = 255,
    int g1 = 183,
    int b1 = 77,
    int r2 = 66,
    int g2 = 165,
    int b2 = 245,
    int brightness = 128,
    int futureBrightness = 50,
  }) async {
    if (_configChar == null) return;
    await _configChar!.write([numLeds, r1, g1, b1, r2, g2, b2, brightness, futureBrightness]);
  }

  /// Send song data to ESP32 with chunking and progress reporting
  Future<bool> sendSongData(Uint8List songData) async {
    if (_songDataChar == null || _controlChar == null) return false;

    try {
      _isTransferring = true;
      _transferProgress = 0.0;
      notifyListeners();

      // Signal start of upload
      await _controlChar!.write([BleConstants.cmdStartUpload]);

      // Wait briefly for ESP32 to prepare
      await Future.delayed(const Duration(milliseconds: 200));

      // Calculate chunk size based on MTU, capped at 512 bytes (max BLE attribute length)
      final mtu = _device?.mtuNow ?? 23;
      final chunkSize = (mtu - 3).clamp(20, 512);

      int offset = 0;
      while (offset < songData.length) {
        final end = (offset + chunkSize < songData.length)
            ? offset + chunkSize
            : songData.length;
        final chunk = songData.sublist(offset, end);

        await _songDataChar!.write(chunk, withoutResponse: false);

        offset = end;
        _transferProgress = offset / songData.length;
        notifyListeners();
      }

      // Signal end of upload
      await _controlChar!.write([BleConstants.cmdEndUpload]);

      _isTransferring = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('BLE Transfer error: $e');
      _isTransferring = false;
      _transferProgress = 0.0;
      notifyListeners();
      return false;
    }
  }

  /// Send a control command
  Future<void> sendCommand(int command) async {
    if (_controlChar == null) return;
    await _controlChar!.write([command]);
  }

  /// Start playback
  Future<void> startPlayback() async {
    await sendCommand(BleConstants.cmdStart);
  }

  /// Pause playback
  Future<void> pausePlayback() async {
    await sendCommand(BleConstants.cmdPause);
  }

  /// Resume playback
  Future<void> resumePlayback() async {
    await sendCommand(BleConstants.cmdResume);
  }

  /// Stop playback
  Future<void> stopPlayback() async {
    await sendCommand(BleConstants.cmdStop);
  }

  /// Set playback speed
  Future<void> setSpeed(int speedCommand) async {
    await sendCommand(speedCommand);
  }

  /// Disconnect from device
  Future<void> disconnect() async {
    if (_device != null) {
      await _device!.disconnect();
    }
    _cleanup();
  }

  void _cleanup() {
    _connectionSubscription?.cancel();
    _statusSubscription?.cancel();
    _songDataChar = null;
    _controlChar = null;
    _configChar = null;
    _deviceStatus = BleConstants.statusIdle;
    _transferProgress = 0.0;
    _isTransferring = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    _statusSubscription?.cancel();
    super.dispose();
  }
}

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// BLE UUIDs and command constants for the Piano LED ESP32 device
class BleConstants {
  // Service UUID
  static final serviceUuid = Guid('4fafc201-1fb5-459e-8fcc-c5c9c331914b');

  // Characteristic UUIDs
  static final songDataUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a8');
  static final controlUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a9');
  static final statusUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26aa');
  static final configUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26ab');

  // Control commands
  static const int cmdStartUpload = 0x01;
  static const int cmdEndUpload = 0x02;
  static const int cmdStart = 0x03;
  static const int cmdPause = 0x04;
  static const int cmdResume = 0x05;
  static const int cmdStop = 0x06;

  // Speed commands
  static const int cmdSpeedQuarter = 0x10; // x0.25
  static const int cmdSpeedHalf = 0x11;    // x0.5
  static const int cmdSpeedNormal = 0x12;  // x1.0
  static const int cmdSpeedTenth = 0x13;   // x0.1

  // Status values
  static const int statusIdle = 0x00;
  static const int statusReceiving = 0x01;
  static const int statusReady = 0x02;
  static const int statusCountdown = 0x03;
  static const int statusPlaying = 0x04;
  static const int statusPaused = 0x05;

  // Device advertisement name
  static const String deviceName = 'PianoLED';
}

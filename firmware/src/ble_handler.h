#ifndef BLE_HANDLER_H
#define BLE_HANDLER_H

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include "led_controller.h"
#include "song_parser.h"

// UUIDs
#define SERVICE_UUID           "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CHARACTERISTIC_DATA    "beb5483e-36e1-4688-b7f5-ea07361b26a8"
#define CHARACTERISTIC_CTRL    "beb5483e-36e1-4688-b7f5-ea07361b26a9"
#define CHARACTERISTIC_STATUS  "beb5483e-36e1-4688-b7f5-ea07361b26aa"
#define CHARACTERISTIC_CONFIG  "beb5483e-36e1-4688-b7f5-ea07361b26ab"

#define MAX_SONG_SIZE (32 * 1024) // 32KB max song size

// App States
enum AppState {
    STATE_IDLE = 0,
    STATE_RECEIVING = 1,
    STATE_READY = 2,
    STATE_COUNTDOWN = 3,
    STATE_PLAYING = 4,
    STATE_PAUSED = 5
};

// Extern/global instances and state variables
extern LedController ledController;
extern SongParser songParser;

extern uint8_t appStatus;
extern uint8_t countdownSeconds;
extern float speedMultiplier;
extern uint8_t* songBuffer;
extern size_t songBufferLen;
extern bool deviceConnected;

extern BLECharacteristic* pStatusCharacteristic;

// Global helper to notify Flutter app of state updates
inline void notifyStatus() {
    if (pStatusCharacteristic != nullptr) {
        uint8_t statusPayload[2] = { appStatus, countdownSeconds };
        pStatusCharacteristic->setValue(statusPayload, (appStatus == STATE_COUNTDOWN) ? 2 : 1);
        pStatusCharacteristic->notify();
    }
}

class MyServerCallbacks : public BLEServerCallbacks {
    void onConnect(BLEServer* pServer) {
        deviceConnected = true;
        Serial.println("BLE Client connected");
    }

    void onDisconnect(BLEServer* pServer) {
        deviceConnected = false;
        Serial.println("BLE Client disconnected");
        // Clear status and reset state
        appStatus = STATE_IDLE;
        ledController.clearAll();
        // Restart advertising
        pServer->startAdvertising();
    }
};

class ConfigCallbacks : public BLECharacteristicCallbacks {
    void onWrite(BLECharacteristic* pCharacteristic) {
        std::string value = pCharacteristic->getValue();
        if (value.length() >= 8) {
            uint8_t numLeds = value[0];
            uint8_t r1 = value[1];
            uint8_t g1 = value[2];
            uint8_t b1 = value[3];
            uint8_t r2 = value[4];
            uint8_t g2 = value[5];
            uint8_t b2 = value[6];
            uint8_t brightness = value[7];
            uint8_t futureBrightness = 50;
            if (value.length() >= 9) {
                futureBrightness = value[8];
            }

            ledController.setNumLeds(numLeds);
            ledController.setColors(r1, g1, b1, r2, g2, b2);
            ledController.setBrightness(brightness);
            ledController.setFutureBrightness(futureBrightness);
            
            Serial.printf("Config: LEDs=%d, Color1=(%d,%d,%d), Color2=(%d,%d,%d), Brightness=%d, FutureBrightness=%d\n", 
                          numLeds, r1, g1, b1, r2, g2, b2, brightness, futureBrightness);
        } else if (value.length() >= 5) {
            uint8_t numLeds = value[0];
            uint8_t r = value[1];
            uint8_t g = value[2];
            uint8_t b = value[3];
            uint8_t brightness = value[4];

            ledController.setNumLeds(numLeds);
            ledController.setColor(r, g, b);
            ledController.setBrightness(brightness);
            
            Serial.printf("Config (legacy): LEDs=%d, Color=(%d,%d,%d), Brightness=%d\n", numLeds, r, g, b, brightness);
        }
    }
};

class ControlCallbacks : public BLECharacteristicCallbacks {
    void onWrite(BLECharacteristic* pCharacteristic) {
        std::string value = pCharacteristic->getValue();
        if (value.length() >= 1) {
            uint8_t cmd = value[0];
            Serial.printf("Control CMD: 0x%02X\n", cmd);

            switch (cmd) {
                case 0x01: // Start upload
                    appStatus = STATE_RECEIVING;
                    songBufferLen = 0;
                    ledController.clearAll();
                    notifyStatus();
                    break;
                case 0x02: // End upload
                    appStatus = STATE_READY;
                    songParser.loadSong(songBuffer, songBufferLen);
                    ledController.clearAll();
                    notifyStatus();
                    break;
                case 0x03: // Start playback
                    if (appStatus == STATE_READY || appStatus == STATE_IDLE) {
                        appStatus = STATE_COUNTDOWN;
                        countdownSeconds = 3;
                        notifyStatus();
                    }
                    break;
                case 0x04: // Pause
                    if (appStatus == STATE_PLAYING) {
                        appStatus = STATE_PAUSED;
                        notifyStatus();
                    }
                    break;
                case 0x05: // Resume
                    if (appStatus == STATE_PAUSED) {
                        appStatus = STATE_PLAYING;
                        notifyStatus();
                    }
                    break;
                case 0x06: // Stop
                    appStatus = STATE_IDLE;
                    ledController.clearAll();
                    songParser.reset();
                    notifyStatus();
                    break;
                case 0x10: // Speed 0.25
                    speedMultiplier = 0.25f;
                    Serial.println("Speed set to x0.25");
                    break;
                case 0x11: // Speed 0.5
                    speedMultiplier = 0.5f;
                    Serial.println("Speed set to x0.5");
                    break;
                case 0x12: // Speed 1.0
                    speedMultiplier = 1.0f;
                    Serial.println("Speed set to x1.0");
                    break;
                case 0x13: // Speed 0.1
                    speedMultiplier = 0.10f;
                    Serial.println("Speed set to x0.1");
                    break;
            }
        }
    }
};

class DataCallbacks : public BLECharacteristicCallbacks {
    void onWrite(BLECharacteristic* pCharacteristic) {
        std::string value = pCharacteristic->getValue();
        size_t len = value.length();

        if (appStatus == STATE_RECEIVING) {
            if (songBufferLen + len <= MAX_SONG_SIZE) {
                memcpy(songBuffer + songBufferLen, value.data(), len);
                songBufferLen += len;
            } else {
                Serial.println("Buffer Overflow! Song data too large.");
            }
        }
    }
};

inline void initBLE() {
    BLEDevice::init("PianoLED");
    
    // Create BLE Server
    BLEServer* pServer = BLEDevice::createServer();
    pServer->setCallbacks(new MyServerCallbacks());

    // Create Service
    BLEService* pService = pServer->createService(SERVICE_UUID);

    // Create Characteristics
    BLECharacteristic* pDataCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_DATA,
        BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_WRITE_NR
    );
    pDataCharacteristic->setCallbacks(new DataCallbacks());

    BLECharacteristic* pControlCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_CTRL,
        BLECharacteristic::PROPERTY_WRITE
    );
    pControlCharacteristic->setCallbacks(new ControlCallbacks());

    pStatusCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_STATUS,
        BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY
    );
    pStatusCharacteristic->addDescriptor(new BLE2902());

    BLECharacteristic* pConfigCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_CONFIG,
        BLECharacteristic::PROPERTY_WRITE
    );
    pConfigCharacteristic->setCallbacks(new ConfigCallbacks());

    // Start service
    pService->start();

    // Start advertising
    BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();
    pAdvertising->addServiceUUID(SERVICE_UUID);
    pAdvertising->setScanResponse(true);
    pAdvertising->setMinPreferred(0x06);  // helper for iOS connection issue
    pAdvertising->setMinPreferred(0x12);
    BLEDevice::startAdvertising();

    Serial.println("BLE Server initialized and advertising...");
}

#endif // BLE_HANDLER_H

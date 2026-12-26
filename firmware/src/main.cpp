#include <Arduino.h>
#include "led_controller.h"
#include "song_parser.h"
#include "ble_handler.h"

// Define global variables
LedController ledController;
SongParser songParser;

// Debug LED on GPIO 16
CRGB debugLed[1];

void updateDebugLed() {
    static unsigned long lastBlinkTime = 0;
    static bool ledOn = false;
    static uint8_t lastStatus = STATE_IDLE;
    static bool lastConnected = false;
    unsigned long now = millis();

    // Trigger immediate update if state or connection changes
    if (appStatus != lastStatus || deviceConnected != lastConnected) {
        lastStatus = appStatus;
        lastConnected = deviceConnected;
        ledOn = true;
        lastBlinkTime = now;
        
        // Initial color for the new state
        if (!deviceConnected) {
            debugLed[0] = CRGB::Red;
        } else {
            switch (appStatus) {
                case STATE_RECEIVING: debugLed[0] = CRGB::Blue; break;
                case STATE_READY:     debugLed[0] = CRGB::Green; break;
                case STATE_COUNTDOWN: debugLed[0] = CRGB::Yellow; break;
                case STATE_PLAYING:   debugLed[0] = CRGB::Teal; break;
                case STATE_PAUSED:    debugLed[0] = CRGB(255, 100, 0); break;
                case STATE_IDLE:
                default:              debugLed[0] = CRGB::Green; break;
            }
        }
        FastLED.show();
        return;
    }

    // If disconnected, default to blinking Red regardless of status
    if (!deviceConnected) {
        if (now - lastBlinkTime >= 500) {
            lastBlinkTime = now;
            ledOn = !ledOn;
            debugLed[0] = ledOn ? CRGB::Red : CRGB::Black;
            FastLED.show();
        }
        return;
    }

    // Connected diagnostics states
    switch (appStatus) {
        case STATE_RECEIVING: {
            // Fast blink Blue (Song uploading)
            if (now - lastBlinkTime >= 100) {
                lastBlinkTime = now;
                ledOn = !ledOn;
                debugLed[0] = ledOn ? CRGB::Blue : CRGB::Black;
                FastLED.show();
            }
            break;
        }
        
        case STATE_COUNTDOWN: {
            // Rapid blink Yellow (Countdown warning)
            if (now - lastBlinkTime >= 150) {
                lastBlinkTime = now;
                ledOn = !ledOn;
                debugLed[0] = ledOn ? CRGB::Yellow : CRGB::Black;
                FastLED.show();
            }
            break;
        }
        
        case STATE_PAUSED: {
            // Breathing Orange (Paused playback) at 50 FPS
            static unsigned long lastUpdate = 0;
            if (now - lastUpdate >= 20) {
                lastUpdate = now;
                float intensity = (sin(now / 200.0) + 1.0) / 2.0;
                debugLed[0] = CRGB(255 * intensity, 100 * intensity, 0);
                FastLED.show();
            }
            break;
        }
        
        case STATE_PLAYING: {
            // Solid Teal (Playing song)
            if (debugLed[0] != CRGB::Teal) {
                debugLed[0] = CRGB::Teal;
                FastLED.show();
            }
            break;
        }
        
        case STATE_READY: {
            // Solid Green (Song loaded and ready)
            if (debugLed[0] != CRGB::Green) {
                debugLed[0] = CRGB::Green;
                FastLED.show();
            }
            break;
        }
        
        case STATE_IDLE:
        default: {
            // Standard connected blinking Green
            if (now - lastBlinkTime >= 500) {
                lastBlinkTime = now;
                ledOn = !ledOn;
                debugLed[0] = ledOn ? CRGB::Green : CRGB::Black;
                FastLED.show();
            }
            break;
        }
    }
}

uint8_t appStatus = STATE_IDLE;
uint8_t countdownSeconds = 3;
float speedMultiplier = 1.0f;
uint8_t* songBuffer = nullptr;
size_t songBufferLen = 0;
bool deviceConnected = false;

BLECharacteristic* pStatusCharacteristic = nullptr;

void setup() {
    Serial.begin(115200);
    Serial.println("Starting Piano LED System...");

    // Allocate memory for song buffer on heap
    songBuffer = (uint8_t*)malloc(MAX_SONG_SIZE);
    if (songBuffer == nullptr) {
        Serial.println("FATAL ERROR: Failed to allocate song buffer!");
        while (1) { delay(1000); }
    }

    // Initialize LED Controller with 36 leds (3 octaves) initially
    ledController.init(36);

    // Initialize Debug LED on IO16
    FastLED.addLeds<WS2812B, 16, GRB>(debugLed, 1);
    debugLed[0] = CRGB::Black;
    FastLED.show();

    // Initialize BLE Server
    initBLE();
}

void loop() {
    // Update debug LED state
    updateDebugLed();

    static uint8_t lastStatus = STATE_IDLE;
    static unsigned long stateStartTime = 0;
    static unsigned long lastFrameTime = 0;
    static unsigned long targetDelay = 0;

    // Detect state changes for timing
    if (appStatus != lastStatus) {
        lastStatus = appStatus;
        stateStartTime = millis();
        
        if (appStatus == STATE_COUNTDOWN) {
            countdownSeconds = 4; // Trigger immediate notification of 3
        } else if (appStatus == STATE_PLAYING) {
            lastFrameTime = millis();
            targetDelay = 0; // Play first frame immediately
        } else if (appStatus == STATE_IDLE || appStatus == STATE_READY) {
            ledController.clearAll();
        }
    }

    // State machine
    switch (appStatus) {
        case STATE_RECEIVING: {
            // Play blink animation to show download progress
            static unsigned long lastBlinkTime = 0;
            if (millis() - lastBlinkTime >= 50) {
                lastBlinkTime = millis();
                ledController.blinkEffect();
            }
            break;
        }

        case STATE_COUNTDOWN: {
            unsigned long elapsed = millis() - stateStartTime;
            if (elapsed >= 3000) {
                appStatus = STATE_PLAYING;
                songParser.reset();
                notifyStatus();
            } else {
                uint8_t currentSec = 3 - (elapsed / 1000);
                if (currentSec != countdownSeconds) {
                    countdownSeconds = currentSec;
                    ledController.countdownEffect(countdownSeconds);
                    notifyStatus();
                }
            }
            break;
        }

        case STATE_PLAYING: {
            if (millis() - lastFrameTime >= targetDelay) {
                if (songParser.isFinished()) {
                    appStatus = STATE_IDLE;
                    ledController.clearAll();
                    notifyStatus();
                    Serial.println("Song playback finished.");
                } else {
                    uint8_t activeLeds[MAX_LEDS];
                    uint8_t count = 0;
                    uint16_t rawDelay = songParser.getNextFrame(activeLeds, count);
                    
                    uint8_t futureLeds[MAX_LEDS];
                    uint8_t futureCount = 0;
                    songParser.peekNextFrame(futureLeds, futureCount);
                    
                    ledController.showNotes(activeLeds, count, futureLeds, futureCount);
                    
                    lastFrameTime = millis();
                    targetDelay = (unsigned long)(rawDelay / speedMultiplier);
                    
                    Serial.printf("Frame: delay=%d ms (scaled=%d ms), active notes=%d, future notes=%d\n", 
                                  rawDelay, (int)targetDelay, count, futureCount);
                }
            }
            break;
        }

        case STATE_PAUSED:
            // Maintain notes on keyboard but do not proceed with timing
            break;

        case STATE_IDLE:
        case STATE_READY:
        default:
            // Just idle
            break;
    }

    // Yield to let ESP32 handle background tasks
    delay(1);
}

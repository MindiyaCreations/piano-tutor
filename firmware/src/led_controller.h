#ifndef LED_CONTROLLER_H
#define LED_CONTROLLER_H

#include <FastLED.h>

#define DATA_PIN 4
#define MAX_LEDS 84

class LedController {
private:
    CRGB leds[MAX_LEDS];
    uint16_t _numLeds = 36; // Default to 3 octaves = 36 leds
    CRGB _color1 = CRGB(255, 183, 77); // AppTheme.accent (Amber) default
    CRGB _color2 = CRGB(66, 165, 245); // AppTheme.primary (Blue) default
    uint8_t _brightness = 100;
    uint8_t _futureBrightness = 50; // default 50%
    
    // Note triggering and color state tracking
    bool _lastActiveNotes[MAX_LEDS] = {false}; // Tracks active notes in the last non-empty frame
    uint8_t _noteColors[MAX_LEDS] = {0}; // 0 = color1, 1 = color2

public:
    LedController() {}

    void init(uint16_t numLeds = 36) {
        _numLeds = (numLeds > MAX_LEDS) ? MAX_LEDS : numLeds;
        FastLED.addLeds<WS2812B, DATA_PIN, GRB>(leds, MAX_LEDS);
        FastLED.setBrightness(_brightness);
        clearAll();
    }

    void setNumLeds(uint16_t numLeds) {
        _numLeds = (numLeds > MAX_LEDS) ? MAX_LEDS : numLeds;
        clearAll();
    }

    void setColor(uint8_t r, uint8_t g, uint8_t b) {
        _color1 = CRGB(r, g, b);
        _color2 = CRGB(r, g, b);
    }

    void setColors(uint8_t r1, uint8_t g1, uint8_t b1, uint8_t r2, uint8_t g2, uint8_t b2) {
        _color1 = CRGB(r1, g1, b1);
        _color2 = CRGB(r2, g2, b2);
    }

    void setBrightness(uint8_t brightness) {
        _brightness = brightness;
        FastLED.setBrightness(_brightness);
        FastLED.show();
    }

    void setFutureBrightness(uint8_t futureBrightness) {
        _futureBrightness = futureBrightness;
    }

    void clearAll() {
        memset(leds, 0, sizeof(leds));
        memset(_noteColors, 0, sizeof(_noteColors));
        memset(_lastActiveNotes, 0, sizeof(_lastActiveNotes));
        FastLED.show();
    }

    void showNotes(const uint8_t* ledIds, uint8_t count, const uint8_t* futureLedIds = nullptr, uint8_t futureCount = 0) {
        bool currentActive[MAX_LEDS] = {false};
        for (uint8_t i = 0; i < count; i++) {
            uint8_t id = ledIds[i];
            if (id < _numLeds) {
                currentActive[id] = true;
            }
        }

        // Update toggling and resetting note color states (only for active frames)
        if (count > 0) {
            for (uint16_t id = 0; id < _numLeds; id++) {
                if (currentActive[id]) {
                    if (_lastActiveNotes[id]) {
                        // Note is played right afterwards (consecutively active) -> toggle color index
                        _noteColors[id] = 1 - _noteColors[id];
                    } else {
                        // Note was off, or another note played in between -> reset to color 1 (0)
                        _noteColors[id] = 0;
                    }
                } else {
                    // Note is off -> reset to color 1 (0)
                    _noteColors[id] = 0;
                }
            }
        }
        
        // Clear all first
        memset(leds, 0, sizeof(leds));

        // 1. Light up future notes at custom future brightness
        if (futureLedIds != nullptr) {
            for (uint8_t i = 0; i < futureCount; i++) {
                uint8_t id = futureLedIds[i];
                if (id < _numLeds && !currentActive[id]) {
                    CRGB futureColor = _color1;
                    uint16_t scaleVal = ((uint16_t)_futureBrightness * 255) / 100;
                    futureColor.nscale8(scaleVal);
                    leds[id] = futureColor;
                }
            }
        }

        // 2. Light up active notes with their correct current color (100% brightness)
        for (uint8_t i = 0; i < count; i++) {
            uint8_t id = ledIds[i];
            if (id < _numLeds) {
                leds[id] = (_noteColors[id] == 0) ? _color1 : _color2;
            }
        }
        
        // Save current active state as last active notes (only for active frames to preserve state during rests)
        if (count > 0) {
            memcpy(_lastActiveNotes, currentActive, sizeof(_lastActiveNotes));
        }
        
        FastLED.show();
    }

    // Effect shown during data receiving: scrolling single LED
    void blinkEffect() {
        static uint16_t pos = 0;
        memset(leds, 0, sizeof(leds));
        
        // Alternate color of the lead scrolling LED
        CRGB currentBlinkCol = (pos % 2 == 0) ? _color1 : _color2;
        
        leds[pos] = currentBlinkCol;
        // Fade trailing LEDs
        int prev = (pos == 0) ? _numLeds - 1 : pos - 1;
        CRGB prevBlinkCol = (prev % 2 == 0) ? _color1 : _color2;
        leds[prev] = prevBlinkCol;
        leds[prev].nscale8(128); // 50% brightness
        
        pos = (pos + 1) % _numLeds;
        FastLED.show();
    }

    // Effect for 3-2-1 countdown
    void countdownEffect(uint8_t secondsRemaining) {
        memset(leds, 0, sizeof(leds));
        // Light up sections of the keyboard based on remaining seconds
        if (secondsRemaining == 3) {
            // Flash red on first 1/3 leds
            for (uint16_t i = 0; i < _numLeds / 3; i++) leds[i] = CRGB::Red;
        } else if (secondsRemaining == 2) {
            // Flash yellow on middle 1/3 leds
            for (uint16_t i = _numLeds / 3; i < (2 * _numLeds) / 3; i++) leds[i] = CRGB::Yellow;
        } else if (secondsRemaining == 1) {
            // Flash green on last 1/3 leds
            for (uint16_t i = (2 * _numLeds) / 3; i < _numLeds; i++) leds[i] = CRGB::Green;
        }
        FastLED.show();
    }
};

#endif // LED_CONTROLLER_H

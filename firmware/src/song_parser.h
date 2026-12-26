#ifndef SONG_PARSER_H
#define SONG_PARSER_H

#include <Arduino.h>

class SongParser {
private:
    const uint8_t* _data = nullptr;
    size_t _len = 0;
    size_t _cursor = 0;
    bool _finished = false;

public:
    SongParser() {}

    void loadSong(const uint8_t* data, size_t len) {
        _data = data;
        _len = len;
        reset();
    }

    void reset() {
        _cursor = 0;
        _finished = (_data == nullptr || _len < 3);
    }

    bool isFinished() const {
        return _finished;
    }

    // Decodes the next frame.
    // Returns time delta in milliseconds.
    // Writes active LED IDs to led_ids array, and sets count.
    uint16_t getNextFrame(uint8_t* led_ids, uint8_t& count) {
        count = 0;
        if (_finished || _cursor + 2 >= _len) {
            _finished = true;
            return 0;
        }

        // Read time delta (big-endian uint16)
        uint16_t delta = (_data[_cursor] << 8) | _data[_cursor + 1];
        _cursor += 2;

        // Check for end-of-song marker (0xFF 0xFF 0xFF)
        if (delta == 0xFFFF && _cursor < _len && _data[_cursor] == 0xFF) {
            _finished = true;
            _cursor++; // Consume the final 0xFF
            return 0;
        }

        // Read note bytes until bit 7 is set
        while (_cursor < _len) {
            uint8_t b = _data[_cursor++];
            uint8_t led_id = b & 0x7F;

            // 126 is the rest note; ignore it for lighting up LEDs
            if (led_id != 126) {
                led_ids[count++] = led_id;
            }

            if (b & 0x80) {
                break; // Last note in frame
            }
        }

        return delta;
    }

    // Peeks at the next frame without advancing the main cursor.
    // Writes future note IDs to led_ids array, sets count, and returns time delta.
    uint16_t peekNextFrame(uint8_t* led_ids, uint8_t& count) {
        count = 0;
        if (_finished || _cursor + 2 >= _len) {
            return 0;
        }

        size_t tempCursor = _cursor;

        // Read time delta (big-endian uint16)
        uint16_t delta = (_data[tempCursor] << 8) | _data[tempCursor + 1];
        tempCursor += 2;

        // Check for end-of-song marker (0xFF 0xFF 0xFF)
        if (delta == 0xFFFF && tempCursor < _len && _data[tempCursor] == 0xFF) {
            return 0;
        }

        // Read note bytes until bit 7 is set
        while (tempCursor < _len) {
            uint8_t b = _data[tempCursor++];
            uint8_t led_id = b & 0x7F;

            // 126 is the rest note; ignore it
            if (led_id != 126) {
                led_ids[count++] = led_id;
            }

            if (b & 0x80) {
                break; // Last note in frame
            }
        }

        return delta;
    }
};

#endif // SONG_PARSER_H

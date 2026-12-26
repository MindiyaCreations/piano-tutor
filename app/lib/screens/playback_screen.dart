import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:provider/provider.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../theme/app_theme.dart';
import '../models/song.dart';
import '../models/device_config.dart';
import '../services/ble_service.dart';
import '../services/song_converter.dart';
import '../services/ble_constants.dart';

class PlaybackScreen extends StatefulWidget {
  final Song song;
  final DeviceConfig config;

  const PlaybackScreen({
    super.key,
    required this.song,
    required this.config,
  });

  @override
  State<PlaybackScreen> createState() => _PlaybackScreenState();
}

class _PlaybackScreenState extends State<PlaybackScreen>
    with TickerProviderStateMixin {
  // Playback state
  PlaybackState _state = PlaybackState.ready;
  int _countdownValue = 3;
  Timer? _playbackTimer;
  late bool _metronomeEnabled;
  Timer? _metronomeTimer;
  AudioPlayer? _audioPlayer;

  // Song data
  late List<SongFrame> _frames;
  int _currentFrameIndex = 0;
  List<int> _currentNotes = [];
  List<int> _nextNotes = [];
  PlaybackSpeed _speed = PlaybackSpeed.normal;

  // Note color index tracking
  final Map<int, int> _noteColors = {}; // noteId -> colorIndex (0 or 1)
  final Set<int> _prevActiveNotes = {};

  // Elapsed time tracking
  int _elapsedMs = 0;

  // Animations
  late AnimationController _countdownAnimController;
  late AnimationController _noteAnimController;
  late Animation<double> _countdownScale;

  @override
  void initState() {
    super.initState();
    _metronomeEnabled = widget.config.metronomeEnabled;
    _initAudio();
    // Lock preferred orientations to landscape for horizontal visualizer
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    // Parse the remapped song bytes so timing and note IDs match what's sent to the ESP32
    final remappedBytes = SongConverter.remapSongData(widget.song, widget.config);
    _frames = Song.parseBinary(remappedBytes);

    _countdownAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _countdownScale = Tween<double>(begin: 2.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _countdownAnimController,
        curve: Curves.elasticOut,
      ),
    );

    _noteAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    // Listen to BleService status updates to sync playback and countdown
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<BleService>().addListener(_onBleStatusChange);
      }
    });
  }

  @override
  void dispose() {
    // Restore orientation settings
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    try {
      context.read<BleService>().removeListener(_onBleStatusChange);
    } catch (_) {}
    _playbackTimer?.cancel();
    _stopMetronome();
    _audioPlayer?.dispose();
    _countdownAnimController.dispose();
    _noteAnimController.dispose();
    super.dispose();
  }

  void _onBleStatusChange() {
    final ble = context.read<BleService>();
    if (!mounted) return;

    if (ble.connectionState == BluetoothConnectionState.disconnected) {
      _stop();
      return;
    }

    switch (ble.deviceStatus) {
      case BleConstants.statusCountdown:
        if (_state != PlaybackState.countdown) {
          setState(() {
            _state = PlaybackState.countdown;
          });
        }
        if (_countdownValue != ble.countdownSeconds) {
          setState(() {
            _countdownValue = ble.countdownSeconds;
          });
          _countdownAnimController.forward(from: 0);
        }
        break;
      case BleConstants.statusPlaying:
        if (_state == PlaybackState.ready || _state == PlaybackState.countdown) {
          _startPlaying();
        } else if (_state == PlaybackState.paused) {
          _resumeLocal();
        }
        break;
      case BleConstants.statusPaused:
        if (_state != PlaybackState.paused) {
          _pauseLocal();
        }
        break;
      case BleConstants.statusIdle:
        if (_state == PlaybackState.playing || _state == PlaybackState.paused) {
          _onSongEnd();
        }
        break;
    }
  }

  void _startCountdown() async {
    final ble = context.read<BleService>();
    
    // First, sync speed multiplier
    await ble.setSpeed(_speed.bleCommand);
    // Then start physical playback on ESP32
    await ble.startPlayback();

    setState(() {
      _state = PlaybackState.countdown;
      _countdownValue = 3;
    });

    _countdownAnimController.forward(from: 0);
  }

  void _startPlaying() {
    setState(() {
      _state = PlaybackState.playing;
      _currentFrameIndex = 0;
      _elapsedMs = 0;
      _noteColors.clear();
      _prevActiveNotes.clear();
    });
    _scheduleNextFrame();
    _startMetronome();
  }

  void _scheduleNextFrame() {
    if (_currentFrameIndex >= _frames.length) {
      _onSongEnd();
      return;
    }

    final frame = _frames[_currentFrameIndex];

    // Calculate scaled time delta
    final scaledDelay = (frame.timeDeltaMs / _speed.multiplier).round();

    // Update current notes display
    setState(() {
      _currentNotes = frame.ledIds;
      
      // Update color toggle tracking, ignoring empty frames (rests)
      if (_currentNotes.isNotEmpty) {
        final currentActive = _currentNotes.toSet();
        final notesToUpdate = currentActive.union(_prevActiveNotes);
        for (final noteId in notesToUpdate) {
          if (currentActive.contains(noteId)) {
            if (_prevActiveNotes.contains(noteId)) {
              // Note is consecutively active (played right afterwards) -> toggle color index
              _noteColors[noteId] = 1 - (_noteColors[noteId] ?? 0);
            } else {
              // Note was off, or another note played in between -> reset to color 1 (0)
              _noteColors[noteId] = 0;
            }
          } else {
            // Note is off -> reset to color 1 (0)
            _noteColors[noteId] = 0;
          }
        }
        _prevActiveNotes.clear();
        _prevActiveNotes.addAll(currentActive);
      }

      if (_currentFrameIndex + 1 < _frames.length) {
        _nextNotes = _frames[_currentFrameIndex + 1].ledIds;
      } else {
        _nextNotes = [];
      }
    });

    _noteAnimController.forward(from: 0);

    _playbackTimer = Timer(Duration(milliseconds: scaledDelay), () {
      if (_state == PlaybackState.playing) {
        setState(() {
          _elapsedMs += scaledDelay;
          _currentFrameIndex++;
        });
        _scheduleNextFrame();
      }
    });
  }

  void _pause() async {
    final ble = context.read<BleService>();
    await ble.pausePlayback();
    _pauseLocal();
  }

  void _pauseLocal() {
    _playbackTimer?.cancel();
    setState(() => _state = PlaybackState.paused);
    _stopMetronome();
  }

  void _resume() async {
    final ble = context.read<BleService>();
    await ble.resumePlayback();
    _resumeLocal();
  }

  void _resumeLocal() {
    setState(() => _state = PlaybackState.playing);
    _scheduleNextFrame();
    _startMetronome();
  }

  void _stop() async {
    final ble = context.read<BleService>();
    await ble.stopPlayback();
    _playbackTimer?.cancel();
    _stopMetronome();

    // Navigate back to home
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void _onSongEnd() {
    _playbackTimer?.cancel();
    setState(() => _state = PlaybackState.finished);
    _stopMetronome();
  }

  void _changeSpeed(PlaybackSpeed speed) async {
    final ble = context.read<BleService>();
    await ble.setSpeed(speed.bleCommand);
    setState(() => _speed = speed);
    if (_state == PlaybackState.playing && _metronomeEnabled) {
      _startMetronome();
    }
  }

  String _formatTime(int ms) {
    final seconds = ms ~/ 1000;
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '$minutes:${secs.toString().padLeft(2, '0')}';
  }

  // Convert led_id to note name for display
  String _ledIdToNoteName(int ledId) {
    const noteNames = [
      'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
    ];
    final absoluteId = ledId; // These are already in the song's coordinate space
    final octave = absoluteId ~/ 12;
    final note = absoluteId % 12;
    return '${noteNames[note]}${octave + 1}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Top bar: Song Info and Close Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.song.name,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.song.artist,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppTheme.textDim,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (_state == PlaybackState.ready || _state == PlaybackState.finished)
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              // 2. Progress timeline
              if (_state != PlaybackState.countdown && _state != PlaybackState.finished) ...[
                _buildProgressBar(),
                const SizedBox(height: 10),
              ],

              // 3. Main Area (Expanded)
              Expanded(
                child: Center(
                  child: _state == PlaybackState.countdown
                      ? _buildCountdown()
                      : _state == PlaybackState.finished
                          ? _buildFinished()
                          : _buildPlayingVisualization(),
                ),
              ),

              // 4. Bottom Controls and Speed (only if not countdown & not finished)
              if (_state != PlaybackState.countdown && _state != PlaybackState.finished) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Playback buttons on the left
                    _buildCompactControls(),
                    
                    // Speed multiplier on the right
                    _buildCompactSpeedSelector(),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressBar() {
    final progress = _frames.isEmpty
        ? 0.0
        : _currentFrameIndex / _frames.length;

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 4,
            backgroundColor: AppTheme.surfaceLight,
            valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accent),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _formatTime(_elapsedMs),
              style: const TextStyle(color: AppTheme.textDim, fontSize: 11),
            ),
            Text(
              widget.song.formattedDuration,
              style: const TextStyle(color: AppTheme.textDim, fontSize: 11),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompactControls() {
    if (_state == PlaybackState.ready) {
      return SizedBox(
        width: 180,
        height: 46,
        child: ElevatedButton(
          onPressed: _startCountdown,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.accent,
            foregroundColor: AppTheme.background,
            elevation: 0,
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Start', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Stop button
        _buildCompactControlButton(
          icon: Icons.stop_rounded,
          onTap: _stop,
          color: AppTheme.error,
        ),
        const SizedBox(width: 12),
        // Play/Pause button
        _buildCompactControlButton(
          icon: _state == PlaybackState.paused
              ? Icons.play_arrow_rounded
              : Icons.pause_rounded,
          onTap: _state == PlaybackState.paused ? _resume : _pause,
          color: AppTheme.accent,
          isLarge: true,
        ),
        const SizedBox(width: 12),
        // Metronome button
        _buildCompactControlButton(
          icon: _metronomeEnabled
              ? Icons.music_note_rounded
              : Icons.music_off_rounded,
          onTap: _toggleMetronome,
          color: _metronomeEnabled ? AppTheme.accent : AppTheme.textDim,
        ),
      ],
    );
  }

  Widget _buildCompactControlButton({
    required IconData icon,
    required VoidCallback onTap,
    required Color color,
    bool isLarge = false,
  }) {
    final size = isLarge ? 42.0 : 36.0;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: isLarge ? 1.0 : 0.15),
          border: Border.all(
            color: color.withValues(alpha: 0.5),
            width: 1.0,
          ),
        ),
        child: Icon(
          icon,
          color: isLarge ? AppTheme.background : color,
          size: isLarge ? 22 : 18,
        ),
      ),
    );
  }

  Widget _buildCompactSpeedSelector() {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: AppTheme.glassDecoration(borderRadius: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: PlaybackSpeed.values.map((speed) {
          final isSelected = speed == _speed;
          return GestureDetector(
            onTap: () => _changeSpeed(speed),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? AppTheme.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                speed.label,
                style: TextStyle(
                  color: isSelected ? AppTheme.background : AppTheme.textSecondary,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 11,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCountdown() {
    return Center(
      child: AnimatedBuilder(
        animation: _countdownScale,
        builder: (context, child) {
          return Transform.scale(
            scale: _countdownScale.value,
            child: child,
          );
        },
        child: Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                AppTheme.accent.withValues(alpha: 0.3),
                Colors.transparent,
              ],
            ),
          ),
          child: Center(
            child: Text(
              '$_countdownValue',
              style: const TextStyle(
                fontSize: 60,
                fontWeight: FontWeight.w700,
                color: AppTheme.accent,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFinished() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.success.withValues(alpha: 0.15),
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 40,
              color: AppTheme.success,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Song Complete!',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Great practice session',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textDim,
                ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _stop,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accent,
              foregroundColor: AppTheme.background,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Back to Home', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayingVisualization() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'PLAY NOW',
          style: TextStyle(
            color: AppTheme.accent,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 8),

        // Current notes display
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _buildNoteDisplay(
            _currentNotes,
            key: ValueKey(_currentFrameIndex),
            isActive: true,
          ),
        ),
        const SizedBox(height: 16),

        // Piano keyboard visualization
        _buildMiniKeyboard(),
        const SizedBox(height: 16),

        // Next notes preview
        if (_nextNotes.isNotEmpty) ...[
          const Text(
            'NEXT',
            style: TextStyle(
              color: AppTheme.textDim,
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 6),
          _buildNoteDisplay(_nextNotes, isActive: false),
        ],
      ],
    );
  }

  Widget _buildNoteDisplay(List<int> notes,
      {bool isActive = true, Key? key}) {
    if (notes.isEmpty) {
      return Text(
        '—',
        key: key,
        style: TextStyle(
          fontSize: isActive ? 36 : 20,
          color: AppTheme.textDim,
          fontWeight: FontWeight.w300,
        ),
      );
    }

    return Row(
      key: key,
      mainAxisAlignment: MainAxisAlignment.center,
      children: notes.map((noteId) {
        final absoluteNoteId = noteId + widget.config.ledOffset;
        final name = _ledIdToNoteName(absoluteNoteId);
        final colorIndex = _noteColors[noteId] ?? 0;
        final noteColor = colorIndex == 0 ? widget.config.color1 : widget.config.color2;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: EdgeInsets.symmetric(
            horizontal: isActive ? 16 : 10,
            vertical: isActive ? 10 : 6,
          ),
          decoration: BoxDecoration(
            color: isActive
                ? noteColor.withValues(alpha: 0.15)
                : AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(isActive ? 12 : 8),
            border: Border.all(
              color: isActive
                  ? noteColor.withValues(alpha: 0.5)
                  : AppTheme.glassBorder,
              width: isActive ? 1.5 : 0.5,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: noteColor.withValues(alpha: 0.2),
                      blurRadius: 10,
                    )
                  ]
                : null,
          ),
          child: Text(
            name,
            style: TextStyle(
              color: isActive ? noteColor : AppTheme.textDim,
              fontSize: isActive ? 22 : 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMiniKeyboard() {
    // Show a mini keyboard for the configured octave range
    final totalKeys = widget.config.numOctaves * 12;
    final activeKeys = _currentNotes.toSet();

    // Count white keys
    int whiteKeyCount = 0;
    for (int i = 0; i < totalKeys; i++) {
      if (!_isBlackKey(i % 12)) whiteKeyCount++;
    }

    const double whiteKeyWidth = 34.0;
    final double keyboardWidth = whiteKeyCount * whiteKeyWidth;

    return Container(
      height: 120, // Expanded height for piano visualizer
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: AppTheme.glassDecoration(borderRadius: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Container(
          width: keyboardWidth,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Stack(
            children: [
              // White keys
              Row(
                children: List.generate(totalKeys, (i) {
                  if (_isBlackKey(i % 12)) return const SizedBox.shrink();
                  final isActive = activeKeys.contains(i);
                  final isFuture = _nextNotes.contains(i) && !isActive;
                  final colorIndex = _noteColors[i] ?? 0;
                  final keyColor = colorIndex == 0 ? widget.config.color1 : widget.config.color2;

                  return Container(
                    width: whiteKeyWidth - 1.0,
                    margin: const EdgeInsets.symmetric(horizontal: 0.5),
                    decoration: BoxDecoration(
                      color: isActive
                          ? keyColor
                          : isFuture
                              ? keyColor.withValues(alpha: widget.config.futureNoteBrightness / 100.0)
                              : AppTheme.surfaceBright,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: AppTheme.surfaceLight,
                        width: 0.5,
                      ),
                    ),
                  );
                }),
              ),
              // Black keys overlay
              _buildBlackKeys(totalKeys, whiteKeyWidth, activeKeys),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBlackKeys(
      int totalKeys, double whiteKeyWidth, Set<int> activeKeys) {
    final blacks = <Widget>[];
    double xPos = 0;

    for (int i = 0; i < totalKeys; i++) {
      if (_isBlackKey(i % 12)) {
        final isActive = activeKeys.contains(i);
        final isFuture = _nextNotes.contains(i) && !isActive;
        final colorIndex = _noteColors[i] ?? 0;
        final keyColor = colorIndex == 0 ? widget.config.color1 : widget.config.color2;

        blacks.add(Positioned(
          left: xPos - whiteKeyWidth * 0.3,
          top: 0,
          child: Container(
            width: whiteKeyWidth * 0.6,
            height: 60, // Expanded height for black keys
            decoration: BoxDecoration(
              color: isActive
                  ? keyColor
                  : isFuture
                      ? keyColor.withValues(alpha: widget.config.futureNoteBrightness / 100.0)
                      : AppTheme.background,
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(4)),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: keyColor.withValues(alpha: 0.5),
                        blurRadius: 8,
                      )
                    ]
                  : isFuture
                      ? [
                          BoxShadow(
                            color: keyColor.withValues(alpha: widget.config.futureNoteBrightness / 200.0),
                            blurRadius: 4,
                          )
                        ]
                      : null,
            ),
          ),
        ));
      } else {
        xPos += whiteKeyWidth;
      }
    }

    return Stack(children: blacks);
  }

  bool _isBlackKey(int noteInOctave) {
    return const [1, 3, 6, 8, 10].contains(noteInOctave);
  }

  Future<void> _initAudio() async {
    _audioPlayer = AudioPlayer();
    await _audioPlayer?.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        isSpeakerphoneOn: true,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.assistanceSonification,
        audioFocus: AndroidAudioFocus.gainTransientMayDuck,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playAndRecord,
        options: const {
          AVAudioSessionOptions.mixWithOthers,
          AVAudioSessionOptions.defaultToSpeaker,
        },
      ),
    ));
    // Pre-load the asset so the first click plays without delay
    await _audioPlayer?.setSource(AssetSource('audio/metronome_click.wav'));
  }

  void _playMetronomeSound() {
    _audioPlayer?.play(AssetSource('audio/metronome_click.wav'), volume: 1.0);
  }

  void _startMetronome() {
    _stopMetronome();
    if (!_metronomeEnabled || _state != PlaybackState.playing) return;

    final bpm = widget.song.bpm;
    final intervalMs = (60000 / (bpm * _speed.multiplier)).round();

    // Play immediately on start
    _playMetronomeSound();

    _metronomeTimer = Timer.periodic(Duration(milliseconds: intervalMs), (timer) {
      if (_state == PlaybackState.playing && _metronomeEnabled) {
        _playMetronomeSound();
      } else {
        timer.cancel();
      }
    });
  }

  void _stopMetronome() {
    _metronomeTimer?.cancel();
    _metronomeTimer = null;
  }

  void _toggleMetronome() {
    setState(() {
      _metronomeEnabled = !_metronomeEnabled;
    });
    if (_metronomeEnabled) {
      _startMetronome();
    } else {
      _stopMetronome();
    }
  }
}

enum PlaybackState { ready, countdown, playing, paused, finished }

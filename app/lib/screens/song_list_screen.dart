import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../models/song.dart';
import '../models/device_config.dart';
import '../services/firebase_service.dart';
import '../services/ble_service.dart';
import '../services/song_converter.dart';
import 'playback_screen.dart';

class SongListScreen extends StatefulWidget {
  final DeviceConfig config;

  const SongListScreen({super.key, required this.config});

  @override
  State<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends State<SongListScreen>
    with SingleTickerProviderStateMixin {
  final FirebaseService _firebaseService = FirebaseService();
  List<Song>? _songs;
  bool _loading = true;
  String? _error;
  late AnimationController _listAnimController;

  @override
  void initState() {
    super.initState();
    _listAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _loadSongs();
  }

  @override
  void dispose() {
    _listAnimController.dispose();
    super.dispose();
  }

  Future<void> _loadSongs() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final songs = await _firebaseService.fetchSongs();
      setState(() {
        _songs = songs;
        _loading = false;
      });
      _listAnimController.forward();
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Song Library'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadSongs,
          ),
        ],
      ),
      body: Column(
        children: [
          // Config info bar
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: AppTheme.glassDecoration(borderRadius: 14),
            child: Row(
              children: [
                const Icon(Icons.piano, size: 18, color: AppTheme.accent),
                const SizedBox(width: 10),
                Text(
                  'Setup: ${widget.config.numOctaves} octaves (${widget.config.startingOctave + 1}–${widget.config.endOctave + 1})',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                ),
                const Spacer(),
                Text(
                  '${widget.config.totalLeds} LEDs',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppTheme.accent,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),

          // Content
          Expanded(
            child: _loading
                ? _buildLoadingState()
                : _error != null
                    ? _buildErrorState()
                    : _songs != null && _songs!.isEmpty
                        ? _buildEmptyState()
                        : _buildSongList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppTheme.accent.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Loading songs...',
            style: TextStyle(color: AppTheme.textDim),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 56, color: AppTheme.textDim),
            const SizedBox(height: 16),
            Text(
              'Failed to load songs',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _loadSongs,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.music_off_rounded,
              size: 56, color: AppTheme.textDim),
          const SizedBox(height: 16),
          Text(
            'No songs available',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Upload songs using the converter tool',
            style: TextStyle(color: AppTheme.textDim),
          ),
        ],
      ),
    );
  }

  Widget _buildSongList() {
    // Sort: compatible first, then incompatible
    final sortedSongs = List<Song>.from(_songs!);
    sortedSongs.sort((a, b) {
      final aCompat = a.checkCompatibility(
        widget.config.startingOctave,
        widget.config.numOctaves,
      );
      final bCompat = b.checkCompatibility(
        widget.config.startingOctave,
        widget.config.numOctaves,
      );
      if (aCompat.isPlayable && !bCompat.isPlayable) return -1;
      if (!aCompat.isPlayable && bCompat.isPlayable) return 1;
      return a.name.compareTo(b.name);
    });

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: sortedSongs.length,
      itemBuilder: (context, index) {
        final song = sortedSongs[index];
        final compat = song.checkCompatibility(
          widget.config.startingOctave,
          widget.config.numOctaves,
        );

        return AnimatedBuilder(
          animation: _listAnimController,
          builder: (context, child) {
            final delay = (index * 0.1).clamp(0.0, 0.8);
            final itemAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
              CurvedAnimation(
                parent: _listAnimController,
                curve: Interval(delay, (delay + 0.3).clamp(0.0, 1.0),
                    curve: Curves.easeOut),
              ),
            );
            return FadeTransition(
              opacity: itemAnimation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.1),
                  end: Offset.zero,
                ).animate(itemAnimation),
                child: child,
              ),
            );
          },
          child: _buildSongCard(song, compat),
        );
      },
    );
  }

  Widget _buildSongCard(Song song, SongCompatibility compat) {
    final compatColor = compat.isPlayable ? AppTheme.success : AppTheme.error;
    final compatIcon =
        compat.isPlayable ? Icons.check_circle_rounded : Icons.error_rounded;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showSongDetail(song, compat),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.glassDecoration(),
            child: Row(
              children: [
                // Album art placeholder
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        compatColor.withValues(alpha: 0.3),
                        compatColor.withValues(alpha: 0.1),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.music_note_rounded,
                    color: compatColor,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.name,
                        style: Theme.of(context).textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        song.artist,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(compatIcon, size: 14, color: compatColor),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              compat.message,
                              style: TextStyle(
                                  fontSize: 11, color: compatColor),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      song.formattedDuration,
                      style: const TextStyle(
                        color: AppTheme.textDim,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${song.numOctaves} oct',
                      style: const TextStyle(
                        color: AppTheme.textDim,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSongDetail(Song song, SongCompatibility compat) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _SongDetailSheet(
        song: song,
        compat: compat,
        config: widget.config,
      ),
    );
  }
}

/// Bottom sheet showing song details, compatibility, and send button
class _SongDetailSheet extends StatefulWidget {
  final Song song;
  final SongCompatibility compat;
  final DeviceConfig config;

  const _SongDetailSheet({
    required this.song,
    required this.compat,
    required this.config,
  });

  @override
  State<_SongDetailSheet> createState() => _SongDetailSheetState();
}

class _SongDetailSheetState extends State<_SongDetailSheet> {
  bool _isSending = false;
  bool _isConnecting = false;
  bool _sendComplete = false;
  double _progress = 0;

  Future<void> _connectAndSend() async {
    final ble = context.read<BleService>();

    // If not connected, scan and connect
    if (!ble.isConnected) {
      setState(() => _isConnecting = true);
      await ble.startScan();

      // Wait for scan results
      await Future.delayed(const Duration(seconds: 3));

      if (ble.scanResults.isEmpty) {
        if (mounted) {
          setState(() => _isConnecting = false);
          _showError('No Piano LED device found. Make sure it\'s powered on.');
          return;
        }
      }

      // Connect to first found device
      final success = await ble.connect(ble.scanResults.first.device);
      if (!success) {
        if (mounted) {
          setState(() => _isConnecting = false);
          _showError('Failed to connect to device');
          return;
        }
      }
      setState(() => _isConnecting = false);
    }

    // Send config
    await ble.sendConfig(
      numLeds: widget.config.totalLeds,
      r1: (widget.config.color1.r * 255.0).round() & 0xff,
      g1: (widget.config.color1.g * 255.0).round() & 0xff,
      b1: (widget.config.color1.b * 255.0).round() & 0xff,
      r2: (widget.config.color2.r * 255.0).round() & 0xff,
      g2: (widget.config.color2.g * 255.0).round() & 0xff,
      b2: (widget.config.color2.b * 255.0).round() & 0xff,
      futureBrightness: widget.config.futureNoteBrightness,
    );

    // Remap and send song data
    setState(() => _isSending = true);

    final remappedData = SongConverter.remapSongData(
      widget.song,
      widget.config,
    );

    // Monitor progress
    ble.addListener(_onBleUpdate);

    final success = await ble.sendSongData(remappedData);

    ble.removeListener(_onBleUpdate);

    if (mounted) {
      setState(() {
        _isSending = false;
        _sendComplete = success;
        _progress = success ? 1.0 : 0.0;
      });

      if (success) {
        // Navigate to playback screen
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted) {
          Navigator.of(context).pop(); // Close bottom sheet
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PlaybackScreen(
                song: widget.song,
                config: widget.config,
              ),
            ),
          );
        }
      } else {
        _showError('Data transfer failed. Please try again.');
      }
    }
  }

  void _onBleUpdate() {
    final ble = context.read<BleService>();
    if (mounted) {
      setState(() {
        _progress = ble.transferProgress;
      });
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.textDim,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 24),

          // Song Title
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.accent, AppTheme.accentDim],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(Icons.music_note,
                    size: 32, color: AppTheme.background),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.song.name,
                      style: Theme.of(context).textTheme.displayMedium,
                    ),
                    Text(
                      widget.song.artist,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Song Info Row
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.glassDecoration(borderRadius: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _infoItem(Icons.timer_outlined, widget.song.formattedDuration,
                    'Duration'),
                _infoItem(Icons.layers_outlined, '${widget.song.numOctaves}',
                    'Octaves'),
                _infoItem(
                  Icons.piano_outlined,
                  widget.song.octavesUsed
                      .map((o) => '${o + 1}')
                      .join(', '),
                  'Required',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Compatibility Status
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: widget.compat.isPlayable
                  ? AppTheme.success.withValues(alpha: 0.1)
                  : AppTheme.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: widget.compat.isPlayable
                    ? AppTheme.success.withValues(alpha: 0.3)
                    : AppTheme.error.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  widget.compat.isPlayable
                      ? Icons.check_circle_rounded
                      : Icons.warning_rounded,
                  color: widget.compat.isPlayable
                      ? AppTheme.success
                      : AppTheme.error,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.compat.message,
                    style: TextStyle(
                      color: widget.compat.isPlayable
                          ? AppTheme.success
                          : AppTheme.error,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Progress bar (visible during sending)
          if (_isSending || _sendComplete)
            Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 8,
                    backgroundColor: AppTheme.surfaceLight,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _sendComplete ? AppTheme.success : AppTheme.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _sendComplete
                      ? 'Transfer complete!'
                      : 'Sending... ${(_progress * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    color: _sendComplete ? AppTheme.success : AppTheme.accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),

          // Send Button
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: widget.compat.isPlayable &&
                      !_isSending &&
                      !_isConnecting &&
                      !_sendComplete
                  ? _connectAndSend
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.compat.isPlayable
                    ? AppTheme.accent
                    : AppTheme.surfaceBright,
              ),
              child: _isConnecting
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.background,
                          ),
                        ),
                        SizedBox(width: 12),
                        Text('Connecting...'),
                      ],
                    )
                  : _isSending
                      ? const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.background,
                              ),
                            ),
                            SizedBox(width: 12),
                            Text('Sending...'),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              widget.compat.isPlayable
                                  ? Icons.bluetooth_connected
                                  : Icons.block,
                            ),
                            const SizedBox(width: 8),
                            Text(widget.compat.isPlayable
                                ? 'Send to Device'
                                : 'Incompatible'),
                          ],
                        ),
            ),
          ),

          SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
        ],
      ),
    );
  }

  Widget _infoItem(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, size: 18, color: AppTheme.textDim),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: AppTheme.textDim,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

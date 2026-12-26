import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../services/ble_service.dart';
import '../models/device_config.dart';
import 'config_screen.dart';
import 'song_list_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  DeviceConfig? _config;
  late AnimationController _pulseController;
  late AnimationController _floatController;
  late Animation<double> _pulseAnimation;
  late Animation<double> _floatAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _floatAnimation = Tween<double>(begin: -8, end: 8).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  void _openConfig() async {
    final result = await Navigator.of(context).push<DeviceConfig>(
      MaterialPageRoute(builder: (_) => ConfigScreen(initialConfig: _config)),
    );
    if (result != null) {
      setState(() => _config = result);
    }
  }

  void _openSongList() {
    if (_config == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please configure your setup first'),
          backgroundColor: AppTheme.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SongListScreen(config: _config!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bleService = context.watch<BleService>();

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const SizedBox(height: 40),
              // Animated Logo
              AnimatedBuilder(
                animation: Listenable.merge([_pulseAnimation, _floatAnimation]),
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(0, _floatAnimation.value),
                    child: Transform.scale(
                      scale: _pulseAnimation.value,
                      child: child,
                    ),
                  );
                },
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      colors: [AppTheme.accent, AppTheme.accentDim, Colors.transparent],
                      stops: [0.3, 0.6, 1.0],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accent.withValues(alpha: 0.3),
                        blurRadius: 40,
                        spreadRadius: 10,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.piano,
                    size: 56,
                    color: AppTheme.background,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              // Title
              Text(
                'Piano',
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      foreground: Paint()
                        ..shader = const LinearGradient(
                          colors: [AppTheme.accent, AppTheme.accentLight],
                        ).createShader(const Rect.fromLTWH(0, 0, 200, 40)),
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tutor',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w300,
                    ),
              ),
              const SizedBox(height: 48),

              // Connection Status Chip
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: bleService.isConnected
                      ? AppTheme.success.withValues(alpha: 0.15)
                      : AppTheme.surfaceLight,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: bleService.isConnected
                        ? AppTheme.success.withValues(alpha: 0.4)
                        : AppTheme.glassBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: bleService.isConnected
                            ? AppTheme.success
                            : AppTheme.textDim,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      bleService.isConnected
                          ? 'Connected to ${bleService.deviceName}'
                          : 'No device connected',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: bleService.isConnected
                                ? AppTheme.success
                                : AppTheme.textDim,
                          ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Config Status
              if (_config != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.tune, size: 16, color: AppTheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        '${_config!.numOctaves} octaves from ${_config!.startingOctave + 1}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppTheme.primary,
                            ),
                      ),
                    ],
                  ),
                ),

              const Spacer(),

              // Main Action Buttons
              _buildMenuButton(
                icon: Icons.settings_outlined,
                label: 'Configure Setup',
                subtitle: _config == null
                    ? 'Set your octave range'
                    : '${_config!.numOctaves} octaves • ${_config!.totalLeds} LEDs',
                onTap: _openConfig,
              ),
              const SizedBox(height: 12),
              _buildMenuButton(
                icon: Icons.library_music_outlined,
                label: 'Browse Songs',
                subtitle: _config == null
                    ? 'Configure setup first'
                    : 'Find songs for your setup',
                onTap: _openSongList,
                enabled: _config != null,
                isAccent: true,
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuButton({
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
    bool enabled = true,
    bool isAccent = false,
  }) {
    return AnimatedOpacity(
      opacity: enabled ? 1.0 : 0.5,
      duration: const Duration(milliseconds: 200),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: isAccent && enabled
                ? AppTheme.accentGradientDecoration(borderRadius: 20)
                : AppTheme.glassDecoration(),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: isAccent && enabled
                        ? Colors.black.withValues(alpha: 0.2)
                        : AppTheme.surfaceBright,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    color: isAccent && enabled
                        ? AppTheme.background
                        : AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: isAccent && enabled
                                  ? AppTheme.background
                                  : AppTheme.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: isAccent && enabled
                                  ? AppTheme.background.withValues(alpha: 0.7)
                                  : AppTheme.textDim,
                            ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: isAccent && enabled
                      ? AppTheme.background
                      : AppTheme.textDim,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

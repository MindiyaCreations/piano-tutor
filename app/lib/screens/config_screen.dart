import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/device_config.dart';
import '../widgets/color_picker.dart';

class ConfigScreen extends StatefulWidget {
  final DeviceConfig? initialConfig;

  const ConfigScreen({super.key, this.initialConfig});

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen>
    with SingleTickerProviderStateMixin {
  late int _startingOctave;
  late int _numOctaves;
  late Color _color1;
  late Color _color2;
  late int _futureNoteBrightness;
  late bool _metronomeEnabled;
  late AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _startingOctave = widget.initialConfig?.startingOctave ?? 2;
    _numOctaves = widget.initialConfig?.numOctaves ?? 3;
    _color1 = widget.initialConfig?.color1 ?? const Color(0xFFFFB74D); // AppTheme.accent
    _color2 = widget.initialConfig?.color2 ?? const Color(0xFF42A5F5); // AppTheme.primary
    _futureNoteBrightness = widget.initialConfig?.futureNoteBrightness ?? 50;
    _metronomeEnabled = widget.initialConfig?.metronomeEnabled ?? false;
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // Ensure valid ranges
  void _adjustValues() {
    if (_startingOctave + _numOctaves > 7) {
      _numOctaves = 7 - _startingOctave;
    }
    if (_numOctaves < 1) _numOctaves = 1;
  }

  void _save() {
    final config = DeviceConfig(
      startingOctave: _startingOctave,
      numOctaves: _numOctaves,
      color1: _color1,
      color2: _color2,
      futureNoteBrightness: _futureNoteBrightness,
      metronomeEnabled: _metronomeEnabled,
    );
    Navigator.of(context).pop(config);
  }

  @override
  Widget build(BuildContext context) {
    final totalLeds = _numOctaves * 12;
    final endOctave = _startingOctave + _numOctaves - 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Configure Setup'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: FadeTransition(
        opacity: _animController,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.05),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: _animController,
            curve: Curves.easeOut,
          )),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Text(
                  'LED Strip Configuration',
                  style: Theme.of(context).textTheme.displayMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Match this to your physical piano LED setup',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 32),

                // Starting Octave
                _buildSectionTitle('Starting Octave'),
                const SizedBox(height: 12),
                _buildOctaveSelector(),
                const SizedBox(height: 28),

                // Number of Octaves
                _buildSectionTitle('Number of Octaves'),
                const SizedBox(height: 12),
                _buildOctaveCountSelector(),
                const SizedBox(height: 32),

                // Custom Note Colors
                _buildSectionTitle('Note Colors (Toggled on repeat)'),
                const SizedBox(height: 12),
                _buildColorSelectorSection(),
                const SizedBox(height: 32),

                // Future Notes Brightness
                _buildSectionTitle('Future Notes Brightness'),
                const SizedBox(height: 12),
                _buildBrightnessSlider(),
                const SizedBox(height: 32),

                // Metronome Settings
                _buildSectionTitle('Metronome'),
                const SizedBox(height: 12),
                _buildMetronomeToggle(),
                const SizedBox(height: 32),

                // Visual Range Preview
                _buildSectionTitle('Your Setup'),
                const SizedBox(height: 12),
                _buildRangePreview(endOctave),
                const SizedBox(height: 24),

                // Summary Card
                _buildSummaryCard(totalLeds, endOctave),
                const SizedBox(height: 32),

                // Save Button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _save,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_rounded),
                        SizedBox(width: 8),
                        Text('Save Configuration'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppTheme.accent,
            fontWeight: FontWeight.w600,
          ),
    );
  }

  Widget _buildOctaveSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: AppTheme.glassDecoration(borderRadius: 16),
      child: Row(
        children: List.generate(7, (index) {
          final isSelected = index == _startingOctave;
          final isDisabled = index + _numOctaves > 7;
          return Expanded(
            child: GestureDetector(
              onTap: isDisabled
                  ? null
                  : () {
                      setState(() {
                        _startingOctave = index;
                        _adjustValues();
                      });
                    },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: isSelected
                          ? AppTheme.background
                          : isDisabled
                              ? AppTheme.textDim.withValues(alpha: 0.3)
                              : AppTheme.textSecondary,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildOctaveCountSelector() {
    final maxOctaves = 7 - _startingOctave;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: AppTheme.glassDecoration(borderRadius: 16),
      child: Row(
        children: List.generate(maxOctaves, (index) {
          final count = index + 1;
          final isSelected = count == _numOctaves;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _numOctaves = count;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : AppTheme.textSecondary,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildRangePreview(int endOctave) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        children: [
          Row(
            children: List.generate(7, (index) {
              final isActive =
                  index >= _startingOctave && index <= endOctave;
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 40,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppTheme.accent.withValues(alpha: 0.8)
                        : AppTheme.surfaceBright.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                    border: isActive
                        ? Border.all(color: AppTheme.accent, width: 1.5)
                        : null,
                  ),
                  child: Center(
                    child: Text(
                      'O${index + 1}',
                      style: TextStyle(
                        color: isActive
                            ? AppTheme.background
                            : AppTheme.textDim,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildRangeLabel('C${_startingOctave + 1}', 'Start'),
              const SizedBox(width: 24),
              const Icon(Icons.arrow_forward, size: 16, color: AppTheme.textDim),
              const SizedBox(width: 24),
              _buildRangeLabel('B${endOctave + 1}', 'End'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRangeLabel(String note, String label) {
    return Column(
      children: [
        Text(
          note,
          style: const TextStyle(
            color: AppTheme.accent,
            fontSize: 18,
            fontWeight: FontWeight.w700,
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

  Widget _buildSummaryCard(int totalLeds, int endOctave) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primary.withValues(alpha: 0.1),
            AppTheme.accent.withValues(alpha: 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStat('$totalLeds', 'Total LEDs'),
              Container(width: 1, height: 40, color: AppTheme.divider),
              _buildStat('$_numOctaves', 'Octaves'),
              Container(width: 1, height: 40, color: AppTheme.divider),
              _buildStat(
                '${_startingOctave + 1}-${endOctave + 1}',
                'Range',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStat(String value, String label) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: AppTheme.textDim,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildColorSelectorSection() {
    return Row(
      children: [
        Expanded(
          child: _buildColorCard(
            title: 'Color 1',
            subtitle: 'First strike',
            color: _color1,
            onTap: () {
              showColorPicker(
                context: context,
                title: 'Configure Color 1',
                initialColor: _color1,
                onColorSelected: (color) {
                  setState(() => _color1 = color);
                },
              );
            },
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildColorCard(
            title: 'Color 2',
            subtitle: 'On repeat',
            color: _color2,
            onTap: () {
              showColorPicker(
                context: context,
                title: 'Configure Color 2',
                initialColor: _color2,
                onColorSelected: (color) {
                  setState(() => _color2 = color);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildColorCard({
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: AppTheme.glassDecoration(borderRadius: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                // Glowing Circle Preview
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.5),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // Titles
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppTheme.textDim,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrightnessSlider() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Future Note Brightness',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '$_futureNoteBrightness%',
                style: const TextStyle(
                  color: AppTheme.accent,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppTheme.accent,
              inactiveTrackColor: AppTheme.surfaceLight,
              thumbColor: AppTheme.accent,
              overlayColor: AppTheme.accent.withValues(alpha: 0.2),
              valueIndicatorColor: AppTheme.accent,
              trackHeight: 4,
            ),
            child: Slider(
              value: _futureNoteBrightness.toDouble(),
              min: 0,
              max: 100,
              divisions: 100,
              label: '$_futureNoteBrightness%',
              onChanged: (value) {
                setState(() {
                  _futureNoteBrightness = value.round();
                });
              },
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Control how bright upcoming keys light up on both the physical LED strip and virtual piano visualizer.',
            style: TextStyle(
              color: AppTheme.textDim,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetronomeToggle() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: AppTheme.glassDecoration(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enable Metronome',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Play tick sounds through the phone speaker during song playback to keep time.',
                  style: TextStyle(
                    color: AppTheme.textDim,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Switch(
            value: _metronomeEnabled,
            activeColor: AppTheme.accent,
            activeTrackColor: AppTheme.accent.withValues(alpha: 0.3),
            inactiveThumbColor: AppTheme.textDim,
            inactiveTrackColor: AppTheme.surfaceLight,
            onChanged: (value) {
              setState(() {
                _metronomeEnabled = value;
              });
            },
          ),
        ],
      ),
    );
  }
}

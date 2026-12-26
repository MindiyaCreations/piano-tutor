import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// A custom premium HSV Color Picker widget
class ColorPicker extends StatefulWidget {
  final Color initialColor;
  final ValueChanged<Color> onColorChanged;

  const ColorPicker({
    super.key,
    required this.initialColor,
    required this.onColorChanged,
  });

  @override
  State<ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<ColorPicker> {
  late HSVColor _hsvColor;

  @override
  void initState() {
    super.initState();
    final initialHsv = HSVColor.fromColor(widget.initialColor);
    _hsvColor = HSVColor.fromAHSV(
      initialHsv.alpha,
      initialHsv.hue,
      initialHsv.saturation,
      1.0, // Force 100% brightness
    );
  }

  void _updateColor({double? hue, double? saturation}) {
    setState(() {
      _hsvColor = HSVColor.fromAHSV(
        _hsvColor.alpha,
        hue ?? _hsvColor.hue,
        saturation ?? _hsvColor.saturation,
        1.0, // Force 100% brightness
      );
    });
    widget.onColorChanged(_hsvColor.toColor());
  }

  @override
  Widget build(BuildContext context) {
    final currentHue = _hsvColor.hue;
    final currentSaturation = _hsvColor.saturation;
    final currentColor = _hsvColor.toColor();

    // Hue Gradient (full rainbow)
    const List<Color> hueColors = [
      Color(0xFFFF0000), // Red
      Color(0xFFFFFF00), // Yellow
      Color(0xFF00FF00), // Green
      Color(0xFF00FFFF), // Cyan
      Color(0xFF0000FF), // Blue
      Color(0xFFFF00FF), // Magenta
      Color(0xFFFF0000), // Red
    ];

    // Saturation Gradient (desaturated to fully saturated)
    final List<Color> saturationColors = [
      HSVColor.fromAHSV(1.0, currentHue, 0.0, 1.0).toColor(),
      HSVColor.fromAHSV(1.0, currentHue, 1.0, 1.0).toColor(),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Color Preview with Glow
        Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: currentColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: currentColor.withValues(alpha: 0.6),
                  blurRadius: 24,
                  spreadRadius: 4,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),

        // Hue Slider
        _buildSliderTitle('Hue', '${currentHue.round()}°'),
        const SizedBox(height: 8),
        GradientSlider(
          value: currentHue / 360.0,
          gradientColors: hueColors,
          onChanged: (val) => _updateColor(hue: val * 360.0),
        ),
        const SizedBox(height: 20),

        // Saturation Slider
        _buildSliderTitle('Saturation', '${(currentSaturation * 100).round()}%'),
        const SizedBox(height: 8),
        GradientSlider(
          value: currentSaturation,
          gradientColors: saturationColors,
          onChanged: (val) => _updateColor(saturation: val),
        ),
      ],
    );
  }

  Widget _buildSliderTitle(String label, String valText) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          valText,
          style: const TextStyle(
            color: AppTheme.textDim,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Custom Gradient Slider Widget
class GradientSlider extends StatelessWidget {
  final double value; // 0.0 to 1.0
  final ValueChanged<double> onChanged;
  final List<Color> gradientColors;

  const GradientSlider({
    super.key,
    required this.value,
    required this.onChanged,
    required this.gradientColors,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          onPanUpdate: (details) {
            final localX = details.localPosition.dx;
            final newValue = (localX / width).clamp(0.0, 1.0);
            onChanged(newValue);
          },
          onTapDown: (details) {
            final localX = details.localPosition.dx;
            final newValue = (localX / width).clamp(0.0, 1.0);
            onChanged(newValue);
          },
          child: Container(
            height: 20,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: LinearGradient(colors: gradientColors),
              border: Border.all(color: AppTheme.glassBorder, width: 0.5),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: value * (width - 20),
                  top: -2,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF141929), width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        )
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Helper method to open Color Picker Bottom Sheet
void showColorPicker({
  required BuildContext context,
  required String title,
  required Color initialColor,
  required ValueChanged<Color> onColorSelected,
}) {
  Color selectedColor = initialColor;

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return Container(
        decoration: const BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: AppTheme.glassBorder, width: 0.5)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.textDim.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Title
            Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 24),

            // Picker
            ColorPicker(
              initialColor: initialColor,
              onColorChanged: (color) {
                selectedColor = color;
              },
            ),
            const SizedBox(height: 32),

            // Select button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  onColorSelected(selectedColor);
                  Navigator.pop(context);
                },
                child: const Text('Select Color'),
              ),
            ),
          ],
        ),
      );
    },
  );
}

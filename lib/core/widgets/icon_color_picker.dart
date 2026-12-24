import 'package:flutter/material.dart';

import '../utils/category_icons.dart';

/// Opens a spacious, searchable modal sheet to pick from 110+ grouped icons.
Future<String?> showIconPickerSheet(
  BuildContext context, {
  required String currentIcon,
  Color? accentColor,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _IconPickerSheet(
      currentIcon: currentIcon,
      accentColor: accentColor,
    ),
  );
}

class _IconPickerSheet extends StatefulWidget {
  const _IconPickerSheet({
    required this.currentIcon,
    this.accentColor,
  });

  final String currentIcon;
  final Color? accentColor;

  @override
  State<_IconPickerSheet> createState() => _IconPickerSheetState();
}

class _IconPickerSheetState extends State<_IconPickerSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = widget.accentColor ?? cs.primary;
    final q = _search.trim().toLowerCase();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollCtrl) {
        final groups = CategoryIcons.iconGroups.entries.map((entry) {
          final filtered = q.isEmpty
              ? entry.value
              : entry.value
                  .where((name) =>
                      name.replaceAll('_', ' ').toLowerCase().contains(q) ||
                      entry.key.toLowerCase().contains(q))
                  .toList();
          return MapEntry(entry.key, filtered);
        }).where((e) => e.value.isNotEmpty).toList();

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Choose Icon',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              TextField(
                autofocus: false,
                decoration: InputDecoration(
                  hintText: 'Search icons (e.g. run, book, code, coffee)...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  suffixIcon: q.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () => setState(() => _search = ''),
                        )
                      : null,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: groups.isEmpty
                    ? Center(
                        child: Text(
                          'No matching icons',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollCtrl,
                        itemCount: groups.length,
                        itemBuilder: (_, idx) {
                          final group = groups[idx];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  group.key,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 6,
                                    mainAxisSpacing: 8,
                                    crossAxisSpacing: 8,
                                  ),
                                  itemCount: group.value.length,
                                  itemBuilder: (_, i) {
                                    final name = group.value[i];
                                    final selected = name == widget.currentIcon;
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () => Navigator.of(context).pop(name),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? accent.withValues(alpha: 0.18)
                                              : cs.surfaceContainerHighest
                                                  .withValues(alpha: 0.45),
                                          borderRadius: BorderRadius.circular(14),
                                          border: selected
                                              ? Border.all(color: accent, width: 2)
                                              : null,
                                        ),
                                        child: Icon(
                                          CategoryIcons.forName(name),
                                          color: selected
                                              ? accent
                                              : cs.onSurface,
                                          size: 22,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Opens a full Material + custom HSL Color Palette selector sheet.
Future<String?> showColorPaletteSheet(
  BuildContext context, {
  required String currentHex,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _ColorPaletteSheet(currentHex: currentHex),
  );
}

class _ColorPaletteSheet extends StatefulWidget {
  const _ColorPaletteSheet({required this.currentHex});

  final String currentHex;

  @override
  State<_ColorPaletteSheet> createState() => _ColorPaletteSheetState();
}

class _ColorPaletteSheetState extends State<_ColorPaletteSheet> {
  late HSLColor _hsl;
  late TextEditingController _hexCtrl;

  @override
  void initState() {
    super.initState();
    final initialColor =
        CategoryIcons.parseHex(widget.currentHex, const Color(0xFF2563EB));
    _hsl = HSLColor.fromColor(initialColor);
    _hexCtrl = TextEditingController(text: CategoryIcons.toHex(initialColor));
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  void _updateFromColor(Color color) {
    setState(() {
      _hsl = HSLColor.fromColor(color);
      _hexCtrl.text = CategoryIcons.toHex(color);
    });
  }

  void _updateFromHsl(HSLColor hsl) {
    setState(() {
      _hsl = hsl;
      _hexCtrl.text = CategoryIcons.toHex(hsl.toColor());
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final activeColor = _hsl.toColor();
    final activeHex = CategoryIcons.toHex(activeColor);

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 4,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: activeColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: cs.outlineVariant,
                      width: 1.5,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Colour Palette',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        activeHex,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(activeHex),
                  child: const Text('Select'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Curated Swatches',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: CategoryIcons.selectableColors.map((hex) {
                final color = CategoryIcons.parseHex(hex, cs.primary);
                final selected = hex.toUpperCase() == activeHex.toUpperCase();
                return GestureDetector(
                  onTap: () => _updateFromColor(color),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: cs.onSurface, width: 3)
                          : Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.4),
                            ),
                    ),
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: color.computeLuminance() > 0.5
                                ? Colors.black
                                : Colors.white,
                          )
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            Text(
              'Custom Spectrum',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            _SpectrumSliderRow(
              label: 'Hue',
              value: _hsl.hue,
              min: 0,
              max: 360,
              gradientColors: const [
                Color(0xFFFF0000),
                Color(0xFFFFFF00),
                Color(0xFF00FF00),
                Color(0xFF00FFFF),
                Color(0xFF0000FF),
                Color(0xFFFF00FF),
                Color(0xFFFF0000),
              ],
              onChanged: (v) => _updateFromHsl(_hsl.withHue(v)),
            ),
            const SizedBox(height: 8),
            _SpectrumSliderRow(
              label: 'Saturation',
              value: _hsl.saturation,
              min: 0.1,
              max: 1.0,
              gradientColors: [
                _hsl.withSaturation(0.1).toColor(),
                _hsl.withSaturation(1.0).toColor(),
              ],
              onChanged: (v) => _updateFromHsl(_hsl.withSaturation(v)),
            ),
            const SizedBox(height: 8),
            _SpectrumSliderRow(
              label: 'Lightness',
              value: _hsl.lightness,
              min: 0.18,
              max: 0.78,
              gradientColors: [
                _hsl.withLightness(0.18).toColor(),
                _hsl.withLightness(0.50).toColor(),
                _hsl.withLightness(0.78).toColor(),
              ],
              onChanged: (v) => _updateFromHsl(_hsl.withLightness(v)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _hexCtrl,
              decoration: const InputDecoration(
                labelText: 'Hex Code',
                hintText: '#2563EB',
                isDense: true,
              ),
              onChanged: (v) {
                final clean = v.trim().replaceAll('#', '');
                if (clean.length == 6 &&
                    RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) {
                  final c = CategoryIcons.parseHex('#$clean', activeColor);
                  setState(() => _hsl = HSLColor.fromColor(c));
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SpectrumSliderRow extends StatelessWidget {
  const _SpectrumSliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.gradientColors,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final List<Color> gradientColors;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  gradient: LinearGradient(colors: gradientColors),
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 14,
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  thumbColor: Colors.white,
                  overlayColor: Colors.black12,
                ),
                child: Slider(
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  onChanged: onChanged,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Compact inline row showing Icon & Colour pickers that open the spacious sheets.
class IconAndColorSelectorRow extends StatelessWidget {
  const IconAndColorSelectorRow({
    super.key,
    required this.iconName,
    required this.colorHex,
    required this.onIconChanged,
    required this.onColorChanged,
  });

  final String iconName;
  final String colorHex;
  final ValueChanged<String> onIconChanged;
  final ValueChanged<String> onColorChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = CategoryIcons.parseHex(colorHex, cs.primary);

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              final picked = await showIconPickerSheet(
                context,
                currentIcon: iconName,
                accentColor: color,
              );
              if (picked != null) onIconChanged(picked);
            },
            icon: Icon(CategoryIcons.forName(iconName), color: color, size: 20),
            label: Text(
              iconName.replaceAll('_', ' '),
              overflow: TextOverflow.ellipsis,
            ),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showColorPaletteSheet(
              context,
              currentHex: colorHex,
            );
            if (picked != null) onColorChanged(picked);
          },
          icon: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: cs.outlineVariant),
            ),
          ),
          label: const Text('Colour'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
      ],
    );
  }
}

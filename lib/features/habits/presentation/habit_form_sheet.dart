import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/icon_color_picker.dart';
import 'dynamic_category_picker.dart';

class HabitFormSheet extends ConsumerStatefulWidget {
  const HabitFormSheet({super.key, this.existing});

  final Habit? existing;

  @override
  ConsumerState<HabitFormSheet> createState() => _HabitFormSheetState();
}

class _HabitFormSheetState extends ConsumerState<HabitFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _catCtrl;
  late TextEditingController _targetCtrl;
  late TextEditingController _unitCtrl;
  late String _habitType; // binary, measurable
  late String _scheduleType;
  late int _daysMask;
  late String _colorHex;
  late String _iconName;
  late bool _isActive;
  int? _reminderMinutes;
  bool _saving = false;

  static const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _unitPresets = ['minutes', 'pages', 'reps', 'km', 'ml', 'steps'];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _catCtrl = TextEditingController(text: e?.categoryName ?? 'Body');
    _habitType = e?.habitType ?? 'binary';
    _targetCtrl = TextEditingController(text: '${e?.targetValue ?? 30}');
    _unitCtrl = TextEditingController(text: e?.unit ?? 'minutes');
    _scheduleType = e?.scheduleType ?? 'daily';
    _daysMask = e?.scheduleDaysMask ?? 127;
    _colorHex = e?.colorHex ?? '#2563EB';
    _iconName = e?.iconName ?? CategoryIcons.defaultForCategory(e?.categoryName ?? 'Body');
    _isActive = !(e?.isArchived ?? false);
    _reminderMinutes = e?.reminderTimeMinutes;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _catCtrl.dispose();
    _targetCtrl.dispose();
    _unitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSystemWater = widget.existing?.isSystemWater ?? false;
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing == null ? 'New Habit' : 'Edit Habit',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (!isSystemWater)
                    SegmentedButton<String>(
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: 'binary',
                          label: Text('Binary', style: TextStyle(fontSize: 12)),
                        ),
                        ButtonSegment(
                          value: 'measurable',
                          label: Text('Target', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                      selected: {_habitType},
                      onSelectionChanged: (s) =>
                          setState(() => _habitType = s.first),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                enabled: !isSystemWater,
                decoration: const InputDecoration(
                  labelText: 'Habit Name',
                  hintText: 'e.g. Exercise, Meditation, Reading, DSA practice',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter habit name' : null,
              ),
              if (_habitType == 'measurable') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _targetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Target',
                          isDense: true,
                        ),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim());
                          if (n == null || n <= 0) return 'Invalid target';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _unitCtrl,
                        enabled: !isSystemWater,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          hintText: 'ml, minutes, reps',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!isSystemWater) ...[
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _unitPresets.map((u) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            label: Text(u, style: const TextStyle(fontSize: 12)),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => _unitCtrl.text = u),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description (Optional)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              DynamicCategoryPicker(
                selectedCategory: _catCtrl.text,
                onSelected: (name) => setState(() {
                  _catCtrl.text = name;
                  if (widget.existing == null) {
                    _iconName = CategoryIcons.defaultForCategory(name);
                  }
                }),
              ),
              const SizedBox(height: 12),
              IconAndColorSelectorRow(
                iconName: _iconName,
                colorHex: _colorHex,
                onIconChanged: (v) => setState(() => _iconName = v),
                onColorChanged: (v) => setState(() => _colorHex = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Schedule',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  ChoiceChip(
                    label: const Text('Every Day'),
                    selected: _scheduleType == 'daily',
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      _scheduleType = 'daily';
                      _daysMask = 127;
                    }),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('Weekdays'),
                    selected: _scheduleType == 'weekly' && _daysMask == 31,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      _scheduleType = 'weekly';
                      _daysMask = 31;
                    }),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('Custom'),
                    selected: _scheduleType == 'custom' ||
                        (_scheduleType != 'daily' && _daysMask != 31),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _scheduleType = 'custom'),
                  ),
                ],
              ),
              if (_scheduleType != 'daily') ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(7, (idx) {
                    final bit = 1 << idx;
                    final selected = (_daysMask & bit) != 0;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _daysMask &= ~bit;
                          } else {
                            _daysMask |= bit;
                          }
                          if (_daysMask == 127) {
                            _scheduleType = 'daily';
                          } else {
                            _scheduleType = 'custom';
                          }
                        });
                      },
                      child: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? cs.primary
                              : cs.surfaceContainerLow,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? cs.primary
                                : cs.outlineVariant,
                          ),
                        ),
                        child: Text(
                          _dayLabels[idx],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : cs.onSurface,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(LucideIcons.bell_ring,
                    color: cs.primary),
                title: const Text('Daily Reminder'),
                subtitle: Text(_reminderMinutes == null
                    ? 'Off'
                    : TimeOfDay(
                        hour: _reminderMinutes! ~/ 60,
                        minute: _reminderMinutes! % 60,
                      ).format(context)),
                trailing: _reminderMinutes != null
                    ? IconButton(
                        icon: const Icon(LucideIcons.x),
                        onPressed: () =>
                            setState(() => _reminderMinutes = null),
                      )
                    : null,
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _reminderMinutes != null
                        ? TimeOfDay(
                            hour: _reminderMinutes! ~/ 60,
                            minute: _reminderMinutes! % 60,
                          )
                        : const TimeOfDay(hour: 7, minute: 0),
                  );
                  if (picked != null) {
                    setState(() {
                      _reminderMinutes = picked.hour * 60 + picked.minute;
                    });
                  }
                },
              ),
              if (widget.existing != null && !isSystemWater)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active'),
                  value: _isActive,
                  onChanged: (v) => setState(() => _isActive = v),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving
                    ? 'Saving...'
                    : (widget.existing == null ? 'Create Habit' : 'Save Habit')),
              ),
              if (widget.existing != null && !isSystemWater) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: cs.error,
                    side: BorderSide(color: cs.error.withValues(alpha: 0.45)),
                  ),
                  onPressed: _saving
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Delete Habit?'),
                              content: Text(
                                'Delete "${widget.existing!.name}" and its completion history? This will sync to MithDB.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: cs.error),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await ref
                                .read(habitsRepositoryProvider)
                                .deleteHabit(widget.existing!.id);
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        },
                  icon: const Icon(LucideIcons.trash, size: 16),
                  label: const Text('Delete Habit'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(habitsRepositoryProvider);
    final catRepo = ref.read(categoryRepositoryProvider);
    final canonicalCat = await catRepo.ensureCategory(
      _catCtrl.text.trim().isEmpty ? 'General' : _catCtrl.text.trim(),
      iconName: _iconName,
      colorHex: _colorHex,
    );
    final targetVal = _habitType == 'measurable'
        ? int.parse(_targetCtrl.text.trim())
        : 1;

    if (widget.existing == null) {
      await repo.createHabit(
        name: _nameCtrl.text,
        description: _descCtrl.text,
        categoryName: canonicalCat,
        scheduleType: _scheduleType,
        scheduleDaysMask: _daysMask == 0 ? 127 : _daysMask,
        habitType: _habitType,
        targetValue: targetVal,
        unit: _unitCtrl.text,
        reminderTimeMinutes: _reminderMinutes,
        colorHex: _colorHex,
        iconName: _iconName,
      );
    } else {
      await repo.updateHabit(
        id: widget.existing!.id,
        name: _nameCtrl.text,
        description: _descCtrl.text,
        categoryName: canonicalCat,
        scheduleType: _scheduleType,
        scheduleDaysMask: _daysMask == 0 ? 127 : _daysMask,
        habitType: _habitType,
        targetValue: targetVal,
        unit: _unitCtrl.text,
        reminderTimeMinutes: _reminderMinutes,
        colorHex: _colorHex,
        iconName: _iconName,
        isArchived: !_isActive,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }
}

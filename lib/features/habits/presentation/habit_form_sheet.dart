import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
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
  static const _colors = [
    '#1565C0',
    '#0288D1',
    '#2E7D32',
    '#6A1B9A',
    '#E65100',
    '#C62828',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _catCtrl = TextEditingController(text: e?.categoryName ?? 'Health');
    _habitType = e?.habitType ?? 'binary';
    _targetCtrl = TextEditingController(text: '${e?.targetValue ?? 30}');
    _unitCtrl = TextEditingController(text: e?.unit ?? 'minutes');
    _scheduleType = e?.scheduleType ?? 'daily';
    _daysMask = e?.scheduleDaysMask ?? 127;
    _colorHex = e?.colorHex ?? '#1565C0';
    _iconName = e?.iconName ?? 'check_circle';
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
              Text(
                widget.existing == null ? 'New Habit' : 'Edit Habit',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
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
              const SizedBox(height: 12),
              if (!isSystemWater) ...[
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'binary',
                      label: Text('Binary (Done / Not)'),
                    ),
                    ButtonSegment(
                      value: 'measurable',
                      label: Text('Measurable Target'),
                    ),
                  ],
                  selected: {_habitType},
                  onSelectionChanged: (s) =>
                      setState(() => _habitType = s.first),
                ),
                const SizedBox(height: 12),
              ],
              if (_habitType == 'measurable') ...[
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _targetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Target'),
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
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description (Optional)',
                ),
              ),
              const SizedBox(height: 12),
              DynamicCategoryPicker(
                selectedCategory: _catCtrl.text,
                onSelected: (name) => setState(() => _catCtrl.text = name),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 112,
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: CategoryIcons.selectableIconNames.map((name) {
                      final selected = _iconName == name;
                      return ChoiceChip(
                        label: Icon(CategoryIcons.forName(name), size: 18),
                        selected: selected,
                        onSelected: (_) => setState(() => _iconName = name),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text('Colour', style: TextStyle(fontSize: 13)),
                  const Spacer(),
                  for (final hex in _colors)
                    GestureDetector(
                      onTap: () => setState(() => _colorHex = hex),
                      child: Container(
                        width: 26,
                        height: 26,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: BoxDecoration(
                          color: Color(int.parse('0xFF${hex.substring(1)}')),
                          shape: BoxShape.circle,
                          border: _colorHex == hex
                              ? Border.all(color: cs.onSurface, width: 2.5)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _scheduleType,
                decoration: const InputDecoration(labelText: 'Schedule'),
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('Daily')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                  DropdownMenuItem(value: 'custom', child: Text('Custom Days')),
                ],
                onChanged: (v) => setState(() {
                  _scheduleType = v ?? 'daily';
                  if (_scheduleType == 'daily') _daysMask = 127;
                }),
              ),
              if (_scheduleType != 'daily') ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: List.generate(7, (idx) {
                    final bit = 1 << idx;
                    final selected = (_daysMask & bit) != 0;
                    return FilterChip(
                      label: Text(_dayLabels[idx]),
                      selected: selected,
                      onSelected: (v) {
                        setState(() {
                          if (v) {
                            _daysMask |= bit;
                          } else {
                            _daysMask &= ~bit;
                          }
                        });
                      },
                    );
                  }),
                ),
              ],
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Daily Reminder'),
                subtitle: Text(_reminderMinutes == null
                    ? 'Off'
                    : TimeOfDay(
                        hour: _reminderMinutes! ~/ 60,
                        minute: _reminderMinutes! % 60,
                      ).format(context)),
                trailing: _reminderMinutes != null
                    ? IconButton(
                        icon: const Icon(Icons.clear),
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

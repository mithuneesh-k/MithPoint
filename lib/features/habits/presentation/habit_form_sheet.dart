import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/icon_color_picker.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../../core/widgets/pillar_radar_card.dart';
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
  late String _pillar;
  late String _habitType; // binary, measurable
  late String _scheduleType;
  late int _daysMask;
  late int _reminderDaysMask;
  late int _tier;
  String? _habitGroupId;
  late bool _isGroupParent;
  String? _stackAnchorHabitId;
  late TextEditingController _stackCueCtrl;
  late TextEditingController _intervalDaysCtrl;
  late String _colorHex;
  late String _iconName;
  late bool _isActive;
  int? _reminderMinutes;
  bool _saving = false;
  List<Habit> _allHabits = const [];

  static const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _unitPresets = ['minutes', 'pages', 'reps', 'km', 'ml', 'steps'];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final initialCat = e?.categoryName ?? 'Fitness';
    _pillar = MithPillars.resolveFromName(initialCat) ?? (e == null ? 'Body' : '');
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _catCtrl = TextEditingController(text: initialCat);
    _habitType = e?.habitType ?? 'binary';
    _targetCtrl = TextEditingController(text: '${e?.targetValue ?? 30}');
    _unitCtrl = TextEditingController(text: e?.unit ?? 'minutes');
    _scheduleType = e?.scheduleType ?? 'daily';
    _daysMask = e?.scheduleDaysMask ?? 127;
    _reminderDaysMask = e?.reminderDaysMask ?? 127;
    _tier = (e?.tier ?? 1).clamp(1, 3);
    _habitGroupId = e?.habitGroupId;
    _isGroupParent = e?.isGroupParent ?? false;
    _stackAnchorHabitId = e?.stackAnchorHabitId;
    _stackCueCtrl = TextEditingController(text: e?.stackCueText ?? '');
    final initialInterval = _scheduleType.startsWith('interval:')
        ? (int.tryParse(_scheduleType.split(':').last) ?? 2)
        : 7;
    _intervalDaysCtrl = TextEditingController(text: '$initialInterval');
    _colorHex = _pillar.isNotEmpty
        ? MithPillars.hexFor(_pillar)
        : (e?.colorHex ?? '#EAB308');
    _iconName = e?.iconName ?? CategoryIcons.defaultForCategory(initialCat, pillar: _pillar);
    _isActive = !(e?.isArchived ?? false);
    _reminderMinutes = e?.reminderTimeMinutes;
    Future.microtask(() async {
      final list = await ref.read(habitsRepositoryProvider).watchHabits().first;
      if (mounted) setState(() => _allHabits = list);
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _catCtrl.dispose();
    _targetCtrl.dispose();
    _unitCtrl.dispose();
    _stackCueCtrl.dispose();
    _intervalDaysCtrl.dispose();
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
              Text(
                'Life Pillar',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              StreamBuilder<List<LifeCategory>>(
                stream: ref.watch(categoryRepositoryProvider).watchCategories(),
                builder: (context, snap) {
                  final categories = snap.data ?? const [];
                  final brightness = Theme.of(context).brightness;
                  final effectivePillar = _pillar.isNotEmpty
                      ? _pillar
                      : (PillarAnalyticsEngine.resolvePillar(
                              _catCtrl.text, categories) ??
                          '');
                  final subcats = effectivePillar.isEmpty
                      ? const <LifeCategory>[]
                      : categories.where((c) {
                          final p = c.pillar.trim().isNotEmpty
                              ? c.pillar.trim()
                              : (MithPillars.resolveFromName(c.name) ?? '');
                          return p.toLowerCase() ==
                              effectivePillar.toLowerCase();
                        }).toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: MithPillars.all.map((p) {
                          final active = effectivePillar == p.name;
                          return ChoiceChip(
                            showCheckmark: false,
                            selected: active,
                            selectedColor: p.badgeBg(brightness),
                            backgroundColor: cs.surface,
                            side: BorderSide(
                              color: active
                                  ? p.ringColor
                                  : p.badgeBorder(brightness),
                              width: active ? 1.6 : 1.0,
                            ),
                            avatar: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: p.dotColor,
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: p.ringColor, width: 1.2),
                              ),
                            ),
                            label: Text(
                              p.name,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: p.badgeText(brightness),
                              ),
                            ),
                            onSelected: isSystemWater
                                ? null
                                : (_) {
                                    setState(() {
                                      _pillar = p.name;
                                      _colorHex = MithPillars.hexFor(p.name);
                                      final pillarCats = categories.where((c) {
                                        final cp = c.pillar.trim().isNotEmpty
                                            ? c.pillar.trim()
                                            : (MithPillars.resolveFromName(
                                                    c.name) ??
                                                '');
                                        return cp.toLowerCase() ==
                                            p.name.toLowerCase();
                                      }).toList();
                                      final firstNonRoot =
                                          pillarCats.cast<LifeCategory?>().firstWhere(
                                                (c) =>
                                                    c!.name.toLowerCase() !=
                                                    p.name.toLowerCase(),
                                                orElse: () => null,
                                              );
                                      final nextCat =
                                          firstNonRoot?.name ?? p.name;
                                      _catCtrl.text = nextCat;
                                      _iconName = CategoryIcons.defaultForCategory(
                                        nextCat,
                                        pillar: p.name,
                                      );
                                    });
                                  },
                          );
                        }).toList(),
                      ),
                      if (effectivePillar.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          '$effectivePillar Category',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final c in subcats)
                              ChoiceChip(
                                showCheckmark: false,
                                selected: _catCtrl.text.trim().toLowerCase() ==
                                    c.name.toLowerCase(),
                                selectedColor: MithPillars.byName(effectivePillar)
                                    .badgeBg(brightness),
                                label: Text(
                                  c.name,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onSelected: isSystemWater
                                    ? null
                                    : (_) => setState(() {
                                          _catCtrl.text = c.name;
                                          _iconName = c.iconName.isNotEmpty
                                              ? c.iconName
                                              : CategoryIcons.defaultForCategory(
                                                  c.name,
                                                  pillar: effectivePillar,
                                                );
                                        }),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      DynamicCategoryPicker(
                        selectedCategory: _catCtrl.text,
                        label: 'Category',
                        onSelected: (name) => setState(() {
                          _catCtrl.text = name;
                          final rp = PillarAnalyticsEngine.resolvePillar(
                              name, categories);
                          if (rp != null) {
                            _pillar = rp;
                            _colorHex = MithPillars.hexFor(rp);
                          }
                          _iconName = CategoryIcons.defaultForCategory(
                            name,
                            pillar: rp,
                          );
                        }),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              IconAndColorSelectorRow(
                iconName: _iconName,
                colorHex: _colorHex,
                onIconChanged: (v) => setState(() => _iconName = v),
                onColorChanged: (v) => setState(() => _colorHex = v),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Schedule',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ChoiceChip(
                    label: const Text('Every Day'),
                    selected: _scheduleType == 'daily',
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      _scheduleType = 'daily';
                      _daysMask = 127;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Weekdays'),
                    selected: _scheduleType == 'weekly' && _daysMask == 31,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      _scheduleType = 'weekly';
                      _daysMask = 31;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Custom Days'),
                    selected: _scheduleType == 'custom' ||
                        (_scheduleType == 'weekly' && _daysMask != 31),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _scheduleType = 'custom'),
                  ),
                  ChoiceChip(
                    label: const Text('Every N Days'),
                    selected: _scheduleType.startsWith('interval:'),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      final n = int.tryParse(_intervalDaysCtrl.text.trim()) ?? 7;
                      _scheduleType = 'interval:${n < 1 ? 1 : n}';
                    }),
                  ),
                ],
              ),
              if (_scheduleType.startsWith('interval:')) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Repeat every ',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    SizedBox(
                      width: 72,
                      child: TextFormField(
                        controller: _intervalDaysCtrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) {
                          final n = int.tryParse(v.trim()) ?? 1;
                          _scheduleType = 'interval:${n < 1 ? 1 : n}';
                        },
                      ),
                    ),
                    const Text(' days (e.g. every 25 days)',
                        style: TextStyle(fontSize: 13)),
                  ],
                ),
              ] else if (_scheduleType != 'daily') ...[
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
              if (_reminderMinutes != null) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(7, (idx) {
                      final bit = 1 << idx;
                      final sel = (_reminderDaysMask & bit) != 0;
                      return GestureDetector(
                        onTap: () => setState(() {
                          if (sel) {
                            _reminderDaysMask &= ~bit;
                          } else {
                            _reminderDaysMask |= bit;
                          }
                        }),
                        child: Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: sel ? cs.primary : cs.surfaceContainerLow,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: sel ? cs.primary : cs.outlineVariant,
                            ),
                          ),
                          child: Text(
                            _dayLabels[idx],
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: sel ? Colors.white : cs.onSurface,
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Habit Tier (Priority)',
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final entry in const [
                    (1, 'I · Primary'),
                    (2, 'II · Secondary'),
                    (3, 'III · Tertiary'),
                  ])
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: entry.$1 < 3 ? 6 : 0),
                        child: ChoiceChip(
                          label: Text(entry.$2, style: const TextStyle(fontSize: 11)),
                          selected: _tier == entry.$1,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() => _tier = entry.$1),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    'Habit Group',
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _createNewGroupDialog,
                    icon: const Icon(LucideIcons.folder_plus, size: 15),
                    label: const Text('New Group'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                isExpanded: true,
                value: _isGroupParent ? '__PARENT__' : (_habitGroupId ?? ''),
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Standalone habit')),
                  const DropdownMenuItem(
                    value: '__PARENT__',
                    child: Text('This habit is a Group Parent'),
                  ),
                  ..._allHabits
                      .where((h) => h.isGroupParent && h.id != widget.existing?.id)
                      .map((p) => DropdownMenuItem(
                            value: p.id,
                            child: Text('Group: ${p.name}'),
                          )),
                ],
                onChanged: (v) {
                  setState(() {
                    if (v == '__PARENT__') {
                      _isGroupParent = true;
                      _habitGroupId = null;
                    } else if (v == null || v.isEmpty) {
                      _isGroupParent = false;
                      _habitGroupId = null;
                    } else {
                      _isGroupParent = false;
                      _habitGroupId = v;
                    }
                  });
                },
              ),
              const SizedBox(height: 10),
              Text(
                'Habit Stacking (Atomic Habits)',
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                isExpanded: true,
                value: _stackAnchorHabitId ?? '',
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'After I complete...',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('None')),
                  ..._allHabits
                      .where((h) => h.id != widget.existing?.id)
                      .map((h) => DropdownMenuItem(
                            value: h.id,
                            child: Text('After: ${h.name}'),
                          )),
                ],
                onChanged: (v) => setState(
                  () => _stackAnchorHabitId = (v == null || v.isEmpty) ? null : v,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _stackCueCtrl,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Or custom daily cue (e.g. After brushing teeth)',
                  border: OutlineInputBorder(),
                ),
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

  Future<void> _createNewGroupDialog() async {
    final ctrl = TextEditingController();
    final createdName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Habit Group'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Group Name (e.g. Morning Routine, Fitness)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = ctrl.text.trim();
              if (v.isNotEmpty) Navigator.pop(ctx, v);
            },
            child: const Text('Create Group'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (createdName == null || createdName.isEmpty) return;
    final repo = ref.read(habitsRepositoryProvider);
    final newId = await repo.createHabit(
      name: createdName,
      categoryName: _catCtrl.text.trim().isEmpty ? 'Life' : _catCtrl.text.trim(),
      isGroupParent: true,
      colorHex: _colorHex,
      iconName: _iconName,
      tier: _tier,
    );
    final refreshed = await repo.watchHabits().first;
    if (!mounted) return;
    setState(() {
      _allHabits = refreshed;
      _isGroupParent = false;
      _habitGroupId = newId;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(habitsRepositoryProvider);
    final catRepo = ref.read(categoryRepositoryProvider);
    final canonicalCat = await catRepo.ensureCategory(
      _catCtrl.text.trim().isEmpty
          ? (_pillar.isNotEmpty ? _pillar : 'Life')
          : _catCtrl.text.trim(),
      iconName: _iconName,
      colorHex: _colorHex,
      pillar: _pillar.isNotEmpty ? _pillar : null,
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
        reminderDaysMask: _reminderDaysMask == 0 ? 127 : _reminderDaysMask,
        tier: _tier,
        habitGroupId: _habitGroupId,
        isGroupParent: _isGroupParent,
        stackAnchorHabitId: _stackAnchorHabitId,
        stackCueText: _stackCueCtrl.text,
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
        reminderDaysMask: _reminderDaysMask == 0 ? 127 : _reminderDaysMask,
        tier: _tier,
        habitGroupId: _habitGroupId,
        isGroupParent: _isGroupParent,
        stackAnchorHabitId: _stackAnchorHabitId,
        stackCueText: _stackCueCtrl.text,
        colorHex: _colorHex,
        iconName: _iconName,
        isArchived: !_isActive,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }
}

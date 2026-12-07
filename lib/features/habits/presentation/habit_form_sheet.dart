import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';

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
  static const _icons = [
    ('check_circle', Icons.check_circle_rounded),
    ('water_drop', Icons.water_drop_rounded),
    ('fitness_center', Icons.fitness_center_rounded),
    ('self_improvement', Icons.self_improvement_rounded),
    ('menu_book', Icons.menu_book_rounded),
    ('code', Icons.code_rounded),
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

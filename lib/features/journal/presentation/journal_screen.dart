import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/empty_state.dart';
import '../../export/data/export_service.dart';
import '../../export/presentation/export_centre_screen.dart';
import '../../finance/presentation/transaction_form_sheet.dart';
import '../../habits/data/habits_repository.dart';
import '../../learnings/presentation/learning_library_screen.dart';
import '../../learnings/presentation/save_learning_screen.dart';
import '../../lifestyle/presentation/clothing_sheets.dart';
import '../../lifestyle/presentation/food_sheets.dart';
import '../../people/presentation/contact_profile_screen.dart';
import '../data/journal_repository.dart';

class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key, this.onOpenHabits, this.onOpenFocus, this.onOpenCalendar});

  final VoidCallback? onOpenHabits;
  final VoidCallback? onOpenFocus;
  final VoidCallback? onOpenCalendar;

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  bool _historyMode = false;
  String _search = '';
  final Set<String> _dismissedContactIds = {};
  List<Contact> _nameSuggestions = const [];

  static const List<IconData> _moodIcons = [
    Icons.sentiment_very_dissatisfied_rounded,
    Icons.sentiment_very_dissatisfied_outlined,
    Icons.sentiment_dissatisfied_rounded,
    Icons.sentiment_dissatisfied_outlined,
    Icons.sentiment_neutral_rounded,
    Icons.sentiment_neutral_outlined,
    Icons.sentiment_satisfied_rounded,
    Icons.sentiment_satisfied_alt_rounded,
    Icons.sentiment_very_satisfied_outlined,
    Icons.sentiment_very_satisfied_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final dateKey = ref.watch(selectedDateKeyProvider);
    final journalRepo = ref.watch(journalRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final lifestyleRepo = ref.watch(lifestyleRepositoryProvider);
    final financeRepo = ref.watch(financeRepositoryProvider);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final calRepo = ref.watch(calendarRepositoryProvider);
    final learningRepo = ref.watch(learningRepositoryProvider);
    final peopleRepo = ref.watch(peopleRepositoryProvider);
    final disabledModules = ref.watch(disabledJournalModulesProvider);
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_historyMode ? 'Journal History' : 'Daily Journal'),
        actions: [
          IconButton(
            tooltip: 'Mood & Energy Trends',
            icon: const Icon(Icons.show_chart_rounded),
            onPressed: () => _showTrendsSheet(context, journalRepo),
          ),
          IconButton(
            tooltip: _historyMode ? 'Daily View' : 'Browse History',
            icon: Icon(_historyMode
                ? Icons.today_rounded
                : Icons.history_edu_rounded),
            onPressed: () => setState(() => _historyMode = !_historyMode),
          ),
          IconButton(
            tooltip: 'Copy Daily Entry',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () => _copyDayToClipboard(context, dateKey),
          ),
          IconButton(
            tooltip: 'Export Centre',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ExportCentreScreen()),
            ),
          ),
        ],
      ),
      body: _historyMode
          ? _HistoryView(
              repo: journalRepo,
              search: _search,
              onSearchChanged: (v) => setState(() => _search = v),
              onSelectDate: (dk) {
                ref.read(selectedDateKeyProvider.notifier).state = dk;
                setState(() => _historyMode = false);
              },
            )
          : StreamBuilder<JournalEntry?>(
              stream: journalRepo.watchDailyEntry(dateKey),
              builder: (context, entrySnap) {
                final entry = entrySnap.data;
                final learnings = entry != null
                    ? JournalRepository.decodeStringList(entry.learningsJson)
                    : const <String>[];

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                  children: [
                    _DateNavBar(
                      dateKey: dateKey,
                      onChanged: (next) =>
                          ref.read(selectedDateKeyProvider.notifier).state =
                              next,
                    ),
                    const SizedBox(height: 10),

                    // Gentle incomplete indicators (never blocking)
                    _IncompleteStrip(
                      entry: entry,
                      learnings: learnings,
                    ),
                    const SizedBox(height: 12),

                    // A. TODAY PARAGRAPH + PEOPLE LINKS & CONTACT RECOGNITION
                    _TodayParagraphCard(
                      key: ValueKey('today_$dateKey'),
                      dateKey: dateKey,
                      initialText: entry?.contentMarkdown ?? '',
                      onSave: (text) async {
                        await journalRepo.saveDailyEntry(
                          dateKey: dateKey,
                          todayParagraph: text,
                        );
                        final linked = await peopleRepo
                            .watchContactsForJournalDate(dateKey)
                            .first;
                        final excluded = {
                          ...linked.map((c) => c.id),
                          ..._dismissedContactIds,
                        };
                        final suggestions = await peopleRepo.findNameSuggestions(
                          text: text,
                          excludeContactIds: excluded,
                        );
                        if (mounted) {
                          setState(() => _nameSuggestions = suggestions);
                        }
                      },
                    ),
                    if (_nameSuggestions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Card(
                        color: cs.secondaryContainer.withValues(alpha: 0.6),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final s in _nameSuggestions.take(2))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${s.fullName} — Is this the ${s.fullName.split(' ').first} in your contacts?',
                                          style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () async {
                                          await peopleRepo
                                              .linkContactToJournalDate(
                                                  dateKey, s.id);
                                          setState(() => _nameSuggestions
                                              .removeWhere((c) => c.id == s.id));
                                        },
                                        child: const Text('Link'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            _pickContactForJournal(
                                                context, dateKey),
                                        child: const Text('Other'),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.close, size: 16),
                                        onPressed: () {
                                          setState(() {
                                            _dismissedContactIds.add(s.id);
                                            _nameSuggestions.removeWhere(
                                                (c) => c.id == s.id);
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    StreamBuilder<List<Contact>>(
                      stream: peopleRepo.watchContactsForJournalDate(dateKey),
                      builder: (context, peopleSnap) {
                        final linked = peopleSnap.data ?? const [];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.people_outline_rounded,
                                        size: 18),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text('People',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w700)),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => _pickContactForJournal(
                                          context, dateKey),
                                      icon: const Icon(Icons.add_rounded,
                                          size: 16),
                                      label: const Text('Link'),
                                    ),
                                  ],
                                ),
                                if (linked.isNotEmpty)
                                  Wrap(
                                    spacing: 6,
                                    children: linked
                                        .map((c) => InputChip(
                                              avatar: CircleAvatar(
                                                child: Text(
                                                    c.fullName[0].toUpperCase(),
                                                    style: const TextStyle(
                                                        fontSize: 11)),
                                              ),
                                              label: Text(c.fullName),
                                              onPressed: () =>
                                                  Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      ContactProfileScreen(
                                                          contactId: c.id),
                                                ),
                                              ),
                                              onDeleted: () => peopleRepo
                                                  .unlinkContactFromJournalDate(
                                                      dateKey, c.id),
                                            ))
                                        .toList(),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    // E & F. MOOD & ENERGY TRACKERS
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text('Mood',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15.5)),
                                const Spacer(),
                                Text(
                                  entry?.mood != null
                                      ? '${entry!.mood}/10'
                                      : 'Not set',
                                  style: TextStyle(
                                      color: cs.primary,
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: List.generate(10, (i) {
                                final score = i + 1;
                                final selected = entry?.mood == score;
                                return GestureDetector(
                                  onTap: () => journalRepo.saveDailyEntry(
                                    dateKey: dateKey,
                                    mood: score,
                                  ),
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 140),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? cs.primaryContainer
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      border: selected
                                          ? Border.all(
                                              color: cs.primary, width: 1.5)
                                          : null,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _moodIcons[i],
                                          size: selected ? 20 : 17,
                                          color: selected
                                              ? cs.primary
                                              : cs.onSurfaceVariant,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$score',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: selected
                                                ? cs.primary
                                                : cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                const Text('Energy',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15.5)),
                                const Spacer(),
                                Text(
                                  entry?.energy != null
                                      ? '${entry!.energy} / 10'
                                      : 'Not set',
                                  style: TextStyle(
                                      color: cs.primary,
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: List.generate(10, (i) {
                                final val = i + 1;
                                final filled =
                                    entry?.energy != null && val <= entry!.energy!;
                                return Expanded(
                                  child: GestureDetector(
                                    onTap: () => journalRepo.saveDailyEntry(
                                      dateKey: dateKey,
                                      energy: val,
                                    ),
                                    child: Container(
                                      height: 22,
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 2),
                                      decoration: BoxDecoration(
                                        color: filled
                                            ? Color.lerp(
                                                cs.primary.withValues(alpha: 0.45),
                                                cs.primary,
                                                val / 10,
                                              )
                                            : cs.surfaceContainerHighest
                                                .withValues(alpha: 0.6),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // D. DAILY ESSENTIALS (Food, Water, Sleep, Clothing)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Daily Essentials',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => SizedBox(
                                      height:
                                          MediaQuery.of(context).size.height *
                                              0.75,
                                      child: const FoodLibrarySheet(),
                                    ),
                                  ),
                                  child: const Text('Food Library'),
                                ),
                              ],
                            ),
                            const Divider(height: 20),

                            // Water (Synced 1:1 with Water Target habit)
                            StreamBuilder<WaterStatus>(
                              stream: habitsRepo.watchWaterStatus(dateKey),
                              builder: (context, waterSnap) {
                                final w = waterSnap.data ??
                                    const WaterStatus(
                                      consumedMl: 0,
                                      targetMl: 3000,
                                      isTargetReached: false,
                                    );
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.water_drop_rounded,
                                            size: 18, color: cs.primary),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Water: ${w.consumedMl} / ${w.targetMl} ml',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          tooltip: 'Configure Target',
                                          icon: const Icon(Icons.tune_rounded,
                                              size: 18),
                                          onPressed: () => _editWaterTarget(
                                              context, habitsRepo, w.targetMl),
                                        ),
                                      ],
                                    ),
                                    LinearProgressIndicator(
                                      value: w.ratio,
                                      borderRadius: BorderRadius.circular(8),
                                      minHeight: 8,
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      children: [
                                        for (final ml in ref
                                            .watch(preferencesServiceProvider)
                                            .waterServingSizes)
                                          ActionChip(
                                            label: Text('+$ml ml'),
                                            onPressed: () => habitsRepo
                                                .addWater(dateKey, ml),
                                          ),
                                        ActionChip(
                                          label: const Text('Custom'),
                                          onPressed: () => _customWaterDialog(
                                              context,
                                              habitsRepo,
                                              dateKey,
                                              w.consumedMl),
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                            const Divider(height: 24),

                            // Sleep & Wake-up
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _pickTime(
                                      context,
                                      initialMinutes: entry?.wakeUpTimeMinutes,
                                      onPicked: (mins) =>
                                          journalRepo.saveDailyEntry(
                                        dateKey: dateKey,
                                        wakeUpTimeMinutes: mins,
                                      ),
                                    ),
                                    icon: const Icon(Icons.wb_sunny_outlined,
                                        size: 18),
                                    label: Text(
                                      'Wake: ${JournalRepository.formatMinutesOfDay(entry?.wakeUpTimeMinutes)}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _pickTime(
                                      context,
                                      initialMinutes: entry?.sleepTimeMinutes,
                                      onPicked: (mins) =>
                                          journalRepo.saveDailyEntry(
                                        dateKey: dateKey,
                                        sleepTimeMinutes: mins,
                                      ),
                                    ),
                                    icon: const Icon(Icons.bedtime_outlined,
                                        size: 18),
                                    label: Text(
                                      'Sleep: ${JournalRepository.formatMinutesOfDay(entry?.sleepTimeMinutes)}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),

                            // Food (Breakfast, Lunch, Dinner, Snacks)
                            StreamBuilder<List<DailyFoodLog>>(
                              stream:
                                  lifestyleRepo.watchFoodLogsForDate(dateKey),
                              builder: (context, foodSnap) {
                                final logs = foodSnap.data ?? const [];
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final meal in const [
                                      ('breakfast', 'Breakfast'),
                                      ('lunch', 'Lunch'),
                                      ('dinner', 'Dinner'),
                                      ('snacks', 'Snacks'),
                                    ])
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(meal.$2,
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600)),
                                                const Spacer(),
                                                TextButton.icon(
                                                  onPressed: () =>
                                                      showModalBottomSheet(
                                                    context: context,
                                                    isScrollControlled: true,
                                                    builder: (_) => SizedBox(
                                                      height: MediaQuery.of(
                                                                  context)
                                                              .size
                                                              .height *
                                                          0.75,
                                                      child:
                                                          FoodMealPickerSheet(
                                                        dateKey: dateKey,
                                                        mealCategory: meal.$1,
                                                      ),
                                                    ),
                                                  ),
                                                  icon: const Icon(
                                                      Icons.add_rounded,
                                                      size: 16),
                                                  label: const Text('Add'),
                                                ),
                                              ],
                                            ),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: logs
                                                  .where((l) =>
                                                      l.mealCategory == meal.$1)
                                                  .map((l) => InputChip(
                                                        label: Text(l
                                                                .quantityNote
                                                                .isNotEmpty
                                                            ? '${l.foodName} (${l.quantityNote})'
                                                            : l.foodName),
                                                        onDeleted: () =>
                                                            lifestyleRepo
                                                                .removeFoodLog(
                                                                    l.id),
                                                      ))
                                                  .toList(),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                            const Divider(height: 20),

                            // Clothing (Tops & Bottoms)
                            StreamBuilder<List<ClothingItem>>(
                              stream: lifestyleRepo
                                  .watchWornClothingForDate(dateKey),
                              builder: (context, clothSnap) {
                                final worn = clothSnap.data ?? const [];
                                final tops = worn
                                    .where((c) => c.collection == 'tops')
                                    .toList();
                                final bottoms = worn
                                    .where((c) => c.collection == 'bottoms')
                                    .toList();

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Clothing',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: () =>
                                                showModalBottomSheet(
                                              context: context,
                                              isScrollControlled: true,
                                              builder: (_) => SizedBox(
                                                height: MediaQuery.of(context)
                                                        .size
                                                        .height *
                                                    0.75,
                                                child: ClothingLibrarySheet(
                                                  selectForDateKey: dateKey,
                                                  initialCollection: 'tops',
                                                ),
                                              ),
                                            ),
                                            icon: const Icon(
                                                Icons.checkroom_rounded,
                                                size: 18),
                                            label: Text(
                                              tops.isEmpty
                                                  ? 'Select Tops'
                                                  : tops
                                                      .map((e) => e.name)
                                                      .join(', '),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: () =>
                                                showModalBottomSheet(
                                              context: context,
                                              isScrollControlled: true,
                                              builder: (_) => SizedBox(
                                                height: MediaQuery.of(context)
                                                        .size
                                                        .height *
                                                    0.75,
                                                child: ClothingLibrarySheet(
                                                  selectForDateKey: dateKey,
                                                  initialCollection: 'bottoms',
                                                ),
                                              ),
                                            ),
                                            icon: const Icon(
                                                Icons.accessibility_new_rounded,
                                                size: 18),
                                            label: Text(
                                              bottoms.isEmpty
                                                  ? 'Select Bottoms'
                                                  : bottoms
                                                      .map((e) => e.name)
                                                      .join(', '),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // G. HABITS SUMMARY (Automatic from HabitsRepository)
                    if (!disabledModules.contains('habits'))
                      StreamBuilder<List<HabitStats>>(
                        stream: habitsRepo.watchHabitsWithStats(dateKey),
                        builder: (context, snap) {
                          final stats = snap.data ?? const [];
                          final completed = stats
                              .where((s) => s.completedToday)
                              .toList();
                          final incomplete = stats
                              .where((s) => !s.completedToday)
                              .toList();
                          final pct = stats.isEmpty
                              ? 0
                              : ((completed.length / stats.length) * 100)
                                  .round();
                          final water = stats
                              .where((s) => s.habit.isSystemWater)
                              .firstOrNull;

                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Text('Habits Summary',
                                            style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15.5)),
                                      ),
                                      Text(
                                        '${completed.length}/${stats.length} ($pct%)',
                                        style: TextStyle(
                                            color: cs.primary,
                                            fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                  if (water != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Water Target: ${water.todayProgress} / ${water.habit.targetValue} ${water.habit.unit}',
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                  if (completed.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: completed
                                          .map((s) => ActionChip(
                                                avatar: const Icon(
                                                    Icons.check_circle_rounded,
                                                    size: 16),
                                                label: Text(s.habit.name),
                                                onPressed: () => habitsRepo
                                                    .toggleHabitCompletion(
                                                  habitId: s.habit.id,
                                                  dateKey: dateKey,
                                                ),
                                              ))
                                          .toList(),
                                    ),
                                  ],
                                  if (incomplete.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: incomplete
                                          .map((s) => ActionChip(
                                                avatar: const Icon(
                                                    Icons.circle_outlined,
                                                    size: 16),
                                                label: Text(s.habit.name),
                                                onPressed: () => habitsRepo
                                                    .toggleHabitCompletion(
                                                  habitId: s.habit.id,
                                                  dateKey: dateKey,
                                                ),
                                              ))
                                          .toList(),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 12),

                    // H. FINANCE SUMMARY (Automatic from FinanceRepository)
                    if (!disabledModules.contains('finance'))
                      StreamBuilder<List<FinanceCategory>>(
                        stream: financeRepo.watchCategories(includeHidden: true),
                        builder: (context, catSnap) {
                          final cats = {
                            for (final c
                                in (catSnap.data ?? const <FinanceCategory>[]))
                              c.id: c.name
                          };
                          return StreamBuilder<List<Transaction>>(
                            stream: financeRepo.watchTransactions(
                                dateKey: dateKey),
                            builder: (context, txSnap) {
                              final txs = txSnap.data ?? const [];
                              final sum = financeRepo.summarize(txs);
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text('Finance Summary',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15.5)),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          _FinPill(
                                              label: 'Income',
                                              val:
                                                  '+₹${(sum.incomeMinor / 100).toStringAsFixed(0)}'),
                                          _FinPill(
                                              label: 'Expense',
                                              val:
                                                  '-₹${(sum.expenseMinor / 100).toStringAsFixed(0)}'),
                                          _FinPill(
                                              label: 'Net',
                                              val:
                                                  '₹${(sum.netMinor / 100).toStringAsFixed(0)}'),
                                        ],
                                      ),
                                      if (txs.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        for (final tx in txs)
                                          ListTile(
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                            onTap: () => showModalBottomSheet(
                                              context: context,
                                              isScrollControlled: true,
                                              builder: (_) =>
                                                  TransactionFormSheet(
                                                      existing: tx),
                                            ),
                                            title: Text(tx.title,
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            subtitle: Text(
                                                '${cats[tx.categoryId] ?? tx.type} • ${tx.paymentMethod}'),
                                            trailing: Text(
                                              '${tx.type == 'expense' ? '-' : '+'}₹${(tx.amountMinor / 100).toStringAsFixed(0)}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    const SizedBox(height: 12),

                    // I. FOCUS & CALENDAR SUMMARY
                    if (!disabledModules.contains('focus') ||
                        !disabledModules.contains('calendar'))
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Focus & Calendar',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15.5)),
                              if (!disabledModules.contains('focus'))
                                StreamBuilder<List<FocusSession>>(
                                  stream:
                                      focusRepo.watchSessions(dateKey: dateKey),
                                  builder: (context, snap) {
                                    final sessions = snap.data ?? const [];
                                    final totalMins = sessions.fold<int>(
                                            0,
                                            (s, e) =>
                                                s + e.actualDurationSeconds) ~/
                                        60;
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const SizedBox(height: 8),
                                        InkWell(
                                          onTap: widget.onOpenFocus,
                                          child: Text(
                                            'Focus: ${totalMins}m across ${sessions.length} sessions',
                                            style: TextStyle(
                                                color: cs.primary,
                                                fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        for (final s in sessions)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 4),
                                            child: Text(
                                              '• ${s.label} (${(s.actualDurationSeconds / 60).round()}m, ${s.sessionType})',
                                              style: TextStyle(
                                                  color: cs.onSurfaceVariant,
                                                  fontSize: 13),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              if (!disabledModules.contains('calendar'))
                                StreamBuilder<List<CalendarEvent>>(
                                  stream:
                                      calRepo.watchEventsForDate(dateKey),
                                  builder: (context, snap) {
                                    final events = snap.data ?? const [];
                                    if (events.isEmpty) {
                                      return const SizedBox.shrink();
                                    }
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const SizedBox(height: 10),
                                        InkWell(
                                          onTap: widget.onOpenCalendar,
                                          child: Text(
                                            'Calendar Events (${events.length})',
                                            style: TextStyle(
                                                color: cs.primary,
                                                fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        for (final e in events)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 4),
                                            child: Text(
                                              '• ${e.title} (${e.isAllDay ? 'All day' : DateFormat('h:mm a').format(tz.toLocal(e.startTime))})',
                                              style: TextStyle(
                                                  color: cs.onSurfaceVariant,
                                                  fontSize: 13),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),

                    // J. LEARNINGS (Final Section: Text + Saved Learning Links)
                    _StringListCard(
                      title: 'Learnings',
                      subtitle: 'Things learned & saved resources',
                      emptyHint: 'No learnings added yet.',
                      items: learnings,
                      allowReorder: false,
                      extraAction: TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                SaveLearningScreen(dateKey: dateKey),
                          ),
                        ),
                        icon: const Icon(Icons.add_link_rounded, size: 16),
                        label: const Text('Save Link'),
                      ),
                      footer: StreamBuilder<List<LearningResource>>(
                        stream: learningRepo.watchForDate(dateKey),
                        builder: (context, lSnap) {
                          final links = lSnap.data ?? const [];
                          if (links.isEmpty) return const SizedBox.shrink();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Divider(height: 18),
                              Row(
                                children: [
                                  const Text('Saved Links',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13)),
                                  const Spacer(),
                                  TextButton(
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const LearningLibraryScreen()),
                                    ),
                                    child: const Text('Library'),
                                  ),
                                ],
                              ),
                              for (final r in links)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading:
                                      const Icon(Icons.link_rounded, size: 18),
                                  title: Text(
                                    r.title.isNotEmpty ? r.title : r.url,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    r.notes.isNotEmpty
                                        ? '${r.sourceDomain} • ${r.notes}'
                                        : '${r.sourceDomain} • ${r.category}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Edit Notes',
                                    icon: const Icon(Icons.edit_outlined,
                                        size: 16),
                                    onPressed: () =>
                                        Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            SaveLearningScreen(existing: r),
                                      ),
                                    ),
                                  ),
                                  onTap: () async {
                                    final uri = Uri.tryParse(r.url);
                                    if (uri != null) {
                                      await launchUrl(uri,
                                          mode: LaunchMode.externalApplication);
                                    }
                                  },
                                ),
                            ],
                          );
                        },
                      ),
                      onChanged: (next) => journalRepo.saveDailyEntry(
                        dateKey: dateKey,
                        learnings: next,
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Future<void> _pickContactForJournal(
      BuildContext context, String dateKey) async {
    final peopleRepo = ref.read(peopleRepositoryProvider);
    final contacts = await peopleRepo.getAllActiveContacts();
    if (!context.mounted) return;
    if (contacts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No contacts yet. Add people in More → People.')),
      );
      return;
    }
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          Text('Link Person to $dateKey',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final c in contacts)
            ListTile(
              leading: CircleAvatar(child: Text(c.fullName[0].toUpperCase())),
              title: Text(c.fullName),
              subtitle: c.relationshipCategory.isNotEmpty
                  ? Text(c.relationshipCategory)
                  : null,
              onTap: () async {
                await peopleRepo.linkContactToJournalDate(dateKey, c.id);
                if (ctx.mounted) Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  Future<void> _copyDayToClipboard(BuildContext context, String dateKey) async {
    final service = ExportCentreService(
      db: ref.read(appDatabaseProvider),
      journalRepo: ref.read(journalRepositoryProvider),
      habitsRepo: ref.read(habitsRepositoryProvider),
      lifestyleRepo: ref.read(lifestyleRepositoryProvider),
    );
    final dt = TimezoneService.instance.parseDateKey(dateKey);
    final md = await service.generateExport(
      startDate: dt,
      endDate: dt,
      sections: ExportSection.values.toSet(),
      format: ExportFormat.markdown,
    );

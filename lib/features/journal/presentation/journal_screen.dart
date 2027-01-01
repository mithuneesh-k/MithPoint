import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/location_weather_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../export/data/export_service.dart';
import '../../export/presentation/export_centre_screen.dart';
import '../../ai/presentation/ai_assistant_sheet.dart';
import '../../finance/presentation/finance_screen.dart';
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
  bool _fetchingLocWeather = false;
  String? _autoLocAttemptedDateKey;
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  static const List<IconData> _moodIcons = [
    LucideIcons.flame,
    LucideIcons.face_angry,
    LucideIcons.cloud_rain,
    LucideIcons.face_slightly_frowning,
    LucideIcons.face_neutral,
    LucideIcons.coffee,
    LucideIcons.sun,
    LucideIcons.face_slightly_smiling,
    LucideIcons.face_grinning,
    LucideIcons.sparkles,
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
            tooltip: 'AI Daily Reflection',
            icon: const Icon(LucideIcons.sparkles),
            onPressed: () async {
              final e = await journalRepo.getDailyEntry(dateKey);
              if (!context.mounted) return;
              final ctxText = [
                'Date: $dateKey',
                if (e?.contentMarkdown.isNotEmpty == true)
                  'Journal: ${e!.contentMarkdown}',
                if (e?.mood != null) 'Mood: ${e!.mood}/10',
                if (e?.energy != null) 'Energy: ${e!.energy}/10',
                if (e?.locationName.isNotEmpty == true)
                  'Location: ${e!.locationName}',
              ].join('\n');
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => AiAssistantSheet(
                  title: 'AI Journal Reflection',
                  contextData: ctxText,
                  defaultPrompt:
                      'Summarize my day and suggest 2 thoughtful takeaways or focus points for tomorrow.',
                  onInsertText: (aiText) async {
                    final prev = e?.contentMarkdown ?? '';
                    final merged = prev.trim().isEmpty
                        ? aiText
                        : '${prev.trim()}\n\n$aiText';
                    await journalRepo.saveDailyEntry(
                      dateKey: dateKey,
                      todayParagraph: merged,
                    );
                  },
                ),
              );
            },
          ),
          IconButton(
            tooltip: _historyMode ? 'Daily View' : 'DayOne List View',
            icon: Icon(_historyMode
                ? LucideIcons.calendar_1
                : LucideIcons.rows_3),
            onPressed: () => setState(() => _historyMode = !_historyMode),
          ),
          IconButton(
            tooltip: 'Copy Daily Entry',
            icon: const Icon(LucideIcons.copy),
            onPressed: () => _copyDayToClipboard(context, dateKey),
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
                if (dateKey == tz.todayKey() &&
                    _autoLocAttemptedDateKey != dateKey &&
                    (entry == null ||
                        (entry.locationName.isEmpty &&
                            entry.weatherSummary.isEmpty))) {
                  _autoLocAttemptedDateKey = dateKey;
                  Future.microtask(
                      () => _captureLocationWeather(journalRepo, dateKey));
                }

                return ListView(
                  key: PageStorageKey('journal_scroll_$dateKey'),
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 116),
                  children: [
                    _DateNavBar(
                      dateKey: dateKey,
                      onChanged: (next) =>
                          ref.read(selectedDateKeyProvider.notifier).state =
                              next,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ActionChip(
                            avatar: _fetchingLocWeather
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(LucideIcons.map_pin,
                                    size: 16),
                            label: Text(
                              _formatLocWeatherLabel(entry),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: _fetchingLocWeather
                                ? null
                                : () => _captureLocationWeather(
                                    journalRepo, dateKey),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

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
                                        icon: const Icon(LucideIcons.x, size: 16),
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
                    // Compact 2-column row for People + Media & Attachments
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: StreamBuilder<List<Contact>>(
                            stream:
                                peopleRepo.watchContactsForJournalDate(dateKey),
                            builder: (context, peopleSnap) {
                              final linked = peopleSnap.data ?? const [];
                              return Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(22),
                                  onTap: () =>
                                      _pickContactForJournal(context, dateKey),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(LucideIcons.users,
                                                size: 16, color: cs.primary),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                linked.isEmpty
                                                    ? 'People'
                                                    : 'People (${linked.length})',
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 13),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Icon(LucideIcons.plus,
                                                size: 16, color: cs.primary),
                                          ],
                                        ),
                                        if (linked.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 4,
                                            runSpacing: 4,
                                            children: linked
                                                .map((c) => InputChip(
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                      label: Text(
                                                        c.fullName
                                                            .split(' ')
                                                            .first,
                                                        style: const TextStyle(
                                                            fontSize: 11),
                                                      ),
                                                      onPressed: () =>
                                                          Navigator.of(context)
                                                              .push(
                                                        MaterialPageRoute(
                                                          builder: (_) =>
                                                              ContactProfileScreen(
                                                                  contactId:
                                                                      c.id),
                                                        ),
                                                      ),
                                                      onDeleted: () => peopleRepo
                                                          .unlinkContactFromJournalDate(
                                                              dateKey, c.id),
                                                    ))
                                                .toList(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CompactMediaCard(
                            dateKey: dateKey,
                            entryId: entry?.id,
                            journalRepo: journalRepo,
                          ),
                        ),
                      ],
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
                                        Icon(LucideIcons.droplets,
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
                                          icon: const Icon(LucideIcons.sliders_horizontal,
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
                                    icon: const Icon(LucideIcons.sun,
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
                                    icon: const Icon(LucideIcons.moon,
                                        size: 18),
                                    label: Text(
                                      'Sleep: ${JournalRepository.formatMinutesOfDay(entry?.sleepTimeMinutes)}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            // Auto-calculated sleep duration from yesterday's sleep time + today's wake-up time
                            Builder(
                              builder: (context) {
                                final yKey = tz.dateKeyFor(tz
                                    .parseDateKey(dateKey)
                                    .subtract(const Duration(days: 1)));
                                return StreamBuilder<JournalEntry?>(
                                  stream: journalRepo.watchDailyEntry(yKey),
                                  builder: (context, ySnap) {
                                    final ySleep =
                                        ySnap.data?.sleepTimeMinutes;
                                    final tWake = entry?.wakeUpTimeMinutes;
                                    final durLabel =
                                        _formatSleepDuration(ySleep, tWake);
                                    if (durLabel == null) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Row(
                                        children: [
                                          Icon(LucideIcons.moon_star,
                                              size: 15, color: cs.primary),
                                          const SizedBox(width: 6),
                                          Text(
                                            durLabel,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: cs.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              },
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
                                                      LucideIcons.plus,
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
                                                LucideIcons.shirt,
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
                                                LucideIcons.stretch_horizontal,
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

                    // G. HABITS SUMMARY (Automatic from HabitsRepository, scheduled-day filtered)
                    if (!disabledModules.contains('habits'))
                      StreamBuilder<List<HabitStats>>(
                        stream: habitsRepo.watchHabitsWithStats(dateKey),
                        builder: (context, snap) {
                          final allStats = snap.data ?? const [];
                          final stats = allStats
                              .where((s) => HabitsRepository.isScheduledForDate(
                                  s.habit, dateKey))
                              .toList();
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
                                                    LucideIcons.circle_check,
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
                                                avatar: Icon(
                                                    s.skippedToday
                                                        ? LucideIcons.minus
                                                        : LucideIcons.circle,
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
                                      Row(
                                        children: [
                                          const Expanded(
                                            child: Text('Finance Summary',
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 15.5)),
                                          ),
                                          if (txs.isNotEmpty)
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      const FinanceScreen(),
                                                ),
                                              ),
                                              child: Text(
                                                  'Show All (${txs.length})'),
                                            ),
                                        ],
                                      ),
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
                                        for (final tx in txs.take(3))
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
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: tx.type == 'expense'
                                                    ? cs.error
                                                    : const Color(0xFF16A34A),
                                              ),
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

                    const SizedBox(height: 12),

                    // J. LEARNINGS (Final Section: Full Learning Log & Resources)
                    _StringListCard(
                      title: 'Learnings',
                      subtitle: 'College, Books, YouTube, People & Notes',
                      emptyHint: 'Tap + to log what you learned today.',
                      items: learnings,
                      allowReorder: false,
                      onAddOverride: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SaveLearningScreen(dateKey: dateKey),
                        ),
                      ),
                      extraAction: TextButton.icon(
                        onPressed: () async {
                          final selectedIds = <String>{};
                          var query = '';
                          await showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (ctx) => StatefulBuilder(
                              builder: (ctx, setDlg) => SizedBox(
                                height: MediaQuery.of(ctx).size.height * 0.72,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(20, 4, 20, 20),
                                  child: StreamBuilder<List<LearningResource>>(
                                    stream: learningRepo.watchAll(),
                                    builder: (context, lSnap) {
                                      final all = lSnap.data ?? const [];
                                      final q = query.trim().toLowerCase();
                                      final list = q.isEmpty
                                          ? all
                                          : all
                                              .where((r) =>
                                                  r.title
                                                      .toLowerCase()
                                                      .contains(q) ||
                                                  r.category
                                                      .toLowerCase()
                                                      .contains(q) ||
                                                  r.sourceDomain
                                                      .toLowerCase()
                                                      .contains(q))
                                              .toList();
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            children: [
                                              const Expanded(
                                                child: Text(
                                                  'Learnings from Library',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 17,
                                                  ),
                                                ),
                                              ),
                                              TextButton(
                                                onPressed: () {
                                                  Navigator.pop(ctx);
                                                  Navigator.of(context).push(
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          const LearningLibraryScreen(),
                                                    ),
                                                  );
                                                },
                                                child: const Text('Open All'),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          TextField(
                                            decoration: const InputDecoration(
                                              hintText: 'Search learnings...',
                                              prefixIcon: Icon(
                                                  LucideIcons.search,
                                                  size: 18),
                                              isDense: true,
                                            ),
                                            onChanged: (v) =>
                                                setDlg(() => query = v),
                                          ),
                                          const SizedBox(height: 8),
                                          Expanded(
                                            child: list.isEmpty
                                                ? const Center(
                                                    child: Text(
                                                        'No saved learnings yet.'),
                                                  )
                                                : ListView.builder(
                                                    itemCount: list.length,
                                                    itemBuilder: (_, i) {
                                                      final r = list[i];
                                                      final label = r.title
                                                              .isNotEmpty
                                                          ? r.title
                                                          : r.url;
                                                      return CheckboxListTile(
                                                        value: selectedIds
                                                            .contains(r.id),
                                                        onChanged: (v) =>
                                                            setDlg(() {
                                                          if (v == true) {
                                                            selectedIds
                                                                .add(r.id);
                                                          } else {
                                                            selectedIds
                                                                .remove(r.id);
                                                          }
                                                        }),
                                                        title: Text(label,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis),
                                                        subtitle: Text(
                                                            '${r.category} • ${r.sourceDomain}'),
                                                      );
                                                    },
                                                  ),
                                          ),
                                          const SizedBox(height: 8),
                                          FilledButton(
                                            onPressed: selectedIds.isEmpty
                                                ? null
                                                : () async {
                                                    final chosen = list
                                                        .where((r) =>
                                                            selectedIds
                                                                .contains(r.id))
                                                        .map((r) => r.title
                                                                .isNotEmpty
                                                            ? r.title
                                                            : r.url)
                                                        .toList();
                                                    await journalRepo
                                                        .saveDailyEntry(
                                                      dateKey: dateKey,
                                                      learnings: [
                                                        ...learnings,
                                                        ...chosen,
                                                      ],
                                                    );
                                                    if (ctx.mounted) {
                                                      Navigator.pop(ctx);
                                                    }
                                                  },
                                            child: Text(
                                              'Add ${selectedIds.isEmpty ? '' : '(${selectedIds.length}) '}Selected',
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(LucideIcons.bookmark, size: 16),
                        label: const Text('Library'),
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
                                      const Icon(LucideIcons.link, size: 18),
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
                                    icon: const Icon(LucideIcons.pencil,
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
                                    final isWeb = r.url.startsWith('http://') ||
                                        r.url.startsWith('https://');
                                    if (isWeb) {
                                      final uri = Uri.tryParse(r.url);
                                      if (uri != null) {
                                        await launchUrl(uri,
                                            mode:
                                                LaunchMode.externalApplication);
                                        return;
                                      }
                                    }
                                    if (!context.mounted) return;
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            SaveLearningScreen(existing: r),
                                      ),
                                    );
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
                    const SizedBox(height: 12),

                    // K. WHAT I LISTENED (Podcasts & Playlists from Library)
                    _WhatIListenedCard(
                      dateKey: dateKey,
                      journalRepo: journalRepo,
                    ),
                  ],
                );
              },
            ),
    );
  }

  Future<void> _captureLocationWeather(
    JournalRepository journalRepo,
    String dateKey,
  ) async {
    if (_fetchingLocWeather) return;
    setState(() => _fetchingLocWeather = true);
    try {
      final snap = await LocationWeatherService.instance
          .fetchCurrentLocationAndWeather(includeWeather: true);
      if (snap != null) {
        await journalRepo.saveDailyEntry(
          dateKey: dateKey,
          locationName: snap.locationName,
          weatherSummary: snap.weatherSummary,
          latitude: snap.latitude,
          longitude: snap.longitude,
        );
      }
    } finally {
      if (mounted) setState(() => _fetchingLocWeather = false);
    }
  }

  String _formatLocWeatherLabel(JournalEntry? entry) {
    if (entry == null ||
        (entry.locationName.isEmpty && entry.weatherSummary.isEmpty)) {
      return 'Tap to log location & weather';
    }
    return [
      if (entry.locationName.isNotEmpty) entry.locationName,
      if (entry.weatherSummary.isNotEmpty) entry.weatherSummary,
    ].join(' • ');
  }

  String? _formatSleepDuration(int? yesterdaySleepMin, int? todayWakeMin) {
    if (yesterdaySleepMin == null || todayWakeMin == null) return null;
    // If yesterday's sleep time was in the evening/night (>= 12:00 PM), compute across midnight;
    // otherwise (e.g. slept at 1:00 AM), compute wake - sleep directly.
    int totalMins;
    if (yesterdaySleepMin >= 12 * 60) {
      totalMins = (24 * 60 - yesterdaySleepMin) + todayWakeMin;
    } else {
      totalMins = todayWakeMin >= yesterdaySleepMin
          ? todayWakeMin - yesterdaySleepMin
          : (24 * 60 - yesterdaySleepMin) + todayWakeMin;
    }
    if (totalMins <= 0 || totalMins > 24 * 60) return null;
    final h = totalMins ~/ 60;
    final m = totalMins % 60;
    return 'Slept ${h}h ${m}m (from yesterday\'s sleep)';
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
    var query = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? contacts
              : contacts
                  .where((c) =>
                      c.fullName.toLowerCase().contains(q) ||
                      c.relationshipCategory.toLowerCase().contains(q))
                  .toList();
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.65,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Link Person to $dateKey',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search contacts...',
                      prefixIcon: Icon(LucideIcons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => query = v),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final c in filtered)
                          ListTile(
                            leading: CircleAvatar(
                                child: Text(c.fullName[0].toUpperCase())),
                            title: Text(c.fullName),
                            subtitle: c.relationshipCategory.isNotEmpty
                                ? Text(c.relationshipCategory)
                                : null,
                            onTap: () async {
                              await peopleRepo.linkContactToJournalDate(
                                  dateKey, c.id);
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
    await Clipboard.setData(ClipboardData(text: md));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Daily journal entry copied to clipboard')),
      );
    }
  }

  Future<void> _pickTime(
    BuildContext context, {
    int? initialMinutes,
    required ValueChanged<int> onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: initialMinutes != null
          ? TimeOfDay(
              hour: initialMinutes ~/ 60, minute: initialMinutes % 60)
          : TimeOfDay.now(),
    );
    if (picked != null) {
      onPicked(picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _customWaterDialog(
    BuildContext context,
    HabitsRepository repo,
    String dateKey,
    int currentMl,
  ) async {
    final ctrl = TextEditingController(text: '$currentMl');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Water Consumed (ml)'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Total ml today'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final val = int.tryParse(ctrl.text.trim());
              if (val == null) return;
              await repo.setWaterConsumed(dateKey, val);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _editWaterTarget(
    BuildContext context,
    HabitsRepository repo,
    int currentTarget,
  ) async {
    final ctrl = TextEditingController(text: '$currentTarget');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Daily Water Target (ml)'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Target ml'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final val = int.tryParse(ctrl.text.trim());
              if (val == null || val <= 0) return;
              await repo.setWaterTarget(val);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showTrendsSheet(BuildContext context, JournalRepository repo) {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: StreamBuilder<List<JournalEntry>>(
          stream: repo.watchAllEntries(),
          builder: (ctx, snap) {
            final entries = (snap.data ?? const [])
                .where((e) => e.mood != null || e.energy != null)
                .take(14)
                .toList()
                .reversed
                .toList();
            if (entries.isEmpty) {
              return const EmptyState(
                icon: LucideIcons.trending_up,
                title: 'No mood or energy history yet',
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mood & Energy Trend (Recent Days)',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 180,
                  child: LineChart(
                    LineChartData(
                      minY: 1,
                      maxY: 10,
                      borderData: FlBorderData(show: false),
                      titlesData: const FlTitlesData(
                        topTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [
                            for (var i = 0; i < entries.length; i++)
                              if (entries[i].mood != null)
                                FlSpot(i.toDouble(), entries[i].mood!.toDouble()),
                          ],
                          isCurved: true,
                          color: cs.primary,
                          barWidth: 3,
                        ),
                        LineChartBarData(
                          spots: [
                            for (var i = 0; i < entries.length; i++)
                              if (entries[i].energy != null)
                                FlSpot(
                                    i.toDouble(), entries[i].energy!.toDouble()),
                          ],
                          isCurved: true,
                          color: cs.tertiary,
                          barWidth: 3,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text('Blue: Mood (1–10)  •  Accent: Energy (1–10)',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DateNavBar extends StatelessWidget {
  const _DateNavBar({required this.dateKey, required this.onChanged});
  final String dateKey;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final tz = TimezoneService.instance;
    final current = tz.parseDateKey(dateKey);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(LucideIcons.chevron_left),
              onPressed: () => onChanged(
                  tz.dateKeyFor(current.subtract(const Duration(days: 1)))),
            ),
            Expanded(
              child: InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: current,
                    firstDate: DateTime(2015),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) onChanged(tz.dateKeyFor(picked));
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(LucideIcons.calendar_days, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        tz.formatDisplayDate(dateKey),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(LucideIcons.chevron_right),
              onPressed: () =>
                  onChanged(tz.dateKeyFor(current.add(const Duration(days: 1)))),
            ),
          ],
        ),
      ),
    );
  }
}

class _IncompleteStrip extends StatelessWidget {
  const _IncompleteStrip({
    required this.entry,
    required this.learnings,
  });

  final JournalEntry? entry;
  final List<String> learnings;

  @override
  Widget build(BuildContext context) {
    final missing = <String>[
      if (entry == null || entry!.contentMarkdown.trim().isEmpty) 'Today',
      if (learnings.isEmpty) 'Learnings',
      if (entry?.mood == null) 'Mood',
      if (entry?.energy == null) 'Energy',
    ];
    if (missing.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Text(
      'Optional sections open: ${missing.join(' • ')}',
      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
    );
  }
}

class _TodayParagraphCard extends StatefulWidget {
  const _TodayParagraphCard({
    super.key,
    required this.dateKey,
    required this.initialText,
    required this.onSave,
  });

  final String dateKey;
  final String initialText;
  final Future<void> Function(String) onSave;

  @override
  State<_TodayParagraphCard> createState() => _TodayParagraphCardState();
}

class _TodayParagraphCardState extends State<_TodayParagraphCard> {
  late TextEditingController _ctrl;
  Timer? _debounce;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialText);
  }

  @override
  void didUpdateWidget(covariant _TodayParagraphCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dirty && widget.initialText != _ctrl.text) {
      _ctrl.text = widget.initialText;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Today',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const Spacer(),
                Text(
                  _dirty ? 'Saving...' : 'Auto-saved',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Open Full-Screen Editor',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.maximize_2, size: 16),
                  onPressed: () async {
                    final updated = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) => _TodayRichEditorPage(
                          dateKey: widget.dateKey,
                          initialText: _ctrl.text,
                        ),
                      ),
                    );
                    if (updated != null && mounted) {
                      _ctrl.text = updated;
                      setState(() => _dirty = true);
                      await widget.onSave(updated);
                      if (mounted) setState(() => _dirty = false);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ctrl,
              minLines: 5,
              maxLines: 14,
              decoration: const InputDecoration(
                hintText: 'Write what happened today...',
              ),
              onChanged: (val) {
                setState(() => _dirty = true);
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 550), () async {
                  await widget.onSave(val);
                  if (mounted) setState(() => _dirty = false);
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _StringListCard extends StatelessWidget {
  const _StringListCard({
    required this.title,
    required this.subtitle,
    required this.emptyHint,
    required this.items,
    required this.allowReorder,
    required this.onChanged,
    this.onAddOverride,
    this.extraAction,
    this.footer,
  });

  final String title;
  final String subtitle;
  final String emptyHint;
  final List<String> items;
  final bool allowReorder;
  final ValueChanged<List<String>> onChanged;
  final VoidCallback? onAddOverride;
  final Widget? extraAction;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15.5)),
                      Text(subtitle,
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
                if (extraAction != null) extraAction!,
                IconButton.filledTonal(
                  icon: const Icon(LucideIcons.plus, size: 18),
                  onPressed: onAddOverride ?? () => _editDialog(context),
                ),
              ],
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(emptyHint,
                    style: TextStyle(color: cs.onSurfaceVariant)),
              )
            else ...[
              const SizedBox(height: 8),
              for (var i = 0; i < items.length; i++)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(items[i]),
                  onTap: () => _editDialog(context, index: i),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (allowReorder && i > 0)
                        IconButton(
                          icon: const Icon(LucideIcons.arrow_up, size: 16),
                          onPressed: () {
                            final next = List<String>.from(items);
                            final item = next.removeAt(i);
                            next.insert(i - 1, item);
                            onChanged(next);
                          },
                        ),
                      if (allowReorder && i < items.length - 1)
                        IconButton(
                          icon:
                              const Icon(LucideIcons.arrow_down, size: 16),
                          onPressed: () {
                            final next = List<String>.from(items);
                            final item = next.removeAt(i);
                            next.insert(i + 1, item);
                            onChanged(next);
                          },
                        ),
                      IconButton(
                        icon: const Icon(LucideIcons.trash, size: 18),
                        onPressed: () {
                          final next = List<String>.from(items)..removeAt(i);
                          onChanged(next);
                        },
                      ),
                    ],
                  ),
                ),
            ],
            if (footer != null) footer!,
          ],
        ),
      ),
    );
  }

  Future<void> _editDialog(BuildContext context, {int? index}) async {
    final ctrl =
        TextEditingController(text: index != null ? items[index] : '');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(index == null ? 'Add to $title' : 'Edit $title'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 2,
          decoration: InputDecoration(labelText: title),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final text = ctrl.text.trim();
              if (text.isEmpty) return;
              final next = List<String>.from(items);
              if (index == null) {
                next.add(text);
              } else {
                next[index] = text;
              }
              onChanged(next);
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _HistoryView extends StatelessWidget {
  const _HistoryView({
    required this.repo,
    required this.search,
    required this.onSearchChanged,
    required this.onSelectDate,
  });

  final JournalRepository repo;
  final String search;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search DayOne timeline, notes, locations...',
              prefixIcon: Icon(LucideIcons.search),
            ),
            onChanged: onSearchChanged,
          ),
        ),
        Expanded(
          child: StreamBuilder<List<JournalEntry>>(
            stream: repo.watchAllEntries(search: search),
            builder: (context, snap) {
              final entries = snap.data ?? const [];
              if (entries.isEmpty) {
                return const EmptyState(
                  icon: LucideIcons.search_x,
                  title: 'No matching daily entries',
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                itemCount: entries.length,
                itemBuilder: (context, i) {
                  final e = entries[i];
                  final dt = tz.parseDateKey(e.dateKey);
                  final monthLabel = DateFormat('MMMM yyyy').format(dt);
                  final prevMonthLabel = i > 0
                      ? DateFormat('MMMM yyyy')
                          .format(tz.parseDateKey(entries[i - 1].dateKey))
                      : null;
                  final showMonthHeader = monthLabel != prevMonthLabel;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showMonthHeader)
                        Padding(
                          padding: EdgeInsets.only(
                              top: i == 0 ? 4 : 16, bottom: 8, left: 4),
                          child: Text(
                            monthLabel,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: cs.primary,
                            ),
                          ),
                        ),
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(22),
                          onTap: () => onSelectDate(e.dateKey),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // DayOne-style left date column
                                SizedBox(
                                  width: 48,
                                  child: Column(
                                    children: [
                                      Text(
                                        DateFormat('EEE')
                                            .format(dt)
                                            .toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: cs.primary,
                                        ),
                                      ),
                                      Text(
                                        '${dt.day}',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: [
                                            FontFeature.tabularFigures()
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (e.contentMarkdown.trim().isNotEmpty)
                                        Text(
                                          e.contentMarkdown.trim(),
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            height: 1.35,
                                          ),
                                        )
                                      else
                                        Text(
                                          'Daily log recorded',
                                          style: TextStyle(
                                            fontStyle: FontStyle.italic,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        children: [
                                          if (e.mood != null)
                                            Text(
                                              'Mood ${e.mood}/10',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: cs.primary,
                                              ),
                                            ),
                                          if (e.energy != null)
                                            Text(
                                              'Energy ${e.energy}/10',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          if (e.locationName.isNotEmpty ||
                                              e.weatherSummary.isNotEmpty)
                                            Text(
                                              [
                                                if (e.locationName.isNotEmpty)
                                                  e.locationName,
                                                if (e.weatherSummary.isNotEmpty)
                                                  e.weatherSummary,
                                              ].join(' • '),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FinPill extends StatelessWidget {
  const _FinPill({required this.label, required this.val});
  final String label;
  final String val;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Text(val,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        ],
      ),
    );
  }
}

class _CompactMediaCard extends StatelessWidget {
  const _CompactMediaCard({
    required this.dateKey,
    required this.entryId,
    required this.journalRepo,
  });

  final String dateKey;
  final String? entryId;
  final JournalRepository journalRepo;

  Future<String> _ensureEntryId() async {
    if (entryId != null) return entryId!;
    return journalRepo.saveDailyEntry(dateKey: dateKey);
  }

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final files = await picker.pickMultiImage();
    if (files.isEmpty) return;
    final eid = await _ensureEntryId();
    for (final f in files) {
      await journalRepo.addAttachment(
        entryId: eid,
        sourceFile: File(f.path),
        mimeType: 'image/${f.path.split('.').last.toLowerCase()}',
      );
    }
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (res == null || res.files.isEmpty) return;
    final eid = await _ensureEntryId();
    for (final f in res.files) {
      if (f.path == null) continue;
      final ext = f.extension?.toLowerCase() ?? '';
      final mime = ['png', 'jpg', 'jpeg', 'webp', 'gif'].contains(ext)
          ? 'image/$ext'
          : 'application/octet-stream';
      await journalRepo.addAttachment(
        entryId: eid,
        sourceFile: File(f.path!),
        mimeType: mime,
      );
    }
  }

  void _openMediaSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Media & Attachments',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 17)),
                ),
                TextButton.icon(
                  onPressed: _pickImages,
                  icon: const Icon(LucideIcons.image_plus, size: 16),
                  label: const Text('Photo'),
                ),
                TextButton.icon(
                  onPressed: _pickFile,
                  icon: const Icon(LucideIcons.paperclip, size: 16),
                  label: const Text('File'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (entryId != null)
              StreamBuilder<List<JournalAttachment>>(
                stream: journalRepo.watchAttachments(entryId!),
                builder: (context, snap) {
                  final items = snap.data ?? const [];
                  if (items.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('No media attached yet.'),
                    );
                  }
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: items.map((a) {
                      if (a.mimeType.startsWith('image/')) {
                        return Stack(
                          children: [
                            GestureDetector(
                              onTap: () => showDialog(
                                context: context,
                                builder: (d) => Dialog(
                                  child: InteractiveViewer(
                                      child: Image.file(File(a.filePath))),
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(File(a.filePath),
                                    width: 72, height: 72, fit: BoxFit.cover),
                              ),
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: InkWell(
                                onTap: () => journalRepo.deleteAttachment(a),
                                child: CircleAvatar(
                                  radius: 10,
                                  backgroundColor:
                                      Colors.black.withValues(alpha: 0.65),
                                  child: const Icon(LucideIcons.x,
                                      size: 12, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        );
                      }
                      return InputChip(
                        avatar: const Icon(LucideIcons.file,
                            size: 16),
                        label: Text(a.fileName),
                        onDeleted: () => journalRepo.deleteAttachment(a),
                      );
                    }).toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (entryId == null) {
      return Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => _openMediaSheet(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(LucideIcons.images, size: 16, color: cs.primary),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text('Media',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      overflow: TextOverflow.ellipsis),
                ),
                Icon(LucideIcons.plus, size: 16, color: cs.primary),
              ],
            ),
          ),
        ),
      );
    }

    return StreamBuilder<List<JournalAttachment>>(
      stream: journalRepo.watchAttachments(entryId!),
      builder: (context, snap) {
        final items = snap.data ?? const [];
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _openMediaSheet(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.images,
                          size: 16, color: cs.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          items.isEmpty ? 'Media' : 'Media (${items.length})',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Icon(LucideIcons.plus, size: 16, color: cs.primary),
                    ],
                  ),
                  if (items.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 4),
                        itemBuilder: (_, i) {
                          final a = items[i];
                          if (a.mimeType.startsWith('image/')) {
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.file(
                                File(a.filePath),
                                width: 36,
                                height: 36,
                                fit: BoxFit.cover,
                              ),
                            );
                          }
                          return Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: cs.primaryContainer.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(LucideIcons.file,
                                size: 16, color: cs.primary),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TodayRichEditorPage extends StatefulWidget {
  const _TodayRichEditorPage({
    required this.dateKey,
    required this.initialText,
  });

  final String dateKey;
  final String initialText;

  @override
  State<_TodayRichEditorPage> createState() => _TodayRichEditorPageState();
}

class _TodayRichEditorPageState extends State<_TodayRichEditorPage> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _wrapSelection(String prefix, String suffix) {
    final sel = _ctrl.selection;
    final text = _ctrl.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);
    final replacement = '$prefix${selected.isEmpty ? 'text' : selected}$suffix';
    _ctrl.value = TextEditingValue(
      text: text.replaceRange(start, end, replacement),
      selection: TextSelection(
        baseOffset: start + prefix.length,
        extentOffset:
            start + prefix.length + (selected.isEmpty ? 4 : selected.length),
      ),
    );
  }

  void _prefixLine(String prefix) {
    final sel = _ctrl.selection;
    final text = _ctrl.text;
    final pos = sel.isValid ? sel.start : text.length;
    final lineStart = text.lastIndexOf('\n', pos > 0 ? pos - 1 : 0) + 1;
    _ctrl.value = TextEditingValue(
      text: text.replaceRange(lineStart, lineStart, prefix),
      selection: TextSelection.collapsed(offset: pos + prefix.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Today · ${widget.dateKey}'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_ctrl.text),
            child: const Text('Save'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              border: Border(
                bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4)),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Bold',
                    icon: const Icon(Icons.format_bold, size: 18),
                    onPressed: () => _wrapSelection('**', '**'),
                  ),
                  IconButton(
                    tooltip: 'Italic',
                    icon: const Icon(Icons.format_italic, size: 18),
                    onPressed: () => _wrapSelection('*', '*'),
                  ),
                  IconButton(
                    tooltip: 'Heading',
                    icon: const Icon(Icons.title, size: 18),
                    onPressed: () => _prefixLine('## '),
                  ),
                  IconButton(
                    tooltip: 'Bullet List',
                    icon: const Icon(LucideIcons.list, size: 18),
                    onPressed: () => _prefixLine('- '),
                  ),
                  IconButton(
                    tooltip: 'Quote',
                    icon: const Icon(LucideIcons.quote, size: 18),
                    onPressed: () => _prefixLine('> '),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _ctrl,
                maxLines: null,
                expands: true,
                autofocus: true,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(fontSize: 16, height: 1.55),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Write freely about today...',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WhatIListenedCard extends ConsumerWidget {
  const _WhatIListenedCard({
    required this.dateKey,
    required this.journalRepo,
  });

  final String dateKey;
  final JournalRepository journalRepo;

  Future<void> _openLibraryAudioPicker(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final libRepo = ref.read(libraryRepositoryProvider);
    final selectedKeys = <String>{};
    var query = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.72,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: StreamBuilder<List<PlaylistPreset>>(
              stream: journalRepo.watchPlaylistPresets(),
              builder: (context, pSnap) {
                final playlists = pSnap.data ?? const <PlaylistPreset>[];
                return StreamBuilder<List<LibraryItem>>(
                  stream: libRepo.watchItems(),
                  builder: (context, snap) {
                    final podcasts = (snap.data ?? const <LibraryItem>[])
                        .where((i) => i.mediaType == 'podcast')
                        .toList();
                    final entries = <({
                      String key,
                      String title,
                      String subtitle,
                      String url,
                      bool isPodcast,
                    })>[
                      for (final pl in playlists)
                        (
                          key: 'pl_${pl.id}',
                          title: pl.name,
                          subtitle: pl.artist.isNotEmpty
                              ? 'Playlist • ${pl.artist}'
                              : 'Playlist',
                          url: pl.url,
                          isPodcast: false,
                        ),
                      for (final pod in podcasts)
                        (
                          key: 'pod_${pod.id}',
                          title: pod.title,
                          subtitle: pod.creator.isNotEmpty
                              ? 'Podcast • ${pod.creator}'
                              : 'Podcast',
                          url: pod.url,
                          isPodcast: true,
                        ),
                    ];
                    final q = query.trim().toLowerCase();
                    final list = q.isEmpty
                        ? entries
                        : entries
                            .where((e) =>
                                e.title.toLowerCase().contains(q) ||
                                e.subtitle.toLowerCase().contains(q))
                            .toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Playlists & Podcasts',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 17),
                              ),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: () => _quickAddDialog(ctx),
                              icon: const Icon(LucideIcons.plus, size: 16),
                              label: const Text('New'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          decoration: const InputDecoration(
                            hintText: 'Search playlists or podcasts...',
                            prefixIcon: Icon(LucideIcons.search, size: 18),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => query = v),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: list.isEmpty
                              ? const Center(
                                  child: Text(
                                    'No playlists or podcasts yet. Tap + New to add one.',
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: list.length,
                                  itemBuilder: (_, i) {
                                    final item = list[i];
                                    final checked =
                                        selectedKeys.contains(item.key);
                                    return CheckboxListTile(
                                      value: checked,
                                      onChanged: (v) => setState(() {
                                        if (v == true) {
                                          selectedKeys.add(item.key);
                                        } else {
                                          selectedKeys.remove(item.key);
                                        }
                                      }),
                                      secondary: Icon(
                                        item.isPodcast
                                            ? LucideIcons.mic
                                            : LucideIcons.list_music,
                                      ),
                                      title: Text(item.title,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      subtitle: Text(item.subtitle),
                                    );
                                  },
                                ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: selectedKeys.isEmpty
                              ? null
                              : () async {
                                  final chosen = list
                                      .where((e) => selectedKeys.contains(e.key))
                                      .toList();
                                  for (final item in chosen) {
                                    await journalRepo.addPlaylistTrack(
                                      dateKey: dateKey,
                                      title: item.title,
                                      artist: item.subtitle,
                                      url: item.url,
                                    );
                                  }
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                          child: Text(
                            'Add ${selectedKeys.isEmpty ? '' : '(${selectedKeys.length}) '}Selected',
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _quickAddDialog(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final kindCtrl = TextEditingController(text: 'Podcast');
    final urlCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Podcast / Playlist'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Podcast or Playlist Name',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: kindCtrl,
              decoration: const InputDecoration(
                labelText: 'Type / Host (e.g. Podcast, Playlist)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Spotify / Podcast Link (Optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              await journalRepo.addPlaylistTrack(
                dateKey: dateKey,
                title: titleCtrl.text,
                artist: kindCtrl.text,
                url: urlCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    kindCtrl.dispose();
    urlCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.headphones, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('What I Listened To',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15.5)),
                ),
                TextButton.icon(
                  onPressed: () => _openLibraryAudioPicker(context, ref),
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Select'),
                ),
              ],
            ),
            StreamBuilder<List<PlaylistTrack>>(
              stream: journalRepo.watchPlaylist(dateKey),
              builder: (context, snap) {
                final items = snap.data ?? const [];
                if (items.isEmpty) {
                  return Text(
                    'Select podcasts or playlists from your Library.',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                  );
                }
                return Column(
                  children: [
                    for (final t in items)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: cs.primary.withValues(alpha: 0.12),
                          child: Icon(
                            t.url.isNotEmpty
                                ? LucideIcons.play
                                : LucideIcons.headphones,
                            size: 16,
                            color: cs.primary,
                          ),
                        ),
                        title: Text(t.title,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle:
                            t.artist.isNotEmpty ? Text(t.artist) : null,
                        onTap: t.url.isNotEmpty
                            ? () async {
                                final uri = Uri.tryParse(t.url);
                                if (uri != null) {
                                  await launchUrl(uri,
                                      mode: LaunchMode.externalApplication);
                                }
                              }
                            : null,
                        trailing: IconButton(
                          icon: const Icon(LucideIcons.trash, size: 18),
                          onPressed: () =>
                              journalRepo.deletePlaylistTrack(t.id, dateKey),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

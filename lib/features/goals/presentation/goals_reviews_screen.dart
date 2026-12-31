import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/mithdb_sync_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/activity_heatmap.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import 'goal_mind_map_widget.dart';
import 'mason_jar_widget.dart';
import 'tracker_shelf_widget.dart';

/// Dedicated MithNicle module screen (The Recorded Past: Versions, Happiness, Health & Reviews).
class MithNicleScreen extends StatelessWidget {
  const MithNicleScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const GoalsReviewsScreen(initialTab: 0, singlePillarMode: 'nicle');
}

/// Dedicated MithQuest module screen (The Future: Goals, Commitments/Jars, Weight Plans, Passions, Dreams, Bucket List).
class MithQuestScreen extends StatelessWidget {
  const MithQuestScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const GoalsReviewsScreen(initialTab: 1, singlePillarMode: 'quest');
}

class GoalsReviewsScreen extends ConsumerStatefulWidget {
  const GoalsReviewsScreen({
    super.key,
    this.initialTab = 0,
    this.singlePillarMode,
  });

  /// 0 = MithNicle (Past), 1 = MithQuest (Future), 2 = Reviews
  final int initialTab;

  /// Optional standalone mode when opened as an independent module ('nicle' | 'quest').
  final String? singlePillarMode;

  @override
  ConsumerState<GoalsReviewsScreen> createState() => _GoalsReviewsScreenState();
}

class _GoalsReviewsScreenState extends ConsumerState<GoalsReviewsScreen>
    with SingleTickerProviderStateMixin {
  static const _uuid = Uuid();
  late final TabController _tabs;
  String _questFilter = 'goal'; // goal, commitment, weight_plan, passion, dream, bucket_list
  String? _selectedPortalPillar; // null = 4-Pillar Portal Hub; goal|commitment|passion|dream|weight_plan|bucket_list|all_map
  String _questStatusFilter = 'active'; // active, completed, paused, all
  String _commTypeFilter = 'all'; // all, finite, ongoing_jar
  String _questSearch = '';
  String _nicleSection = 'overview'; // overview, happiness, memories, tastes, travel
  String _happyDivision = 'all'; // all, thing, place
  String _memoryFilter = 'all';
  String _tasteQuery = '';
  String _tasteCatFilter = 'All';
  String _tasteStatusFilter = 'all';
  bool _tasteLibOnly = false;
  bool _syncing = false;
  Map<String, dynamic>? _prefill;

  final _wentWellCtrl = TextEditingController();
  final _learnedCtrl = TextEditingController();
  final _objectivesCtrl = TextEditingController();
  final _tasteSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final tabCount = switch (widget.singlePillarMode) {
      'nicle' => 2,
      'quest' => 1,
      _ => 3,
    };
    final startIdx = switch (widget.singlePillarMode) {
      'nicle' => 0,
      'quest' => 0,
      _ => widget.initialTab.clamp(0, 2),
    };
    _tabs = TabController(
      length: tabCount,
      vsync: this,
      initialIndex: startIdx,
    );
    Future.microtask(_loadReviewPrefill);
    Future.microtask(_syncIfEmptyOnOpen);
  }

  Future<void> _syncIfEmptyOnOpen() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final syncSvc = ref.read(mithDbSyncServiceProvider);
      if (!await syncSvc.hasSession()) return;
      final versions = await db.select(db.lifeVersions).get();
      final memories = await db.select(db.lifeMemories).get();
      final gCount = (await db.select(db.goals).get()).length;
      final tCount = (await db.select(db.tasteHistory).get()).length;
      final hasCurrentVer = versions.any(_isCurrentVer);
      final hasHappiness = memories.any((m) =>
          m.memoryType == 'happiness' ||
          m.memoryType == 'happiness_thing' ||
          m.memoryType == 'happiness_place');
      if (versions.isEmpty ||
          !hasCurrentVer ||
          gCount == 0 ||
          memories.isEmpty ||
          !hasHappiness ||
          tCount == 0) {
        await syncSvc.syncNow(force: true, fullPull: true);
      }
    } catch (_) {}
  }

  static bool _isCurrentVer(LifeVersion v) =>
      v.status.trim().toLowerCase() == 'current';

  static String _normTasteLibKey(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r'\(\d{4}\)'), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();

  static String _mediaTypeForTasteCategory(String category) {
    final c = category.trim().toLowerCase();
    if (c.contains('movie') || c.contains('film')) return 'movie';
    if (c.contains('tv') || c.contains('show') || c.contains('series')) {
      return 'show';
    }
    if (c.contains('music') || c.contains('song') || c.contains('album')) {
      return 'music';
    }
    if (c.contains('book') || c.contains('novel') || c.contains('comic')) {
      return 'book';
    }
    if (c.contains('podcast')) return 'podcast';
    if (c.contains('article')) return 'article';
    return 'video';
  }

  static String _tasteStatusLabel(String raw) => switch (raw.trim().toLowerCase()) {
        'favourite' || 'favorite' => 'Favourite',
        'enjoyed' => 'Enjoyed',
        'currently_interested' || 'current' => 'Currently Interested',
        'previously_interested' || 'past' => 'Past Interest',
        'explored' || 'exploring' => 'Explored',
        'no_longer_interested' => 'Avoided / Not For Me',
        _ => raw.replaceAll('_', ' '),
      };

  Future<void> _saveTasteToLibrary(TasteHistoryData t) async {
    final libRepo = ref.read(libraryRepositoryProvider);
    final mediaType = _mediaTypeForTasteCategory(t.category);
    await libRepo.saveItem(
      mediaType: mediaType,
      title: t.subject,
      status: t.preferenceStatus == 'currently_interested'
          ? 'in_progress'
          : 'completed',
      notes: t.notes,
      releaseYear: t.startPeriod,
    );
    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved "${t.subject}" to Library ($mediaType)!')),
      );
    }
  }

  Future<void> _openTasteLibrarySheet(
    TasteHistoryData t,
    LibraryItem? libItem,
    List<LifeVersion> versions,
  ) async {
    final db = ref.read(appDatabaseProvider);
    var status = t.preferenceStatus;
    final verName = versions
            .where((v) => v.id == t.lifeVersionId)
            .map((v) => 'V${v.versionNumber} · ${v.name}')
            .firstOrNull ??
        t.startPeriod;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final cs = Theme.of(ctx).colorScheme;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (libItem != null) ...[
                        MithCachedCoverImage(
                          url: libItem.coverUrl,
                          fallbackIcon: LucideIcons.disc_3,
                          accentColor: cs.primary,
                          width: 68,
                          height: 94,
                          borderRadius: 12,
                          fallbackTitle: libItem.title,
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              children: [
                                MithGlassPill(
                                  label: t.category,
                                  color: cs.primary,
                                ),
                                if (libItem != null)
                                  MithGlassPill(
                                    icon: LucideIcons.library,
                                    label: 'In Library (${libItem.mediaType})',
                                    color: const Color(0xFF16A36A),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              t.subject,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (libItem != null && libItem.creator.isNotEmpty)
                              Text(
                                libItem.creator,
                                style: TextStyle(
                                    fontSize: 12.5, color: cs.onSurfaceVariant),
                              ),
                            if (verName.isNotEmpty)
                              Text(
                                verName,
                                style: TextStyle(
                                    fontSize: 11.5, color: cs.primary),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (t.notes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(t.notes, style: const TextStyle(fontSize: 13.5)),
                  ],
                  if (libItem != null && libItem.synopsis.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Library Info${libItem.rating != null ? ' · ★ ${libItem.rating}/10' : ''}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          Text(libItem.synopsis,
                              style: const TextStyle(fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: const [
                      'favourite',
                      'enjoyed',
                      'currently_interested',
                      'previously_interested',
                      'explored',
                      'no_longer_interested',
                    ].contains(status.trim().toLowerCase())
                        ? status.trim().toLowerCase()
                        : 'favourite',
                    decoration:
                        const InputDecoration(labelText: 'Preference Status'),
                    items: const [
                      DropdownMenuItem(
                          value: 'favourite', child: Text('Favourite')),
                      DropdownMenuItem(
                          value: 'enjoyed', child: Text('Enjoyed')),
                      DropdownMenuItem(
                          value: 'currently_interested',
                          child: Text('Currently Interested')),
                      DropdownMenuItem(
                          value: 'previously_interested',
                          child: Text('Past Interest')),
                      DropdownMenuItem(
                          value: 'explored', child: Text('Explored')),
                      DropdownMenuItem(
                          value: 'no_longer_interested',
                          child: Text('Avoided / Not For Me')),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      setSheet(() => status = v);
                      await (db.update(db.tasteHistory)
                            ..where((r) => r.id.equals(t.id)))
                          .write(TasteHistoryCompanion(
                        preferenceStatus: Value(v),
                        updatedAt: Value(DateTime.now().toUtc()),
                      ));
                      ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (libItem == null)
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            await _saveTasteToLibrary(t);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          icon: const Icon(LucideIcons.library, size: 16),
                          label: const Text('+ Link / Save to Library'),
                        )
                      else ...[
                        if (libItem.pdfUrl.trim().isNotEmpty)
                          FilledButton.icon(
                            onPressed: () {
                              final uri = Uri.tryParse(libItem.pdfUrl.trim());
                              if (uri != null) {
                                launchUrl(uri,
                                    mode: LaunchMode.externalApplication);
                              }
                            },
                            icon:
                                const Icon(LucideIcons.file_text, size: 16),
                            label: const Text('Read PDF'),
                          ),
                        if (libItem.url.trim().isNotEmpty)
                          FilledButton.tonalIcon(
                            onPressed: () {
                              final uri = Uri.tryParse(libItem.url.trim());
                              if (uri != null) {
                                launchUrl(uri,
                                    mode: LaunchMode.externalApplication);
                              }
                            },
                            icon: const Icon(LucideIcons.external_link,
                                size: 16),
                            label: const Text('Open Link'),
                          ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    _wentWellCtrl.dispose();
    _learnedCtrl.dispose();
    _objectivesCtrl.dispose();
    _tasteSearchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, String>> _decodeWeightSteps(String raw) {
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((m) => m.map((k, v) => MapEntry('$k', '$v')))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _openMithQuestWeightPlanDialog(
    AppDatabase db, {
    FitnessPlan? existing,
  }) async {
    final steps = existing != null
        ? _decodeWeightSteps(existing.exercisesJson)
        : const <Map<String, String>>[];
    final existingTarget = steps.isNotEmpty
        ? (RegExp(r'[\d.]+')
                .firstMatch(steps.first['sets_reps'] ?? '')
                ?.group(0) ??
            '')
        : '';
    final titleCtrl = TextEditingController(
      text: existing?.title ?? 'Lean Body Weight Plan',
    );
    final targetCtrl = TextEditingController(text: existingTarget);
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final nutCtrl = TextEditingController(text: existing?.nutritionNotes ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'New Weight Plan' : 'Edit Weight Plan'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Plan Title'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: targetCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration:
                    const InputDecoration(labelText: 'Target Weight (kg)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Strategy / Target Date (DD-MM-YYYY)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nutCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Calorie / Nutrition Target'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final title = titleCtrl.text.trim();
              if (title.isEmpty) return;
              final now = DateTime.now().toUtc();
              final tStr = targetCtrl.text.trim();
              final payload = jsonEncode([
                {
                  'name': 'Target Weight',
                  'sets_reps': tStr.isNotEmpty ? '$tStr kg' : '',
                },
              ]);
              if (existing == null) {
                await db.into(db.fitnessPlans).insert(
                      FitnessPlansCompanion.insert(
                        id: _uuid.v4(),
                        title: title,
                        planType: const Value('weight_plan'),
                        focusArea: const Value('Weight Plan'),
                        status: const Value('active'),
                        description: Value(descCtrl.text.trim()),
                        exercisesJson: Value(payload),
                        nutritionNotes: Value(nutCtrl.text.trim()),
                        createdAt: now,
                      ),
                    );
              } else {
                await (db.update(db.fitnessPlans)
                      ..where((p) => p.id.equals(existing.id)))
                    .write(
                  FitnessPlansCompanion(
                    title: Value(title),
                    description: Value(descCtrl.text.trim()),
                    exercisesJson: Value(payload),
                    nutritionNotes: Value(nutCtrl.text.trim()),
                    updatedAt: Value(now),
                  ),
                );
              }
              ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Plan'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    targetCtrl.dispose();
    descCtrl.dispose();
    nutCtrl.dispose();
  }

  Future<void> _openMithQuestWeightLogDialog(AppDatabase db) async {
    final valCtrl = TextEditingController();
    var chosen = DateTime.now();
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final dmy = DateFormat('dd-MM-yyyy').format(chosen);
          return AlertDialog(
            title: const Text('Log Weight Check-in'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: valCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Weight (kg)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: chosen,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setD(() => chosen = picked);
                  },
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  label: Text('Date: $dmy'),
                ),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (valCtrl.text.trim().isEmpty) return;
                  final now = DateTime.now().toUtc();
                  await db.into(db.healthRecords).insert(
                        HealthRecordsCompanion.insert(
                          id: _uuid.v4(),
                          recordType: const Value('weight'),
                          title: 'Weight',
                          valueText: Value(valCtrl.text.trim()),
                          unit: const Value('kg'),
                          recordedDate: dmy,
                          source: const Value('mithquest_weight'),
                          createdAt: now,
                        ),
                      );
                  ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    valCtrl.dispose();
  }

  Widget _buildMithQuestWeightPlansSection(AppDatabase db, ColorScheme cs) {
    return StreamBuilder<List<FitnessPlan>>(
      stream: (db.select(db.fitnessPlans)
            ..where((f) => f.planType.equals('weight_plan'))
            ..orderBy([(f) => OrderingTerm.desc(f.updatedAt)]))
          .watch(),
      builder: (context, pSnap) {
        final plans = pSnap.data ?? const <FitnessPlan>[];
        return StreamBuilder<List<HealthRecord>>(
          stream: (db.select(db.healthRecords)
                ..where((r) => r.recordType.equals('weight'))
                ..orderBy([(r) => OrderingTerm.desc(r.createdAt)]))
              .watch(),
          builder: (context, wSnap) {
            final recs = wSnap.data ?? const <HealthRecord>[];
            final latestKg = recs.isNotEmpty
                ? double.tryParse(RegExp(r'[\d.]+')
                        .firstMatch(recs.first.valueText)
                        ?.group(0) ??
                    '')
                : null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (plans.isEmpty)
                  Column(
                    children: [
                      const EmptyState(
                        icon: LucideIcons.scale,
                        title: 'No Weight Plans yet',
                        subtitle:
                            'Set a Body Weight Goal synced seamlessly with Health & Fitness and MithDB.',
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () => _openMithQuestWeightPlanDialog(db),
                        icon: const Icon(LucideIcons.plus, size: 17),
                        label: const Text('Create Weight Plan'),
                      ),
                    ],
                  )
                else
                  for (final p in plans) ...[
                    Builder(builder: (_) {
                      final steps = _decodeWeightSteps(p.exercisesJson);
                      final targetKg = steps.isNotEmpty
                          ? double.tryParse(RegExp(r'[\d.]+')
                                  .firstMatch(steps.first['sets_reps'] ?? '')
                                  ?.group(0) ??
                              '')
                          : null;
                      final diff = (latestKg != null && targetKg != null)
                          ? targetKg - latestKg
                          : null;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: MithGlossyCard(
                          accentBorder: cs.primary.withValues(alpha: 0.35),
                          padding: const EdgeInsets.all(14),
                          onTap: () => _openMithQuestWeightPlanDialog(db,
                              existing: p),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(LucideIcons.scale,
                                      size: 18, color: cs.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      p.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15.5),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(LucideIcons.trash,
                                        size: 17),
                                    onPressed: () async {
                                      await (db.delete(db.fitnessPlans)
                                            ..where((x) => x.id.equals(p.id)))
                                          .go();
                                      ref
                                          .read(mithDbSyncServiceProvider)
                                          .triggerImmediateSync();
                                    },
                                  ),
                                ],
                              ),
                              if (p.description.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(p.description,
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        color: cs.onSurfaceVariant)),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  MithGlassPill(
                                    icon: LucideIcons.activity,
                                    label: latestKg != null
                                        ? 'Current: ${latestKg.toStringAsFixed(1)} kg'
                                        : 'No weigh-ins',
                                    color: cs.primary,
                                  ),
                                  if (targetKg != null)
                                    MithGlassPill(
                                      icon: LucideIcons.target,
                                      label:
                                          'Target: ${targetKg.toStringAsFixed(1)} kg',
                                      color: const Color(0xFF16A36A),
                                    ),
                                  if (diff != null)
                                    MithGlassPill(
                                      label:
                                          '${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(1)} kg delta',
                                    ),
                                ],
                              ),
                              if (p.nutritionNotes.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text('Nutrition: ${p.nutritionNotes}',
                                    style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF047857))),
                              ],
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.tonalIcon(
                                  onPressed: () =>
                                      _openMithQuestWeightLogDialog(db),
                                  icon:
                                      const Icon(LucideIcons.plus, size: 15),
                                  label: const Text('Log Weigh-in'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                if (recs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Recent Weigh-ins (${recs.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5)),
                  const SizedBox(height: 6),
                  for (final r in recs.take(5))
                    Card(
                      child: ListTile(
                        dense: true,
                        leading: Icon(LucideIcons.scale, color: cs.primary),
                        title: Text('${r.valueText} ${r.unit}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(_fmtDmy(r.recordedDate).isNotEmpty
                            ? _fmtDmy(r.recordedDate)
                            : r.recordedDate),
                      ),
                    ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  String _fmtDmy(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
    if (m != null) return '${m.group(3)}-${m.group(2)}-${m.group(1)}';
    return s;
  }

  Future<Map<String, int>> _computeLocalLookBack(AppDatabase db) async {
    final tz = TimezoneService.instance;
    final cutoff = tz.dateKeyFor(tz.now().subtract(const Duration(days: 6)));
    final entries = await db.select(db.journalEntries).get();
    final completions = await db.select(db.habitCompletions).get();
    final sessions = await db.select(db.focusSessions).get();
    final txs = await db.select(db.transactions).get();

    final jCount =
        entries.where((e) => e.dateKey.compareTo(cutoff) >= 0).length;
    final hCount =
        completions.where((c) => c.dateKey.compareTo(cutoff) >= 0).length;
    final fMins = sessions
            .where((s) => s.dateKey.compareTo(cutoff) >= 0)
            .fold<int>(0, (sum, s) => sum + s.actualDurationSeconds) ~/
        60;
    final spent = txs
        .where((t) =>
            t.type == 'expense' && t.dateKey.compareTo(cutoff) >= 0)
        .fold<int>(0, (sum, t) => sum + t.amountMinor);

    return {
      'journal_entries': jCount,
      'habit_completions': hCount,
      'focus_minutes': fMins,
      'expense_minor': spent,
    };
  }

  Future<void> _forceFullSync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final res = await ref
          .read(mithDbSyncServiceProvider)
          .syncNow(force: true, fullPull: true);
      await _loadReviewPrefill();
      if (!mounted) return;
      final ok = res.state == MithDbSyncState.synced ||
          res.state == MithDbSyncState.idle;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Synced MithDB (pulled ${res.pulledCount}, pushed ${res.pushedCount})'
                : (res.message ?? 'Sync failed'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _loadReviewPrefill() async {
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final jwt = await syncSvc.readJwt();
    if (jwt == null || jwt.isEmpty) return;
    try {
      final now = DateTime.now();
      final endStr = now.toIso8601String().substring(0, 10);
      final startStr =
          now.subtract(const Duration(days: 6)).toIso8601String().substring(0, 10);
      final rResp = await http
          .get(
            Uri.parse(
                '${syncSvc.baseUrl}/api/v1/reviews/prefill?period_type=weekly&start_date=$startStr&end_date=$endStr'),
            headers: {'Authorization': 'Bearer $jwt'},
          )
          .timeout(const Duration(seconds: 20));
      if (rResp.statusCode == 200 && mounted) {
        setState(() {
          _prefill = jsonDecode(rResp.body) as Map<String, dynamic>;
        });
      }
    } catch (_) {}
  }

  Map<String, dynamic> _decodeJson(String raw) {
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _showRewardUnlockedDialog(String goalTitle, String rewardName) async {
    if (!mounted || rewardName.trim().isEmpty) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(LucideIcons.gift, color: Color(0xFFD97706)),
            SizedBox(width: 8),
            Text('Congratulations!'),
          ],
        ),
        content: Text(
          'You completed "$goalTitle".\n\nYour earned reward from MithNicle:\nYou can enjoy: $rewardName',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Claim & Enjoy!'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleGoalComplete(Goal g) async {
    final db = ref.read(appDatabaseProvider);
    final nextStatus = g.status == 'completed' ? 'active' : 'completed';
    await (db.update(db.goals)..where((r) => r.id.equals(g.id))).write(
      GoalsCompanion(
        status: Value(nextStatus),
        revision: Value(g.revision + 1),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
    if (nextStatus == 'completed') {
      final cfg = _decodeJson(g.sourceConfigJson);
      final reward = '${cfg['jar_reward'] ?? ''}';
      if (reward.trim().isNotEmpty) {
        await _showRewardUnlockedDialog(g.name, reward.trim());
      }
    }
  }

  Future<void> _deleteGoalCascade(String id, List<Goal> allGoals) async {
    final db = ref.read(appDatabaseProvider);
    final kids = allGoals.where((g) => g.parentGoalId == id).toList();
    for (final k in kids) {
      await _deleteGoalCascade(k.id, allGoals);
    }
    await (db.delete(db.goals)..where((r) => r.id.equals(id))).go();
    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
  }

  Future<void> _openCreateGoalDialog(List<LifeMemory> happinessItems) async {
    final db = ref.read(appDatabaseProvider);
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final rewardCtrl = TextEditingController();
    final capCtrl = TextEditingController(text: '5');
    var questPillar = _questFilter;
    var lifePillar = 'Life';
    var commitType = 'finite';
    var jarStyle = 'liquid';
    String? pickedHappyId;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('New MithQuest Item'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Description / Outcome'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: questPillar,
                        decoration:
                            const InputDecoration(labelText: 'Quest Type'),
                        items: const [
                          DropdownMenuItem(value: 'goal', child: Text('Goal')),
                          DropdownMenuItem(
                              value: 'commitment', child: Text('Commitment')),
                          DropdownMenuItem(
                              value: 'passion', child: Text('Passion')),
                          DropdownMenuItem(value: 'dream', child: Text('Dream')),
                        ],
                        onChanged: (v) =>
                            setD(() => questPillar = v ?? 'goal'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: lifePillar,
                        decoration:
                            const InputDecoration(labelText: 'Life Pillar'),
                        items: const ['Body', 'Mind', 'Heart', 'Career', 'Life']
                            .map((p) =>
                                DropdownMenuItem(value: p, child: Text(p)))
                            .toList(),
                        onChanged: (v) => setD(() => lifePillar = v ?? 'Life'),
                      ),
                    ),
                  ],
                ),
                if (questPillar == 'commitment') ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: commitType,
                    decoration:
                        const InputDecoration(labelText: 'Commitment Type'),
                    items: const [
                      DropdownMenuItem(
                          value: 'finite', child: Text('Finite / Completable')),
                      DropdownMenuItem(
                          value: 'ongoing_jar',
                          child: Text('Lifelong Virtual Jar')),
                    ],
                    onChanged: (v) => setD(() => commitType = v ?? 'finite'),
                  ),
                  if (commitType == 'ongoing_jar') ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: jarStyle,
                            decoration:
                                const InputDecoration(labelText: 'Jar Style'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'liquid', child: Text('Liquid Drops')),
                              DropdownMenuItem(
                                  value: 'coins', child: Text('Gold Coins')),
                            ],
                            onChanged: (v) =>
                                setD(() => jarStyle = v ?? 'liquid'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: capCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Jar Capacity'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
                if (happinessItems.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: pickedHappyId,
                    decoration: const InputDecoration(
                        labelText: 'Reward from MithNicle Happiness'),
                    items: happinessItems
                        .map((h) => DropdownMenuItem(
                            value: h.id, child: Text(h.title)))
                        .toList(),
                    onChanged: (v) {
                      setD(() {
                        pickedHappyId = v;
                        final found = happinessItems
                            .where((h) => h.id == v)
                            .firstOrNull;
                        if (found != null) rewardCtrl.text = found.title;
                      });
                    },
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: rewardCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Reward (optional)',
                      hintText: 'e.g. Watch a sitcom episode'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().toUtc();
                final cap = (int.tryParse(capCtrl.text.trim()) ?? 5).clamp(1, 999);
                final cfg = <String, dynamic>{
                  'commitment_type':
                      questPillar == 'commitment' ? commitType : 'finite',
                  'jar_style': jarStyle,
                  'jar_capacity': cap,
                  'jar_current': 0,
                  'jar_lifetime_total': 0,
                  'jars_completed': 0,
                  'completed_jars': <dynamic>[],
                  'jar_logs': <dynamic>[],
                  'jar_reward': rewardCtrl.text.trim(),
                  if (pickedHappyId != null)
                    'reward_happiness_id': pickedHappyId,
                };
                await db.into(db.goals).insert(
                      GoalsCompanion.insert(
                        id: _uuid.v4(),
                        name: nameCtrl.text.trim(),
                        description: Value(descCtrl.text.trim()),
                        pillar: Value(lifePillar),
                        category: Value(lifePillar),
                        questPillar: Value(questPillar),
                        startDate: Value(TimezoneService.instance.todayKey()),
                        targetValue: Value(
                            questPillar == 'commitment' &&
                                    commitType == 'ongoing_jar'
                                ? cap
                                : 100),
                        sourceConfigJson: Value(jsonEncode(cfg)),
                        createdAt: now,
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEditGoalDialog(
    Goal g,
    List<LifeMemory> happinessItems,
  ) async {
    final db = ref.read(appDatabaseProvider);
    final nameCtrl = TextEditingController(text: g.name);
    final descCtrl = TextEditingController(text: g.description);
    final cfg = Map<String, dynamic>.from(_decodeJson(g.sourceConfigJson));
    final rewardCtrl = TextEditingController(text: '${cfg['jar_reward'] ?? ''}');
    var lifePillar = g.pillar.isNotEmpty ? g.pillar : 'Career';
    var questPillar = g.questPillar.isNotEmpty ? g.questPillar : 'goal';
    var targetDate = g.targetDate;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Edit Quest Item'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description / Notes'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: const ['goal', 'commitment', 'passion', 'dream']
                                .contains(questPillar)
                            ? questPillar
                            : 'goal',
                        decoration: const InputDecoration(labelText: 'Quest Pillar'),
                        items: const [
                          DropdownMenuItem(value: 'goal', child: Text('Goal')),
                          DropdownMenuItem(value: 'commitment', child: Text('Commitment')),
                          DropdownMenuItem(value: 'passion', child: Text('Passion')),
                          DropdownMenuItem(value: 'dream', child: Text('Dream')),
                        ],
                        onChanged: (v) => setD(() => questPillar = v ?? 'goal'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: const ['Body', 'Mind', 'Career', 'Heart', 'Life']
                                .contains(lifePillar)
                            ? lifePillar
                            : 'Life',
                        decoration: const InputDecoration(labelText: 'Life Pillar'),
                        items: const [
                          DropdownMenuItem(value: 'Body', child: Text('Body')),
                          DropdownMenuItem(value: 'Mind', child: Text('Mind')),
                          DropdownMenuItem(value: 'Career', child: Text('Career')),
                          DropdownMenuItem(value: 'Heart', child: Text('Heart')),
                          DropdownMenuItem(value: 'Life', child: Text('Life')),
                        ],
                        onChanged: (v) => setD(() => lifePillar = v ?? 'Life'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.tryParse(targetDate) ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2040),
                    );
                    if (picked != null) {
                      setD(() => targetDate = DateFormat('yyyy-MM-dd').format(picked));
                    }
                  },
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  label: Text(
                    targetDate.isEmpty
                        ? 'Set Deadline (Optional)'
                        : 'Deadline: ${_fmtDmy(targetDate)}',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: rewardCtrl,
                  decoration: const InputDecoration(labelText: 'Reward (Optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                cfg['jar_reward'] = rewardCtrl.text.trim();
                await (db.update(db.goals)..where((r) => r.id.equals(g.id))).write(
                  GoalsCompanion(
                    name: Value(nameCtrl.text.trim()),
                    description: Value(descCtrl.text.trim()),
                    pillar: Value(lifePillar),
                    category: Value(lifePillar),
                    questPillar: Value(questPillar),
                    targetDate: Value(targetDate),
                    sourceConfigJson: Value(jsonEncode(cfg)),
                    revision: Value(g.revision + 1),
                    updatedAt: Value(DateTime.now().toUtc()),
                  ),
                );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    descCtrl.dispose();
    rewardCtrl.dispose();
  }

  Future<void> _toggleGoalHabitLink(Goal g, String habitId, bool add) async {
    final db = ref.read(appDatabaseProvider);
    final allGoals = await db.select(db.goals).get();

    Future<void> applyToGoal(Goal target, bool shouldAdd) async {
      final cfg = Map<String, dynamic>.from(_decodeJson(target.sourceConfigJson));
      final current = ((cfg['linked_habit_ids'] as List?) ?? const [])
          .map((e) => '$e')
          .where((s) => s.isNotEmpty)
          .toList();
      if (shouldAdd && !current.contains(habitId)) {
        current.add(habitId);
      } else if (!shouldAdd) {
        current.remove(habitId);
      }
      cfg['linked_habit_ids'] = current;
      await (db.update(db.goals)..where((r) => r.id.equals(target.id))).write(
        GoalsCompanion(
          sourceConfigJson: Value(jsonEncode(cfg)),
          revision: Value(target.revision + 1),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    }

    await applyToGoal(g, add);
    if (add) {
      // Auto-transfer parent habit down to all descendant sub-goals
      final queue = <String>[g.id];
      final visited = <String>{g.id};
      while (queue.isNotEmpty) {
        final pid = queue.removeAt(0);
        for (final child in allGoals) {
          if (child.parentGoalId == pid && visited.add(child.id)) {
            await applyToGoal(child, true);
            queue.add(child.id);
          }
        }
      }
    }
    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
  }

  Future<void> _openCreateLinkedHabitDialog(Goal g) async {
    final nameCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create & Link Habit'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Habit Name',
            hintText: 'e.g. 20 mins deep study',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final hid = await ref.read(habitsRepositoryProvider).createHabit(
                    name: nameCtrl.text.trim(),
                    categoryName: g.pillar.isNotEmpty ? g.pillar : 'Career',
                  );
              await _toggleGoalHabitLink(g, hid, true);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create & Link'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
  }

  Future<void> _openConnectQuestDialog(Goal g, List<Goal> allGoals) async {
    final db = ref.read(appDatabaseProvider);
    final candidates = allGoals.where((o) => o.id != g.id && o.status != 'archived').toList();
    if (candidates.isEmpty) return;
    var selectedTarget = candidates.first.id;
    var relType = 'supports';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Connect Another Quest'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: relType,
                decoration: const InputDecoration(labelText: 'Relationship'),
                items: const [
                  DropdownMenuItem(value: 'supports', child: Text('Supports')),
                  DropdownMenuItem(value: 'depends_on', child: Text('Depends On')),
                  DropdownMenuItem(value: 'enables', child: Text('Enables')),
                  DropdownMenuItem(value: 'related_to', child: Text('Related To')),
                ],
                onChanged: (v) => setD(() => relType = v ?? 'supports'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedTarget,
                decoration: const InputDecoration(labelText: 'Target Quest'),
                isExpanded: true,
                items: [
                  for (final c in candidates)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(
                        '${c.name} (${c.questPillar})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setD(() => selectedTarget = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final now = DateTime.now().toUtc();
                await db.into(db.goalRelationships).insert(
                      GoalRelationshipsCompanion.insert(
                        id: _uuid.v4(),
                        fromGoalId: g.id,
                        toGoalId: selectedTarget,
                        relationType: Value(relType),
                        createdAt: now,
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Connect'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGoalDetailSheet(
    Goal g,
    List<Goal> allGoals,
  ) async {
    final db = ref.read(appDatabaseProvider);
    final cfg = _decodeJson(g.sourceConfigJson);
    final isJar = g.questPillar == 'commitment' &&
        cfg['commitment_type'] == 'ongoing_jar';
    var showMindMap = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.88,
          child: Padding(
            padding: EdgeInsets.only(
              left: 18,
              right: 18,
              top: 12,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: StreamBuilder<List<Goal>>(
              stream: db.select(db.goals).watch(),
              builder: (ctx, allGSnap) {
                final liveAllGoals = allGSnap.data ?? allGoals;
                final curGoal =
                    liveAllGoals.where((r) => r.id == g.id).firstOrNull ?? g;
                final curCfg = _decodeJson(curGoal.sourceConfigJson);
                final kids = liveAllGoals
                    .where((x) => x.parentGoalId == curGoal.id)
                    .toList();
                final jarCap =
                    ((curCfg['jar_capacity'] as num?)?.toInt() ?? 5)
                        .clamp(1, 999);
                final jarCur = (curCfg['jar_current'] as num?)?.toInt() ?? 0;
                final jarLifetime =
                    (curCfg['jar_lifetime_total'] as num?)?.toInt() ?? jarCur;
                final jarsCompleted =
                    (curCfg['jars_completed'] as num?)?.toInt() ?? 0;
                final completedJars =
                    (curCfg['completed_jars'] as List<dynamic>?) ?? const [];
                final jarLogs =
                    (curCfg['jar_logs'] as List<dynamic>?) ?? const [];
                final reward = '${curCfg['jar_reward'] ?? ''}';
                final style =
                    curCfg['jar_style'] == 'coins' ? 'coins' : 'liquid';
                final qMeta = questMetaFor(curGoal.questPillar);
                final todayKey = TimezoneService.instance.todayKey();

                return StreamBuilder<List<Habit>>(
                  stream: (db.select(db.habits)
                        ..where((h) => h.isArchived.equals(false)))
                      .watch(),
                  builder: (ctx, hSnap) {
                    final allHabits = hSnap.data ?? const <Habit>[];
                    return StreamBuilder<List<HabitCompletion>>(
                      stream: (db.select(db.habitCompletions)
                            ..where((c) => c.dateKey.equals(todayKey)))
                          .watch(),
                      builder: (ctx, hcSnap) {
                        final todayComps =
                            hcSnap.data ?? const <HabitCompletion>[];
                        final compHabitIds = <String>{};
                        for (final hc in todayComps) {
                          final h = allHabits
                              .where((x) => x.id == hc.habitId)
                              .firstOrNull;
                          final tgt = h?.targetValue ?? 1;
                          if (hc.progressValue >= tgt || hc.count >= tgt) {
                            compHabitIds.add(hc.habitId);
                          }
                        }
                        return StreamBuilder<List<GoalMilestone>>(
                          stream: db.select(db.goalMilestones).watch(),
                          builder: (ctx, allMsSnap) {
                            final allMilestones =
                                allMsSnap.data ?? const <GoalMilestone>[];
                            final milestones = allMilestones
                                .where((m) => m.goalId == curGoal.id)
                                .toList()
                              ..sort(
                                  (a, b) => a.sortOrder.compareTo(b.sortOrder));
                            return StreamBuilder<List<GoalRelationship>>(
                              stream: db.select(db.goalRelationships).watch(),
                              builder: (ctx, relSnap) {
                                final allRels =
                                    relSnap.data ?? const <GoalRelationship>[];
                                final curRels = allRels
                                    .where((r) =>
                                        r.fromGoalId == curGoal.id ||
                                        r.toGoalId == curGoal.id)
                                    .toList();
                                final pct = computeGoalProgressPct(
                                  curGoal,
                                  liveAllGoals,
                                  allMilestones,
                                  compHabitIds,
                                );
                                final linkedHabitIds =
                                    getLinkedHabitIdsFromGoal(curGoal);
                                final linkedHabits = allHabits
                                    .where(
                                        (h) => linkedHabitIds.contains(h.id))
                                    .toList();
                                final unlinkedHabits = allHabits
                                    .where(
                                        (h) => !linkedHabitIds.contains(h.id))
                                    .toList();

                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Top Overview / Mind Map switcher
                                    Row(
                                      children: [
                                        SegmentedButton<bool>(
                                          segments: const [
                                            ButtonSegment(
                                              value: false,
                                              icon: Icon(
                                                  LucideIcons.layout_list,
                                                  size: 15),
                                              label: Text('Overview'),
                                            ),
                                            ButtonSegment(
                                              value: true,
                                              icon: Icon(
                                                  LucideIcons.git_branch,
                                                  size: 15),
                                              label: Text('Mind Map'),
                                            ),
                                          ],
                                          selected: {showMindMap},
                                          onSelectionChanged: (s) => setSheet(
                                              () => showMindMap = s.first),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          tooltip: 'Edit',
                                          icon: const Icon(LucideIcons.pencil,
                                              size: 18),
                                          onPressed: () async {
                                            final hItems = await db
                                                .select(db.lifeMemories)
                                                .get();
                                            if (ctx.mounted) {
                                              await _openEditGoalDialog(
                                                  curGoal, hItems);
                                            }
                                          },
                                        ),
                                        IconButton(
                                          tooltip: 'Delete',
                                          icon: const Icon(LucideIcons.trash,
                                              size: 18, color: Colors.red),
                                          onPressed: () async {
                                            await _deleteGoalCascade(
                                                curGoal.id, liveAllGoals);
                                            if (ctx.mounted) {
                                              Navigator.pop(ctx);
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    if (showMindMap)
                                      Expanded(
                                        child: GoalMindMapCanvas(
                                          rootGoals: [curGoal],
                                          allGoals: liveAllGoals,
                                          allMilestones: allMilestones,
                                          allRelationships: allRels,
                                          completedHabitIdsToday: compHabitIds,
                                          selectedGoalId: curGoal.id,
                                          title:
                                              '${curGoal.name} — Hierarchy',
                                          height: double.infinity,
                                          onToggleDone: _toggleGoalComplete,
                                          onSelectGoal: (picked) {
                                            if (picked.id == curGoal.id) return;
                                            Navigator.pop(ctx);
                                            _openGoalDetailSheet(
                                                picked, liveAllGoals);
                                          },
                                        ),
                                      )
                                    else
                                      Expanded(
                                        child: SingleChildScrollView(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Row(
                                                children: [
                                                  QuestProgressRing(
                                                    pct: pct,
                                                    color: qMeta.accent,
                                                    size: 54,
                                                    strokeWidth: 5.5,
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          curGoal.name,
                                                          style: const TextStyle(
                                                            fontSize: 18,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            height: 3),
                                                        Wrap(
                                                          spacing: 6,
                                                          runSpacing: 4,
                                                          children: [
                                                            MithGlassPill(
                                                              label: qMeta
                                                                  .singular,
                                                              color:
                                                                  qMeta.accent,
                                                            ),
                                                            MithGlassPill(
                                                              label: curGoal
                                                                  .pillar,
                                                            ),
                                                            if (curGoal
                                                                .targetDate
                                                                .isNotEmpty)
                                                              MithGlassPill(
                                                                icon: LucideIcons
                                                                    .calendar,
                                                                label:
                                                                    'Due ${_fmtDmy(curGoal.targetDate)}',
                                                              ),
                                                          ],
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (curGoal
                                                  .description.isNotEmpty) ...[
                                                const SizedBox(height: 10),
                                                Text(curGoal.description,
                                                    style: TextStyle(
                                                        fontSize: 13,
                                                        color: Theme.of(ctx)
                                                            .colorScheme
                                                            .onSurfaceVariant)),
                                              ],
                                              if (reward.isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: Chip(
                                                    avatar: const Icon(
                                                        LucideIcons.gift,
                                                        size: 16,
                                                        color:
                                                            Color(0xFFD97706)),
                                                    label: Text(
                                                        'Reward: $reward'),
                                                  ),
                                                ),
                                              ],
                                              if (isJar) ...[
                                                const SizedBox(height: 12),
                                                Card(
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(
                                                            14),
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            MasonJarVisual(
                                                              current: jarCur,
                                                              capacity: jarCap,
                                                              style: style,
                                                              color: MithPillars
                                                                      .byName(curGoal
                                                                          .pillar)
                                                                  .color,
                                                              width: 78,
                                                              height: 98,
                                                            ),
                                                            const SizedBox(
                                                                width: 14),
                                                            Expanded(
                                                              child: Column(
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .start,
                                                                children: [
                                                                  Text(
                                                                    'Jar Progress: $jarCur / $jarCap ($style)',
                                                                    style: const TextStyle(
                                                                        fontWeight:
                                                                            FontWeight.w800),
                                                                  ),
                                                                  const SizedBox(
                                                                      height:
                                                                          2),
                                                                  Text(
                                                                    'Lifetime drops: $jarLifetime',
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      color: Theme.of(ctx)
                                                                          .colorScheme
                                                                          .onSurfaceVariant,
                                                                    ),
                                                                  ),
                                                                  if (jarsCompleted >
                                                                      0) ...[
                                                                    const SizedBox(
                                                                        height:
                                                                            6),
                                                                    Text(
                                                                      'Completed Jars: $jarsCompleted '
                                                                      '(Liquid: ${completedJars.where((c) => (c as Map)['style'] == 'liquid').length}, '
                                                                      'Coins: ${completedJars.where((c) => (c as Map)['style'] == 'coins').length})',
                                                                      style: const TextStyle(
                                                                          fontSize:
                                                                              12,
                                                                          fontWeight:
                                                                              FontWeight.w700),
                                                                    ),
                                                                  ],
                                                                ],
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(
                                                            height: 10),
                                                        Wrap(
                                                          spacing: 8,
                                                          children: [
                                                            FilledButton.icon(
                                                              onPressed: () =>
                                                                  _openAddJarDropDialog(
                                                                      curGoal,
                                                                      curCfg),
                                                              icon: const Icon(
                                                                  LucideIcons
                                                                      .plus,
                                                                  size: 17),
                                                              label: Text(
                                                                  'Add ${style == 'coins' ? 'Coin' : 'Drop'}'),
                                                            ),
                                                            if (jarCur >=
                                                                jarCap)
                                                              FilledButton
                                                                  .tonal(
                                                                onPressed:
                                                                    () async {
                                                                  final nextJars =
                                                                      jarsCompleted +
                                                                          1;
                                                                  final overflow =
                                                                      (jarCur -
                                                                              jarCap)
                                                                          .clamp(
                                                                              0,
                                                                              99999);
                                                                  final updatedCfg =
                                                                      Map<String,
                                                                              dynamic>.from(
                                                                          curCfg);
                                                                  updatedCfg[
                                                                          'jar_current'] =
                                                                      overflow;
                                                                  updatedCfg[
                                                                          'jars_completed'] =
                                                                      nextJars;
                                                                  updatedCfg[
                                                                      'completed_jars'] = [
                                                                    {
                                                                      'id': _uuid
                                                                          .v4(),
                                                                      'jar_number':
                                                                          nextJars,
                                                                      'style':
                                                                          style,
                                                                      'capacity':
                                                                          jarCap,
                                                                      'reward':
                                                                          reward,
                                                                      'completed_date':
                                                                          TimezoneService.instance.todayKey(),
                                                                    },
                                                                    ...completedJars,
                                                                  ];
                                                                  await (db.update(
                                                                          db.goals)
                                                                        ..where((r) =>
                                                                            r.id.equals(curGoal.id)))
                                                                      .write(
                                                                          GoalsCompanion(
                                                                    currentValue:
                                                                        Value(
                                                                            overflow),
                                                                    revision: Value(
                                                                        curGoal.revision +
                                                                            1),
                                                                    sourceConfigJson:
                                                                        Value(jsonEncode(
                                                                            updatedCfg)),
                                                                    updatedAt: Value(
                                                                        DateTime.now()
                                                                            .toUtc()),
                                                                  ));
                                                                  ref
                                                                      .read(
                                                                          mithDbSyncServiceProvider)
                                                                      .triggerImmediateSync();
                                                                  if (reward
                                                                      .isNotEmpty) {
                                                                    await _showRewardUnlockedDialog(
                                                                        curGoal
                                                                            .name,
                                                                        reward);
                                                                  }
                                                                },
                                                                child: const Text(
                                                                    'Claim Jar Reward'),
                                                              ),
                                                          ],
                                                        ),
                                                        if (jarLogs
                                                            .isNotEmpty) ...[
                                                          const SizedBox(
                                                              height: 10),
                                                          const Text(
                                                              'Contributions:',
                                                              style: TextStyle(
                                                                  fontSize: 12,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700)),
                                                          for (final rawLog
                                                              in jarLogs
                                                                  .take(8))
                                                            Builder(
                                                                builder: (_) {
                                                              final log = rawLog
                                                                  as Map<String,
                                                                      dynamic>;
                                                              final lid =
                                                                  '${log['id'] ?? ''}';
                                                              final calId = log[
                                                                  'calendar_event_id'];
                                                              return ListTile(
                                                                dense: true,
                                                                contentPadding:
                                                                    EdgeInsets
                                                                        .zero,
                                                                title: Text(
                                                                  '${log['date_key'] ?? ''} ${log['location'] ?? ''}'
                                                                      .trim(),
                                                                ),
                                                                subtitle: Text(
                                                                  '${log['metric'] ?? ''} ${log['note'] ?? ''}'
                                                                      .trim(),
                                                                ),
                                                                trailing:
                                                                    IconButton(
                                                                  icon: const Icon(
                                                                      LucideIcons
                                                                          .trash,
                                                                      size: 17),
                                                                  onPressed:
                                                                      () async {
                                                                    final updatedCfg =
                                                                        Map<String, dynamic>.from(
                                                                            curCfg);
                                                                    updatedCfg[
                                                                        'jar_logs'] = jarLogs
                                                                        .where((x) =>
                                                                            (x as Map)['id'] !=
                                                                            lid)
                                                                        .toList();
                                                                    updatedCfg['jar_current'] =
                                                                        (jarCur -
                                                                                1)
                                                                            .clamp(0,
                                                                                99999);
                                                                    updatedCfg['jar_lifetime_total'] =
                                                                        (jarLifetime -
                                                                                1)
                                                                            .clamp(0,
                                                                                999999);
                                                                    if (calId
                                                                            is String &&
                                                                        calId
                                                                            .isNotEmpty) {
                                                                      await (db.delete(db.calendarEvents)
                                                                            ..where((c) => c.id.equals(calId)))
                                                                          .go();
                                                                    }
                                                                    await (db.update(
                                                                            db.goals)
                                                                          ..where((r) =>
                                                                              r.id.equals(curGoal.id)))
                                                                        .write(
                                                                            GoalsCompanion(
                                                                      currentValue:
                                                                          Value((jarCur - 1).clamp(
                                                                              0,
                                                                              99999)),
                                                                      revision:
                                                                          Value(curGoal.revision +
                                                                              1),
                                                                      sourceConfigJson:
                                                                          Value(jsonEncode(updatedCfg)),
                                                                      updatedAt:
                                                                          Value(DateTime.now().toUtc()),
                                                                    ));
                                                                    ref
                                                                        .read(
                                                                            mithDbSyncServiceProvider)
                                                                        .triggerImmediateSync();
                                                                  },
                                                                ),
                                                              );
                                                            }),
                                                        ],
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              const SizedBox(height: 12),
                                              StreamBuilder<List<HabitCompletion>>(
                                                stream: db.select(db.habitCompletions).watch(),
                                                builder: (_, compSnap) {
                                                  final allComps = compSnap.data ?? const <HabitCompletion>[];
                                                  final counts = <String, int>{};
                                                  for (final hc in allComps) {
                                                    if (linkedHabitIds.contains(hc.habitId)) {
                                                      counts[hc.dateKey] = (counts[hc.dateKey] ?? 0) + 1;
                                                    }
                                                  }
                                                  for (final jl in jarLogs) {
                                                    if (jl is Map && jl['date_key'] is String) {
                                                      final dk = jl['date_key'] as String;
                                                      counts[dk] = (counts[dk] ?? 0) + 1;
                                                    }
                                                  }
                                                  if (curGoal.status == 'completed') {
                                                    final dk = curGoal.updatedAt.toIso8601String().substring(0, 10);
                                                    counts[dk] = (counts[dk] ?? 0) + 1;
                                                  }
                                                  return ActivityHeatmap(
                                                    title: '${curGoal.name} — Activity Heatmap',
                                                    countsByDate: counts,
                                                  );
                                                },
                                              ),
                                              const SizedBox(height: 12),
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Text(
                                                      'Sub-goals & Actions (${kids.length})',
                                                      style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700)),
                                                  TextButton.icon(
                                                    onPressed: () =>
                                                        _openAddSubgoalDialog(
                                                            curGoal),
                                                    icon: const Icon(
                                                        LucideIcons.plus,
                                                        size: 17),
                                                    label: const Text('Add'),
                                                  ),
                                                ],
                                              ),
                                              for (final child in kids)
                                                Builder(builder: (_) {
                                                  final cCfg = _decodeJson(
                                                      child.sourceConfigJson);
                                                  final isAct =
                                                      cCfg['is_action'] == true;
                                                  return ListTile(
                                                    dense: true,
                                                    contentPadding:
                                                        EdgeInsets.zero,
                                                    leading: Checkbox(
                                                      value: child.status ==
                                                          'completed',
                                                      onChanged: (_) =>
                                                          _toggleGoalComplete(
                                                              child),
                                                    ),
                                                    title: Text(child.name,
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          decoration: child
                                                                      .status ==
                                                                  'completed'
                                                              ? TextDecoration
                                                                  .lineThrough
                                                              : null,
                                                        )),
                                                    subtitle: Text(
                                                      isAct
                                                          ? 'Action'
                                                          : 'Sub-goal',
                                                      style: const TextStyle(
                                                          fontSize: 11),
                                                    ),
                                                    onTap: () {
                                                      Navigator.pop(ctx);
                                                      _openGoalDetailSheet(
                                                          child, liveAllGoals);
                                                    },
                                                    trailing: IconButton(
                                                      icon: const Icon(
                                                          LucideIcons.trash,
                                                          size: 17),
                                                      onPressed: () =>
                                                          _deleteGoalCascade(
                                                              child.id,
                                                              liveAllGoals),
                                                    ),
                                                  );
                                                }),
                                              const SizedBox(height: 10),
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Text(
                                                      'Habits (${linkedHabits.length})',
                                                      style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700)),
                                                  Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      TextButton(
                                                        onPressed: () =>
                                                            _openCreateLinkedHabitDialog(
                                                                curGoal),
                                                        child: const Text(
                                                            '+ New Habit'),
                                                      ),
                                                      if (unlinkedHabits
                                                          .isNotEmpty)
                                                        PopupMenuButton<String>(
                                                          icon: const Icon(
                                                              LucideIcons.link,
                                                              size: 17),
                                                          tooltip:
                                                              'Link Existing Habit',
                                                          onSelected: (hid) =>
                                                              _toggleGoalHabitLink(
                                                                  curGoal,
                                                                  hid,
                                                                  true),
                                                          itemBuilder: (_) => [
                                                            for (final uh
                                                                in unlinkedHabits)
                                                              PopupMenuItem(
                                                                value: uh.id,
                                                                child: Text(
                                                                    uh.name),
                                                              ),
                                                          ],
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                              if (linkedHabits.isNotEmpty)
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 6,
                                                  children: [
                                                    for (final lh
                                                        in linkedHabits)
                                                      InputChip(
                                                        avatar: Icon(
                                                          compHabitIds.contains(
                                                                  lh.id)
                                                              ? LucideIcons
                                                                  .circle_check
                                                              : LucideIcons
                                                                  .flame,
                                                          size: 15,
                                                          color: compHabitIds
                                                                  .contains(
                                                                      lh.id)
                                                              ? const Color(
                                                                  0xFF16A36A)
                                                              : Colors.orange
                                                                  .shade700,
                                                        ),
                                                        label: Text(lh.name),
                                                        onPressed: () => ref
                                                            .read(
                                                                habitsRepositoryProvider)
                                                            .toggleHabitCompletion(
                                                              habitId: lh.id,
                                                              dateKey: todayKey,
                                                            ),
                                                        onDeleted: () =>
                                                            _toggleGoalHabitLink(
                                                                curGoal,
                                                                lh.id,
                                                                false),
                                                      ),
                                                  ],
                                                ),
                                              const SizedBox(height: 10),
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Text(
                                                      'Connected Quests (${curRels.length})',
                                                      style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700)),
                                                  TextButton.icon(
                                                    onPressed: () =>
                                                        _openConnectQuestDialog(
                                                            curGoal,
                                                            liveAllGoals),
                                                    icon: const Icon(
                                                        LucideIcons.link,
                                                        size: 16),
                                                    label:
                                                        const Text('Connect'),
                                                  ),
                                                ],
                                              ),
                                              for (final rel in curRels)
                                                Builder(builder: (_) {
                                                  final otherId =
                                                      rel.fromGoalId ==
                                                              curGoal.id
                                                          ? rel.toGoalId
                                                          : rel.fromGoalId;
                                                  final other = liveAllGoals
                                                      .where((o) =>
                                                          o.id == otherId)
                                                      .firstOrNull;
                                                  if (other == null) {
                                                    return const SizedBox
                                                        .shrink();
                                                  }
                                                  return ListTile(
                                                    dense: true,
                                                    contentPadding:
                                                        EdgeInsets.zero,
                                                    leading: const Icon(
                                                        LucideIcons.git_branch,
                                                        size: 16),
                                                    title: Text(other.name,
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight
                                                                    .w600)),
                                                    subtitle:
                                                        Text(rel.relationType),
                                                    onTap: () {
                                                      Navigator.pop(ctx);
                                                      _openGoalDetailSheet(
                                                          other, liveAllGoals);
                                                    },
                                                    trailing: IconButton(
                                                      icon: const Icon(
                                                          LucideIcons.trash,
                                                          size: 16),
                                                      onPressed: () async {
                                                        await (db.delete(db
                                                                .goalRelationships)
                                                              ..where((r) => r
                                                                  .id
                                                                  .equals(
                                                                      rel.id)))
                                                            .go();
                                                        ref
                                                            .read(
                                                                mithDbSyncServiceProvider)
                                                            .triggerImmediateSync();
                                                      },
                                                    ),
                                                  );
                                                }),
                                              const SizedBox(height: 10),
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Text(
                                                      'Milestones (${milestones.length})',
                                                      style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700)),
                                                  TextButton.icon(
                                                    onPressed: () =>
                                                        _openAddMilestoneDialog(
                                                            curGoal),
                                                    icon: const Icon(
                                                        LucideIcons.plus,
                                                        size: 16),
                                                    label:
                                                        const Text('Milestone'),
                                                  ),
                                                ],
                                              ),
                                              for (final m in milestones)
                                                ListTile(
                                                  dense: true,
                                                  contentPadding:
                                                      EdgeInsets.zero,
                                                  leading: Checkbox(
                                                    value: m.isCompleted,
                                                    onChanged: (val) async {
                                                      final now = DateTime.now()
                                                          .toUtc();
                                                      final done = val == true;
                                                      await (db.update(db
                                                                  .goalMilestones)
                                                                ..where((r) => r
                                                                    .id
                                                                    .equals(
                                                                        m.id)))
                                                          .write(
                                                              GoalMilestonesCompanion(
                                                        isCompleted:
                                                            Value(done),
                                                        completedAt: Value(
                                                            done ? now : null),
                                                        revision: Value(
                                                            m.revision + 1),
                                                        updatedAt: Value(now),
                                                      ));
                                                      ref
                                                          .read(
                                                              mithDbSyncServiceProvider)
                                                          .triggerImmediateSync();
                                                    },
                                                  ),
                                                  title: Text(
                                                    m.title,
                                                    style: TextStyle(
                                                      decoration: m.isCompleted
                                                          ? TextDecoration
                                                              .lineThrough
                                                          : null,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  trailing: IconButton(
                                                    icon: const Icon(
                                                        LucideIcons.trash,
                                                        size: 16),
                                                    onPressed: () async {
                                                      await (db.delete(db
                                                                  .goalMilestones)
                                                                ..where((r) => r
                                                                    .id
                                                                    .equals(
                                                                        m.id)))
                                                          .go();
                                                      ref
                                                          .read(
                                                              mithDbSyncServiceProvider)
                                                          .triggerImmediateSync();
                                                    },
                                                  ),
                                                ),
                                              if (!isJar) ...[
                                                const SizedBox(height: 12),
                                                FilledButton.icon(
                                                  onPressed: () =>
                                                      _toggleGoalComplete(
                                                          curGoal),
                                                  icon: const Icon(
                                                      LucideIcons.check),
                                                  label: Text(curGoal.status ==
                                                          'completed'
                                                      ? 'Completed (Tap to Reopen)'
                                                      : 'Mark Completed'),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            );
                          },
                        );
                      },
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

  Future<void> _openAddJarDropDialog(
      Goal g, Map<String, dynamic> curCfg) async {
    final db = ref.read(appDatabaseProvider);
    final locCtrl = TextEditingController();
    final metricCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var dateKey = TimezoneService.instance.todayKey();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Log to ${g.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate:
                          TimezoneService.instance.parseDateKey(dateKey),
                      firstDate: DateTime(2015),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) {
                      setD(() => dateKey =
                          TimezoneService.instance.dateKeyFor(picked));
                    }
                  },
                  icon: const Icon(LucideIcons.calendar_1, size: 16),
                  label: Text('Date (Calendar): $dateKey'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: locCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Location', hintText: 'e.g. Apollo Hospital'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: metricCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Metric / Amount', hintText: 'e.g. 350 ml'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'Optional Note'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final now = DateTime.now().toUtc();
                final calId = _uuid.v4();
                final metric = metricCtrl.text.trim();
                final loc = locCtrl.text.trim();
                final note = noteCtrl.text.trim();
                await db.into(db.calendarEvents).insert(
                      CalendarEventsCompanion.insert(
                        id: calId,
                        calendarId: const Value('mithos_commitments'),
                        title: metric.isNotEmpty
                            ? '${g.name} ($metric)'
                            : g.name,
                        description: Value(note),
                        location: Value(loc),
                        startTime: DateTime.parse('${dateKey}T09:00:00Z'),
                        endTime: DateTime.parse('${dateKey}T10:00:00Z'),
                        isAllDay: const Value(true),
                        dateKey: dateKey,
                        syncedAt: now,
                      ),
                    );

                final jarCur =
                    ((curCfg['jar_current'] as num?)?.toInt() ?? 0) + 1;
                final jarLife =
                    ((curCfg['jar_lifetime_total'] as num?)?.toInt() ?? 0) + 1;
                final logs = (curCfg['jar_logs'] as List<dynamic>?) ?? const [];
                final updated = Map<String, dynamic>.from(curCfg);
                updated['jar_current'] = jarCur;
                updated['jar_lifetime_total'] = jarLife;
                updated['jar_logs'] = [
                  {
                    'id': _uuid.v4(),
                    'date_key': dateKey,
                    'location': loc,
                    'metric': metric,
                    'note': note,
                    'calendar_event_id': calId,
                  },
                  ...logs,
                ];
                await (db.update(db.goals)..where((r) => r.id.equals(g.id)))
                    .write(GoalsCompanion(
                  currentValue: Value(jarCur),
                  revision: Value(g.revision + 1),
                  sourceConfigJson: Value(jsonEncode(updated)),
                  updatedAt: Value(now),
                ));
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddSubgoalDialog(Goal parent) async {
    final db = ref.read(appDatabaseProvider);
    final nameCtrl = TextEditingController();
    var isAction = false;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Add inside ${parent.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration:
                    const InputDecoration(labelText: 'Sub-goal or Action'),
              ),
              CheckboxListTile(
                value: isAction,
                onChanged: (v) => setD(() => isAction = v == true),
                title: const Text('Mark as Action'),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final parentCfg = _decodeJson(parent.sourceConfigJson);
                final inheritedHabits =
                    ((parentCfg['linked_habit_ids'] as List?) ?? const [])
                        .map((e) => '$e')
                        .where((s) => s.isNotEmpty)
                        .toList();
                await db.into(db.goals).insert(
                      GoalsCompanion.insert(
                        id: _uuid.v4(),
                        name: nameCtrl.text.trim(),
                        parentGoalId: Value(parent.id),
                        pillar: Value(parent.pillar),
                        category: Value(parent.category),
                        questPillar: Value(parent.questPillar),
                        sourceConfigJson: Value(jsonEncode({
                          'is_action': isAction,
                          'linked_habit_ids': inheritedHabits,
                        })),
                        createdAt: DateTime.now().toUtc(),
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddVersionDialog(List<LifeVersion> existing) async {
    final db = ref.read(appDatabaseProvider);
    final nameCtrl = TextEditingController();
    final stageCtrl = TextEditingController();
    final quoteCtrl = TextEditingController();
    var makeCurrent = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('New Life Version'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Version Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: stageCtrl,
                decoration:
                    const InputDecoration(labelText: 'Life Stage / Era'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: quoteCtrl,
                decoration: const InputDecoration(labelText: 'Defining Quote'),
              ),
              CheckboxListTile(
                value: makeCurrent,
                onChanged: (v) => setD(() => makeCurrent = v == true),
                title: const Text('Declare as Current Version'),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().toUtc();
                if (makeCurrent) {
                  for (final v
                      in existing.where((x) => _isCurrentVer(x))) {
                    await (db.update(db.lifeVersions)
                          ..where((r) => r.id.equals(v.id)))
                        .write(LifeVersionsCompanion(
                      status: const Value('completed'),
                      revision: Value(v.revision + 1),
                      updatedAt: Value(now),
                    ));
                  }
                }
                final nextNum = existing.fold<int>(
                        0, (m, x) => x.versionNumber > m ? x.versionNumber : m) +
                    1;
                await db.into(db.lifeVersions).insert(
                      LifeVersionsCompanion.insert(
                        id: _uuid.v4(),
                        versionNumber: Value(nextNum),
                        name: nameCtrl.text.trim(),
                        lifeStage: Value(stageCtrl.text.trim()),
                        definingQuote: Value(quoteCtrl.text.trim()),
                        status: Value(makeCurrent ? 'current' : 'completed'),
                        createdAt: now,
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddHappinessDialog(
    String? currentVersionId, {
    String initialKind = 'thing',
  }) async {
    final db = ref.read(appDatabaseProvider);
    final titleCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var kind = initialKind;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('What Makes Me Happy'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'thing', label: Text('Thing')),
                  ButtonSegment(value: 'place', label: Text('Place')),
                ],
                selected: {kind},
                onSelectionChanged: (s) => setD(() => kind = s.first),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                    labelText: 'Thing or Place',
                    hintText: 'e.g. Watch a sitcom episode, Evening walk'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Optional Note'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await db.into(db.lifeMemories).insert(
                      LifeMemoriesCompanion.insert(
                        id: _uuid.v4(),
                        memoryType: const Value('happiness'),
                        title: titleCtrl.text.trim(),
                        content: Value(noteCtrl.text.trim()),
                        eventDate: Value(TimezoneService.instance.todayKey()),
                        datePrecision: Value(kind),
                        lifeVersionId: Value(currentVersionId),
                        createdAt: DateTime.now().toUtc(),
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddMilestoneDialog(Goal parent) async {
    final db = ref.read(appDatabaseProvider);
    final titleCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add Milestone — ${parent.name}'),
        content: TextField(
          controller: titleCtrl,
          decoration: const InputDecoration(labelText: 'Milestone / Action'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              final now = DateTime.now().toUtc();
              await db.into(db.goalMilestones).insert(
                    GoalMilestonesCompanion.insert(
                      id: _uuid.v4(),
                      goalId: parent.id,
                      title: titleCtrl.text.trim(),
                      createdAt: now,
                      updatedAt: Value(now),
                    ),
                  );
              ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddBucketItemDialog() async {
    final db = ref.read(appDatabaseProvider);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    var pillar = 'Life';
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('New Bucket List Item'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Experience / Item'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: pillar,
                decoration: const InputDecoration(labelText: 'Life Pillar'),
                items: const ['Body', 'Mind', 'Career', 'Heart', 'Life']
                    .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (v) => setD(() => pillar = v ?? 'Life'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                decoration:
                    const InputDecoration(labelText: 'Notes (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().toUtc();
                await db.into(db.mithquestItems).insert(
                      MithquestItemsCompanion.insert(
                        id: _uuid.v4(),
                        pillar: pillar,
                        title: titleCtrl.text.trim(),
                        description: Value(descCtrl.text.trim()),
                        status: const Value('pending'),
                        createdAt: now,
                        updatedAt: Value(now),
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openVersionDetailSheet(LifeVersion v) async {
    final db = ref.read(appDatabaseProvider);
    final narrative = _decodeJson(v.narrativeJson);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    child: Text('V${v.versionNumber}'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                        Text(
                          '${v.lifeStage} • ${v.status.toUpperCase()}'
                          '${v.startAge != null ? ' • Age ${v.startAge}${v.endAge != null ? '–${v.endAge}' : '+'}' : ''}',
                          style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(ctx)
                                  .colorScheme
                                  .onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (!_isCurrentVer(v))
                    FilledButton.tonal(
                      onPressed: () async {
                        final now = DateTime.now().toUtc();
                        final all = await db.select(db.lifeVersions).get();
                        for (final other in all.where(_isCurrentVer)) {
                          await (db.update(db.lifeVersions)
                                ..where((r) => r.id.equals(other.id)))
                              .write(LifeVersionsCompanion(
                            status: const Value('completed'),
                            revision: Value(other.revision + 1),
                            updatedAt: Value(now),
                          ));
                        }
                        await (db.update(db.lifeVersions)
                              ..where((r) => r.id.equals(v.id)))
                            .write(LifeVersionsCompanion(
                          status: const Value('current'),
                          revision: Value(v.revision + 1),
                          updatedAt: Value(now),
                        ));
                        ref
                            .read(mithDbSyncServiceProvider)
                            .triggerImmediateSync();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Declare Current'),
                    )
                  else
                    OutlinedButton(
                      onPressed: () async {
                        await (db.update(db.lifeVersions)
                              ..where((r) => r.id.equals(v.id)))
                            .write(LifeVersionsCompanion(
                          status: const Value('completed'),
                          revision: Value(v.revision + 1),
                          updatedAt: Value(DateTime.now().toUtc()),
                        ));
                        ref
                            .read(mithDbSyncServiceProvider)
                            .triggerImmediateSync();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Finish Version'),
                    ),
                ],
              ),
              if (v.definingQuote.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('"${v.definingQuote}"',
                        style: const TextStyle(
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
              if (v.essenceQuote.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Essence',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Theme.of(ctx).colorScheme.primary)),
                const SizedBox(height: 4),
                Text(v.essenceQuote),
              ],
              if (narrative.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Chapter Narrative',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 8),
                for (final entry in narrative.entries)
                  if (entry.value != null && '${entry.value}'.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.key.replaceAll('_', ' ').toUpperCase(),
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(ctx).colorScheme.primary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entry.value is List
                                ? (entry.value as List).join('\n• ')
                                : '${entry.value}',
                          ),
                        ],
                      ),
                    ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAddMemoryDialog(String? currentVersionId) async {
    final db = ref.read(appDatabaseProvider);
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    var memType = 'achievement';
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Add Life Memory'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: memType,
                  decoration: const InputDecoration(labelText: 'Memory Type'),
                  items: const [
                    DropdownMenuItem(
                        value: 'achievement', child: Text('Achievement')),
                    DropdownMenuItem(value: 'lesson', child: Text('Lesson')),
                    DropdownMenuItem(
                        value: 'difficult', child: Text('Difficult Moment')),
                    DropdownMenuItem(value: 'memory', child: Text('Memory')),
                    DropdownMenuItem(
                        value: 'happiness', child: Text('Happiness')),
                  ],
                  onChanged: (v) => setD(() => memType = v ?? 'achievement'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: contentCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Details'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().toUtc();
                await db.into(db.lifeMemories).insert(
                      LifeMemoriesCompanion.insert(
                        id: _uuid.v4(),
                        memoryType: Value(memType),
                        title: titleCtrl.text.trim(),
                        content: Value(contentCtrl.text.trim()),
                        eventDate: Value(TimezoneService.instance.todayKey()),
                        datePrecision:
                            Value(memType == 'happiness' ? 'thing' : 'day'),
                        lifeVersionId: Value(currentVersionId),
                        createdAt: now,
                        updatedAt: Value(now),
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddTasteDialog(String? currentVersionId) async {
    final db = ref.read(appDatabaseProvider);
    final subjectCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'Movie');
    final periodCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var pref = 'favourite';
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Add Evolving Taste'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: subjectCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Subject (Movie, Song, Book, Game...)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: catCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Category',
                      hintText: 'Movie, TV Show, Music, Book, Game, Actor'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: pref,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(
                        value: 'favourite', child: Text('Favourite')),
                    DropdownMenuItem(value: 'enjoyed', child: Text('Enjoyed')),
                    DropdownMenuItem(
                        value: 'currently_interested',
                        child: Text('Currently Interested')),
                    DropdownMenuItem(
                        value: 'previously_interested',
                        child: Text('Past Interest')),
                    DropdownMenuItem(
                        value: 'explored', child: Text('Explored')),
                    DropdownMenuItem(
                        value: 'no_longer_interested',
                        child: Text('Avoided / Not For Me')),
                  ],
                  onChanged: (v) => setD(() => pref = v ?? 'favourite'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: periodCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Period / Year'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (subjectCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().toUtc();
                await db.into(db.tasteHistory).insert(
                      TasteHistoryCompanion.insert(
                        id: _uuid.v4(),
                        subject: subjectCtrl.text.trim(),
                        category: Value(catCtrl.text.trim().isEmpty
                            ? 'general'
                            : catCtrl.text.trim()),
                        preferenceStatus: Value(pref),
                        startPeriod: Value(periodCtrl.text.trim()),
                        lifeVersionId: Value(currentVersionId),
                        notes: Value(notesCtrl.text.trim()),
                        createdAt: now,
                        updatedAt: Value(now),
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddTravelDialog(String? currentVersionId) async {
    final db = ref.read(appDatabaseProvider);
    final destCtrl = TextEditingController();
    final regionCtrl = TextEditingController();
    final placesCtrl = TextEditingController();
    final compCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Travel Memory'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: destCtrl,
                decoration: const InputDecoration(labelText: 'Destination'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: regionCtrl,
                decoration:
                    const InputDecoration(labelText: 'Country / Region'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: placesCtrl,
                decoration:
                    const InputDecoration(labelText: 'Places Visited'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: compCtrl,
                decoration: const InputDecoration(labelText: 'Companions'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (destCtrl.text.trim().isEmpty) return;
              final now = DateTime.now().toUtc();
              final today = TimezoneService.instance.todayKey();
              await db.into(db.travelHistory).insert(
                    TravelHistoryCompanion.insert(
                      id: _uuid.v4(),
                      destination: destCtrl.text.trim(),
                      countryRegion: Value(regionCtrl.text.trim()),
                      startDate: Value(today),
                      endDate: Value(today),
                      placesVisited: Value(placesCtrl.text.trim()),
                      companions: Value(compCtrl.text.trim()),
                      notes: Value(notesCtrl.text.trim()),
                      lifeVersionId: Value(currentVersionId),
                      createdAt: now,
                      updatedAt: Value(now),
                    ),
                  );
              ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _openReviewDetailSheet(Review r) async {
    final stats = _decodeJson(r.statsSnapshotJson);
    final refl = _decodeJson(r.reflectionsJson);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${r.periodType.toUpperCase()} · ${r.periodKey}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('${_fmtDmy(r.startDate)} → ${_fmtDmy(r.endDate)}',
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
              if (stats.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final e in stats.entries)
                      Chip(label: Text('${e.key}: ${e.value}')),
                  ],
                ),
              ],
              if (r.summaryMarkdown.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(r.summaryMarkdown),
              ],
              if (refl.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final e in refl.entries)
                  if ('${e.value}'.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.key.toUpperCase(),
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(ctx).colorScheme.primary)),
                          Text('${e.value}'),
                        ],
                      ),
                    ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveWeeklyReview() async {
    final db = ref.read(appDatabaseProvider);
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final nowUtc = DateTime.now().toUtc();
    final now = DateTime.now();
    final endStr = now.toIso8601String().substring(0, 10);
    final startStr =
        now.subtract(const Duration(days: 6)).toIso8601String().substring(0, 10);
    final summary =
        'Weekly Review (${_fmtDmy(startStr)} to ${_fmtDmy(endStr)})\n\nWent Well:\n${_wentWellCtrl.text.trim()}\n\nLearned:\n${_learnedCtrl.text.trim()}';
    final objectivesList = _objectivesCtrl.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    await db.into(db.reviews).insertOnConflictUpdate(
          ReviewsCompanion.insert(
            id: 'rev_w_$endStr',
            periodType: const Value('weekly'),
            periodKey: 'weekly_$endStr',
            startDate: startStr,
            endDate: endStr,
            statsSnapshotJson:
                Value(jsonEncode(_prefill?['look_back'] ?? {})),
            reflectionsJson: Value(jsonEncode({
              'wentWell': _wentWellCtrl.text.trim(),
              'learned': _learnedCtrl.text.trim(),
            })),
            objectivesJson: Value(jsonEncode(objectivesList)),
            summaryMarkdown: Value(summary),
            status: const Value('completed'),
            createdAt: nowUtc,
            updatedAt: Value(nowUtc),
          ),
        );
    syncSvc.triggerImmediateSync();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Weekly review saved & syncing to MithDB')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(switch (widget.singlePillarMode) {
          'nicle' => 'MithNicle — The Past',
          'quest' => 'MithQuest — The Future',
          _ => 'MithNicle & MithQuest',
        }),
        actions: [
          if (_syncing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: 'Sync with MithDB',
              icon: const Icon(LucideIcons.refresh_ccw),
              onPressed: _forceFullSync,
            ),
        ],
        bottom: widget.singlePillarMode == 'quest'
            ? null
            : TabBar(
                controller: _tabs,
                tabs: widget.singlePillarMode == 'nicle'
                    ? const [
                        Tab(text: 'MithNicle'),
                        Tab(text: 'Reviews'),
                      ]
                    : const [
                        Tab(text: 'MithNicle'),
                        Tab(text: 'MithQuest'),
                        Tab(text: 'Reviews'),
                      ],
              ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          if (widget.singlePillarMode != 'quest')
            // TAB 1: MITHNICLE (Current & Past Versions, Happiness Things/Places, Tastes + Library Link, Memories, Travel)
            StreamBuilder<List<LifeVersion>>(
            stream: (db.select(db.lifeVersions)
                  ..orderBy([(v) => OrderingTerm.desc(v.versionNumber)]))
                .watch(),
            builder: (context, vSnap) {
              final versions = (vSnap.data ?? const [])
                  .where((v) => v.status.trim().toLowerCase() != 'future')
                  .toList();
              final currentVer = versions.where(_isCurrentVer).firstOrNull;
              final pastVersions =
                  versions.where((v) => !_isCurrentVer(v)).toList();

              return StreamBuilder<List<LifeMemory>>(
                stream: (db.select(db.lifeMemories)
                      ..orderBy([(m) => OrderingTerm.desc(m.updatedAt)]))
                    .watch(),
                builder: (context, mSnap) {
                  final allMemories = mSnap.data ?? const [];
                  final happiness = allMemories
                      .where((m) =>
                          m.memoryType == 'happiness' ||
                          m.memoryType == 'happiness_thing' ||
                          m.memoryType == 'happiness_place')
                      .toList();
                  final happyThings = happiness
                      .where((m) =>
                          m.datePrecision != 'place' &&
                          m.memoryType != 'happiness_place')
                      .toList();
                  final happyPlaces = happiness
                      .where((m) =>
                          m.datePrecision == 'place' ||
                          m.memoryType == 'happiness_place')
                      .toList();

                  final filteredMemories = _memoryFilter == 'all'
                      ? allMemories
                      : allMemories
                          .where((m) => _memoryFilter == 'happiness'
                              ? (m.memoryType == 'happiness' ||
                                  m.memoryType == 'happiness_thing' ||
                                  m.memoryType == 'happiness_place')
                              : m.memoryType == _memoryFilter)
                          .toList();

                  return StreamBuilder<List<TasteHistoryData>>(
                    stream: (db.select(db.tasteHistory)
                          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
                        .watch(),
                    builder: (context, tSnap) {
                      final allTastes = tSnap.data ?? const [];

                      return StreamBuilder<List<LibraryItem>>(
                        stream: db.select(db.libraryItems).watch(),
                        builder: (context, libSnap) {
                          final allLibItems =
                              libSnap.data ?? const <LibraryItem>[];
                          final libByKey = <String, LibraryItem>{};
                          for (final li in allLibItems) {
                            final k = _normTasteLibKey(li.title);
                            if (k.isNotEmpty && !libByKey.containsKey(k)) {
                              libByKey[k] = li;
                            }
                          }

                          final tasteCats = <String>{
                            'All',
                            for (final t in allTastes) t.category,
                          }.toList();
                          final linkedTasteCount = allTastes
                              .where((t) => libByKey
                                  .containsKey(_normTasteLibKey(t.subject)))
                              .length;

                          final q = _tasteQuery.trim().toLowerCase();
                          final filteredTastes = allTastes.where((t) {
                            if (_tasteCatFilter != 'All' &&
                                t.category != _tasteCatFilter) {
                              return false;
                            }
                            if (_tasteStatusFilter != 'all' &&
                                t.preferenceStatus.trim().toLowerCase() !=
                                    _tasteStatusFilter) {
                              return false;
                            }
                            if (_tasteLibOnly &&
                                !libByKey.containsKey(
                                    _normTasteLibKey(t.subject))) {
                              return false;
                            }
                            if (q.isNotEmpty &&
                                !'${t.subject} ${t.category} ${t.notes}'
                                    .toLowerCase()
                                    .contains(q)) {
                              return false;
                            }
                            return true;
                          }).toList();

                          return StreamBuilder<List<TravelHistoryData>>(
                            stream: (db.select(db.travelHistory)
                                  ..orderBy(
                                      [(tr) => OrderingTerm.desc(tr.startDate)]))
                                .watch(),
                            builder: (context, trSnap) {
                              final travels = trSnap.data ?? const [];

                              Widget buildVersionCard(LifeVersion v) {
                                final isCurr = _isCurrentVer(v);
                                final vColor = CategoryIcons.parseHex(
                                    v.colorHex, cs.primary);
                                final vTastes = allTastes
                                    .where((t) => t.lifeVersionId == v.id)
                                    .toList();
                                final vHappy = happiness
                                    .where((h) => h.lifeVersionId == v.id)
                                    .toList();
                                return MithGlossyCard(
                                  accentBorder: isCurr ? vColor : null,
                                  padding: const EdgeInsets.all(14),
                                  onTap: () => _openVersionDetailSheet(v),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  vColor,
                                                  vColor.withValues(
                                                      alpha: 0.72),
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              'V${v.versionNumber}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w900,
                                                color: Colors.white,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        v.name,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontSize: 15,
                                                        ),
                                                      ),
                                                    ),
                                                    if (isCurr)
                                                      const MithGlassPill(
                                                        icon:
                                                            LucideIcons.crown,
                                                        label: 'CURRENT',
                                                        color:
                                                            Color(0xFF16A36A),
                                                      ),
                                                  ],
                                                ),
                                                Text(
                                                  '${v.lifeStage}${(v.startAge != null || v.endAge != null) ? ' · Age ${v.startAge ?? "?"}–${v.endAge ?? "Now"}' : ''}',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: cs.onSurfaceVariant,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          PopupMenuButton<String>(
                                            onSelected: (act) async {
                                              final now =
                                                  DateTime.now().toUtc();
                                              if (act == 'current') {
                                                for (final other in versions
                                                    .where(_isCurrentVer)) {
                                                  await (db.update(
                                                          db.lifeVersions)
                                                        ..where((r) => r.id
                                                            .equals(other.id)))
                                                      .write(
                                                          LifeVersionsCompanion(
                                                    status: const Value(
                                                        'completed'),
                                                    revision: Value(
                                                        other.revision + 1),
                                                    updatedAt: Value(now),
                                                  ));
                                                }
                                                await (db.update(
                                                        db.lifeVersions)
                                                      ..where((r) =>
                                                          r.id.equals(v.id)))
                                                    .write(
                                                        LifeVersionsCompanion(
                                                  status:
                                                      const Value('current'),
                                                  revision:
                                                      Value(v.revision + 1),
                                                  updatedAt: Value(now),
                                                ));
                                              } else if (act == 'finish') {
                                                await (db.update(
                                                        db.lifeVersions)
                                                      ..where((r) =>
                                                          r.id.equals(v.id)))
                                                    .write(
                                                        LifeVersionsCompanion(
                                                  status:
                                                      const Value('completed'),
                                                  revision:
                                                      Value(v.revision + 1),
                                                  updatedAt: Value(now),
                                                ));
                                              } else if (act == 'delete') {
                                                await (db.delete(
                                                        db.lifeVersions)
                                                      ..where((r) =>
                                                          r.id.equals(v.id)))
                                                    .go();
                                              }
                                              ref
                                                  .read(
                                                      mithDbSyncServiceProvider)
                                                  .triggerImmediateSync();
                                            },
                                            itemBuilder: (_) => [
                                              if (!isCurr)
                                                const PopupMenuItem(
                                                    value: 'current',
                                                    child: Text(
                                                        'Declare as Current')),
                                              if (isCurr)
                                                const PopupMenuItem(
                                                    value: 'finish',
                                                    child: Text(
                                                        'Finish Version')),
                                              const PopupMenuItem(
                                                  value: 'delete',
                                                  child:
                                                      Text('Delete Version')),
                                            ],
                                          ),
                                        ],
                                      ),
                                      if (v.definingQuote.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          '"${v.definingQuote}"',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontStyle: FontStyle.italic,
                                            color: vColor,
                                          ),
                                        ),
                                      ],
                                      if (isCurr &&
                                          (vTastes.isNotEmpty ||
                                              vHappy.isNotEmpty)) ...[
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            MithGlassPill(
                                              icon: LucideIcons.gift,
                                              label:
                                                  '${vHappy.isNotEmpty ? vHappy.length : happiness.length} Happy Items',
                                              color: const Color(0xFF16A36A),
                                            ),
                                            MithGlassPill(
                                              icon: LucideIcons.disc_3,
                                              label:
                                                  '${vTastes.length} Version Tastes',
                                              color: cs.primary,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }

                              return ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 96),
                                children: [
                                  MithHeroBanner(
                                    badgeText: 'The Recorded Past',
                                    title: currentVer != null
                                        ? 'V${currentVer.versionNumber} · ${currentVer.name}'
                                        : 'MithNicle · Life Archive',
                                    subtitle:
                                        'Life Versions (Current & Past), Happiness Divisions, Tastes Linked with Library & Travel.',
                                    icon: LucideIcons.clock,
                                    colors: const [
                                      Color(0xFF1E3A8A),
                                      Color(0xFF1D4ED8),
                                      Color(0xFF0866FF),
                                    ],
                                    bottom: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        MithGlassPill(
                                          icon: LucideIcons.layers,
                                          label: '${versions.length} versions',
                                          onDarkBanner: true,
                                        ),
                                        MithGlassPill(
                                          icon: LucideIcons.gift,
                                          label:
                                              '${happyThings.length} things · ${happyPlaces.length} places',
                                          onDarkBanner: true,
                                        ),
                                        MithGlassPill(
                                          icon: LucideIcons.disc_3,
                                          label:
                                              '${allTastes.length} tastes ($linkedTasteCount linked)',
                                          onDarkBanner: true,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        for (final sec in [
                                          (
                                            'overview',
                                            'Versions (${versions.length})'
                                          ),
                                          (
                                            'happiness',
                                            'Happy (${happiness.length})'
                                          ),
                                          (
                                            'tastes',
                                            'Tastes (${allTastes.length})'
                                          ),
                                          (
                                            'memories',
                                            'Memories (${allMemories.length})'
                                          ),
                                          (
                                            'travel',
                                            'Travel (${travels.length})'
                                          ),
                                        ])
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(right: 8),
                                            child: ChoiceChip(
                                              label: Text(sec.$2),
                                              selected: _nicleSection == sec.$1,
                                              onSelected: (_) => setState(
                                                  () => _nicleSection = sec.$1),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  if (_nicleSection == 'overview') ...[
                                    Row(
                                      children: [
                                        const Text('Current Version',
                                            style: TextStyle(
                                                fontWeight: FontWeight.w800)),
                                        const Spacer(),
                                        FilledButton.tonalIcon(
                                          onPressed: () =>
                                              _openAddVersionDialog(versions),
                                          icon: const Icon(LucideIcons.plus,
                                              size: 17),
                                          label: const Text('New Version'),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    if (currentVer != null)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 14),
                                        child: buildVersionCard(currentVer),
                                      )
                                    else
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 14),
                                        child: MithGlossyCard(
                                          accentBorder: cs.primary
                                              .withValues(alpha: 0.35),
                                          padding: const EdgeInsets.all(14),
                                          child: Row(
                                            children: [
                                              Icon(LucideIcons.crown,
                                                  color: cs.primary),
                                              const SizedBox(width: 12),
                                              const Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'No Current Version Active',
                                                      style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w800),
                                                    ),
                                                    Text(
                                                      'Create your current era or declare any past version as Current from its menu.',
                                                      style: TextStyle(
                                                          fontSize: 11.5),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Sync MithDB',
                                                onPressed:
                                                    _syncing ? null : _forceFullSync,
                                                icon: _syncing
                                                    ? const SizedBox(
                                                        width: 16,
                                                        height: 16,
                                                        child: CircularProgressIndicator(
                                                            strokeWidth: 2),
                                                      )
                                                    : const Icon(
                                                        LucideIcons.refresh_ccw,
                                                        size: 18),
                                              ),
                                              FilledButton.tonal(
                                                onPressed: () =>
                                                    _openAddVersionDialog(
                                                        versions),
                                                child: const Text('Create'),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    Text(
                                      'Past Versions (${pastVersions.length})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 8),
                                    if (pastVersions.isEmpty &&
                                        currentVer == null)
                                      const EmptyState(
                                        icon: LucideIcons.clock,
                                        title: 'No Life Versions synced yet',
                                        subtitle:
                                            'Tap the refresh button at the top right to pull from MithDB.',
                                      )
                                    else
                                      for (final v in pastVersions)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 10),
                                          child: buildVersionCard(v),
                                        ),
                                    const SizedBox(height: 12),
                                    MithGlossyCard(
                                      padding: const EdgeInsets.all(14),
                                      onTap: () => setState(
                                          () => _nicleSection = 'happiness'),
                                      child: Row(
                                        children: [
                                          const Icon(LucideIcons.gift,
                                              color: Color(0xFF16A36A)),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'What Makes Me Happy (${happiness.length})',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800),
                                                ),
                                                Text(
                                                  '${happyThings.length} Things · ${happyPlaces.length} Places (linked to MithQuest Rewards)',
                                                  style: TextStyle(
                                                      fontSize: 11.5,
                                                      color:
                                                          cs.onSurfaceVariant),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(LucideIcons.chevron_right),
                                        ],
                                      ),
                                    ),
                                  ] else if (_nicleSection == 'happiness') ...[
                                    Row(
                                      children: [
                                        const Expanded(
                                          child: Text('What Makes Me Happy',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 16)),
                                        ),
                                        FilledButton.tonalIcon(
                                          onPressed: () =>
                                              _openAddHappinessDialog(
                                            currentVer?.id,
                                            initialKind:
                                                _happyDivision == 'place'
                                                    ? 'place'
                                                    : 'thing',
                                          ),
                                          icon: const Icon(LucideIcons.plus,
                                              size: 16),
                                          label: const Text('Add'),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          for (final d in [
                                            ('all', 'All (${happiness.length})'),
                                            (
                                              'thing',
                                              'Things (${happyThings.length})'
                                            ),
                                            (
                                              'place',
                                              'Places (${happyPlaces.length})'
                                            ),
                                          ])
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  right: 8),
                                              child: ChoiceChip(
                                                label: Text(d.$2),
                                                selected:
                                                    _happyDivision == d.$1,
                                                onSelected: (_) => setState(
                                                    () =>
                                                        _happyDivision = d.$1),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (_happyDivision == 'all' ||
                                        _happyDivision == 'thing') ...[
                                      Row(
                                        children: [
                                          const Icon(LucideIcons.gift,
                                              size: 16,
                                              color: Color(0xFF16A36A)),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Things That Make Me Happy (${happyThings.length})',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14),
                                          ),
                                          const Spacer(),
                                          TextButton.icon(
                                            onPressed: () =>
                                                _openAddHappinessDialog(
                                                    currentVer?.id,
                                                    initialKind: 'thing'),
                                            icon: const Icon(LucideIcons.plus,
                                                size: 14),
                                            label: const Text('Thing'),
                                          ),
                                        ],
                                      ),
                                      if (happyThings.isEmpty)
                                        const Card(
                                          child: ListTile(
                                            title: Text('No Things added yet'),
                                            subtitle: Text(
                                                'Add sitcoms, movies, gadgets, books or small joys.'),
                                          ),
                                        )
                                      else
                                        for (final h in happyThings)
                                          Card(
                                            child: ListTile(
                                              leading: const Icon(
                                                  LucideIcons.gift,
                                                  color: Color(0xFF16A36A)),
                                              title: Text(h.title,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700)),
                                              subtitle: h.content.isNotEmpty
                                                  ? Text(h.content)
                                                  : null,
                                              trailing: IconButton(
                                                icon: const Icon(
                                                    LucideIcons.trash,
                                                    size: 17),
                                                onPressed: () async {
                                                  await (db.delete(
                                                          db.lifeMemories)
                                                        ..where((r) =>
                                                            r.id.equals(h.id)))
                                                      .go();
                                                  ref
                                                      .read(
                                                          mithDbSyncServiceProvider)
                                                      .triggerImmediateSync();
                                                },
                                              ),
                                            ),
                                          ),
                                      const SizedBox(height: 12),
                                    ],
                                    if (_happyDivision == 'all' ||
                                        _happyDivision == 'place') ...[
                                      Row(
                                        children: [
                                          Icon(LucideIcons.map_pin,
                                              size: 16, color: cs.primary),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Places That Make Me Happy (${happyPlaces.length})',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14),
                                          ),
                                          const Spacer(),
                                          TextButton.icon(
                                            onPressed: () =>
                                                _openAddHappinessDialog(
                                                    currentVer?.id,
                                                    initialKind: 'place'),
                                            icon: const Icon(LucideIcons.plus,
                                                size: 14),
                                            label: const Text('Place'),
                                          ),
                                        ],
                                      ),
                                      if (happyPlaces.isEmpty)
                                        const Card(
                                          child: ListTile(
                                            title: Text('No Places added yet'),
                                            subtitle: Text(
                                                'Add walks, cafes, parks, temples, or cozy spots.'),
                                          ),
                                        )
                                      else
                                        for (final h in happyPlaces)
                                          Card(
                                            child: ListTile(
                                              leading: Icon(LucideIcons.map_pin,
                                                  color: cs.primary),
                                              title: Text(h.title,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700)),
                                              subtitle: h.content.isNotEmpty
                                                  ? Text(h.content)
                                                  : null,
                                              trailing: IconButton(
                                                icon: const Icon(
                                                    LucideIcons.trash,
                                                    size: 17),
                                                onPressed: () async {
                                                  await (db.delete(
                                                          db.lifeMemories)
                                                        ..where((r) =>
                                                            r.id.equals(h.id)))
                                                      .go();
                                                  ref
                                                      .read(
                                                          mithDbSyncServiceProvider)
                                                      .triggerImmediateSync();
                                                },
                                              ),
                                            ),
                                          ),
                                    ],
                                  ] else if (_nicleSection == 'memories') ...[
                                Row(
                                  children: [
                                    const Text('Life Memories & Archive',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    const Spacer(),
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          _openAddMemoryDialog(currentVer?.id),
                                      icon: const Icon(LucideIcons.plus,
                                          size: 17),
                                      label: const Text('Add Memory'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final f in const [
                                        ('all', 'All'),
                                        ('achievement', 'Achievements'),
                                        ('lesson', 'Lessons'),
                                        ('difficult', 'Difficult'),
                                        ('memory', 'Memories'),
                                        ('happiness', 'Happiness'),
                                      ])
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: FilterChip(
                                            label: Text(f.$2),
                                            selected: _memoryFilter == f.$1,
                                            onSelected: (_) => setState(
                                                () => _memoryFilter = f.$1),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (filteredMemories.isEmpty)
                                  const EmptyState(
                                    icon: LucideIcons.sparkles,
                                    title: 'No life memories here',
                                    subtitle:
                                        'Achievements, lessons, difficult moments, and joys sync from MithDB.',
                                  )
                                else
                                  for (final m in filteredMemories)
                                    Card(
                                      child: ListTile(
                                        title: Text(m.title,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700)),
                                        subtitle: Text(
                                          '${m.memoryType.toUpperCase()}${m.eventDate.isNotEmpty ? ' · ${_fmtDmy(m.eventDate)}' : ''}${m.content.isNotEmpty ? '\n${m.content}' : ''}',
                                        ),
                                        trailing: IconButton(
                                          icon: const Icon(LucideIcons.trash,
                                              size: 18),
                                          onPressed: () async {
                                            await (db.delete(db.lifeMemories)
                                                  ..where(
                                                      (r) => r.id.equals(m.id)))
                                                .go();
                                            ref
                                                .read(mithDbSyncServiceProvider)
                                                .triggerImmediateSync();
                                          },
                                        ),
                                      ),
                                    ),
                              ] else if (_nicleSection == 'tastes') ...[
                                Row(
                                  children: [
                                    const Text('Evolving Tastes',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    const Spacer(),
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          _openAddTasteDialog(currentVer?.id),
                                      icon: const Icon(LucideIcons.plus,
                                          size: 17),
                                      label: const Text('Add Taste'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _tasteSearchCtrl,
                                  onChanged: (v) =>
                                      setState(() => _tasteQuery = v),
                                  decoration: const InputDecoration(
                                    prefixIcon: Icon(LucideIcons.search),
                                    hintText: 'Search movies, music, books...',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 6),
                                        child: FilterChip(
                                          avatar: const Icon(
                                              LucideIcons.library,
                                              size: 14),
                                          label: Text(
                                              'In Library ($linkedTasteCount)'),
                                          selected: _tasteLibOnly,
                                          visualDensity: VisualDensity.compact,
                                          onSelected: (v) => setState(
                                              () => _tasteLibOnly = v),
                                        ),
                                      ),
                                      for (final cat in tasteCats)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: ChoiceChip(
                                            label: Text(cat),
                                            selected: _tasteCatFilter == cat,
                                            visualDensity:
                                                VisualDensity.compact,
                                            onSelected: (_) => setState(
                                                () => _tasteCatFilter = cat),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final st in const [
                                        ('all', 'All Statuses'),
                                        ('favourite', 'Favourite'),
                                        ('enjoyed', 'Enjoyed'),
                                        ('currently_interested', 'Interested'),
                                        ('previously_interested', 'Past'),
                                        ('no_longer_interested', 'Avoided'),
                                      ])
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: ChoiceChip(
                                            label: Text(st.$2),
                                            selected:
                                                _tasteStatusFilter == st.$1,
                                            visualDensity:
                                                VisualDensity.compact,
                                            onSelected: (_) => setState(() =>
                                                _tasteStatusFilter = st.$1),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (filteredTastes.isEmpty)
                                  const EmptyState(
                                    icon: LucideIcons.disc_3,
                                    title: 'No matching tastes',
                                    subtitle:
                                        'Sync with MithDB or adjust filters to view tastes.',
                                  )
                                else
                                  for (final t in filteredTastes)
                                    Builder(builder: (_) {
                                      final matchedLib = libByKey[
                                          _normTasteLibKey(t.subject)];
                                      return Card(
                                        child: ListTile(
                                          onTap: () => _openTasteLibrarySheet(
                                            t,
                                            matchedLib,
                                            versions,
                                          ),
                                          leading: matchedLib != null
                                              ? MithCachedCoverImage(
                                                  url: matchedLib.coverUrl,
                                                  fallbackIcon:
                                                      LucideIcons.disc_3,
                                                  accentColor: cs.primary,
                                                  width: 42,
                                                  height: 54,
                                                  borderRadius: 8,
                                                  fallbackTitle:
                                                      matchedLib.title,
                                                )
                                              : CircleAvatar(
                                                  backgroundColor:
                                                      cs.primaryContainer,
                                                  child: Icon(
                                                    LucideIcons.star,
                                                    size: 18,
                                                    color: cs.primary,
                                                  ),
                                                ),
                                          title: Text(t.subject,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700)),
                                          subtitle: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${t.category} • ${_tasteStatusLabel(t.preferenceStatus)}'
                                                '${t.startPeriod.isNotEmpty ? ' • ${t.startPeriod}' : ''}',
                                              ),
                                              if (matchedLib != null)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 4),
                                                  child: MithGlassPill(
                                                    icon: LucideIcons.library,
                                                    label:
                                                        'Library: ${matchedLib.mediaType}'
                                                        '${matchedLib.rating != null ? ' ★${matchedLib.rating}' : ''}',
                                                    color:
                                                        const Color(0xFF16A36A),
                                                  ),
                                                ),
                                              if (t.notes.isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 2),
                                                  child: Text(
                                                    t.notes,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                        fontSize: 11.5,
                                                        color: cs
                                                            .onSurfaceVariant),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (matchedLib == null)
                                                IconButton(
                                                  tooltip: 'Save to Library',
                                                  icon: const Icon(
                                                      LucideIcons.library,
                                                      size: 17),
                                                  onPressed: () =>
                                                      _saveTasteToLibrary(t),
                                                ),
                                              IconButton(
                                                icon: const Icon(
                                                    LucideIcons.trash,
                                                    size: 18),
                                                onPressed: () async {
                                                  await (db.delete(
                                                          db.tasteHistory)
                                                        ..where((r) =>
                                                            r.id.equals(t.id)))
                                                      .go();
                                                  ref
                                                      .read(
                                                          mithDbSyncServiceProvider)
                                                      .triggerImmediateSync();
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }),
                              ] else ...[
                                Row(
                                  children: [
                                    const Text('Travel History',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    const Spacer(),
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          _openAddTravelDialog(currentVer?.id),
                                      icon: const Icon(LucideIcons.plus,
                                          size: 17),
                                      label: const Text('Add Trip'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (travels.isEmpty)
                                  const EmptyState(
                                    icon: LucideIcons.plane,
                                    title: 'No trips recorded yet',
                                    subtitle:
                                        'Completed trips live in MithNicle and sync with MithHQ.',
                                  )
                                else
                                  for (final tr in travels)
                                    Card(
                                      child: ListTile(
                                        leading: Icon(LucideIcons.map_pin,
                                            color: cs.primary),
                                        title: Text(tr.destination,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700)),
                                        subtitle: Text(
                                          '${tr.countryRegion.isNotEmpty ? '${tr.countryRegion} • ' : ''}${_fmtDmy(tr.startDate)}'
                                          '${tr.companions.isNotEmpty ? '\nWith: ${tr.companions}' : ''}'
                                          '${tr.notes.isNotEmpty ? '\n${tr.notes}' : ''}',
                                        ),
                                        trailing: IconButton(
                                          icon: const Icon(LucideIcons.trash,
                                              size: 18),
                                          onPressed: () async {
                                            await (db.delete(db.travelHistory)
                                                  ..where(
                                                      (r) => r.id.equals(tr.id)))
                                                .go();
                                            ref
                                                .read(mithDbSyncServiceProvider)
                                                .triggerImmediateSync();
                                          },
                                        ),
                                      ),
                                    ),
                              ],
                            ],
                          );
                        },
                      );
                        },
                      );
                    },
                  );
                },
              );
            },
          ),

          if (widget.singlePillarMode != 'nicle')
            // TAB 2: MITHQUEST (4-Pillar Portal Hub + Dedicated Pillar Pages + Interactive Mind Map + Bucket List)
            StreamBuilder<List<Goal>>(
            stream: (db.select(db.goals)
                  ..orderBy([(g) => OrderingTerm.desc(g.updatedAt)]))
                .watch(),
            builder: (context, gSnap) {
              final allGoals = gSnap.data ?? const <Goal>[];
              final activeGoalIds = {
                for (final g in allGoals)
                  if (g.status != 'archived') g.id,
              };
              final rootCandidates = allGoals
                  .where((g) =>
                      g.status != 'archived' &&
                      (g.parentGoalId == null ||
                          g.parentGoalId!.trim().isEmpty ||
                          !activeGoalIds.contains(g.parentGoalId!.trim())))
                  .toList();

              return StreamBuilder<List<MithquestItem>>(
                stream: (db.select(db.mithquestItems)
                      ..orderBy([(b) => OrderingTerm.desc(b.updatedAt)]))
                    .watch(),
                builder: (context, bSnap) {
                  final allMqItems = bSnap.data ?? const <MithquestItem>[];
                  final bucketItems = allMqItems
                      .where((b) =>
                          b.pillar.trim().toLowerCase() == 'bucket_list')
                      .toList();

                  return StreamBuilder<List<LifeMemory>>(
                    stream: db.select(db.lifeMemories).watch(),
                    builder: (context, mSnap) {
                      final happy = (mSnap.data ?? const [])
                          .where((m) =>
                              m.memoryType == 'happiness' ||
                              m.memoryType == 'happiness_thing' ||
                              m.memoryType == 'happiness_place')
                          .toList();

                      final todayKey = TimezoneService.instance.todayKey();
                      return StreamBuilder<List<GoalMilestone>>(
                        stream: db.select(db.goalMilestones).watch(),
                        builder: (ctx, msSnap) {
                          final allMilestones =
                              msSnap.data ?? const <GoalMilestone>[];
                          return StreamBuilder<List<GoalRelationship>>(
                            stream: db.select(db.goalRelationships).watch(),
                            builder: (ctx, relSnap) {
                              final allRels =
                                  relSnap.data ?? const <GoalRelationship>[];
                              return StreamBuilder<List<Habit>>(
                                stream: (db.select(db.habits)
                                      ..where(
                                          (h) => h.isArchived.equals(false)))
                                    .watch(),
                                builder: (ctx, hSnap) {
                                  final allHabits =
                                      hSnap.data ?? const <Habit>[];
                                  return StreamBuilder<List<HabitCompletion>>(
                                    stream: (db.select(db.habitCompletions)
                                          ..where(
                                              (c) => c.dateKey.equals(todayKey)))
                                        .watch(),
                                    builder: (ctx, hcSnap) {
                                      final todayComps =
                                          hcSnap.data ?? const <HabitCompletion>[];
                                      final compHabitIds = <String>{};
                                      for (final hc in todayComps) {
                                        final h = allHabits
                                            .where((x) => x.id == hc.habitId)
                                            .firstOrNull;
                                        final tgt = h?.targetValue ?? 1;
                                        if (hc.progressValue >= tgt ||
                                            hc.count >= tgt) {
                                          compHabitIds.add(hc.habitId);
                                        }
                                      }

                                      final activePortal = _selectedPortalPillar;

                                      Widget buildGoalCard(Goal g) {
                                        final cfg =
                                            _decodeJson(g.sourceConfigJson);
                                        final reward =
                                            '${cfg['jar_reward'] ?? ''}';
                                        final isJar =
                                            g.questPillar == 'commitment' &&
                                                cfg['commitment_type'] ==
                                                    'ongoing_jar';
                                        final jarStyle =
                                            '${cfg['jar_style'] ?? 'liquid'}';
                                        final jarCap =
                                            ((cfg['jar_capacity'] as num?) ?? 5)
                                                .toInt()
                                                .clamp(1, 1000);
                                        final jarCur =
                                            ((cfg['jar_current'] as num?) ?? 0)
                                                .toInt()
                                                .clamp(0, jarCap);
                                        final jarsDone =
                                            ((cfg['jars_completed'] as num?) ??
                                                    0)
                                                .toInt();
                                        final subGoals = allGoals
                                            .where(
                                                (s) => s.parentGoalId == g.id)
                                            .toList();
                                        final subDone = subGoals
                                            .where(
                                                (s) => s.status == 'completed')
                                            .length;
                                        final qMeta =
                                            questMetaFor(g.questPillar);
                                        final pMeta =
                                            MithPillars.byName(g.pillar);
                                        final pct = computeGoalProgressPct(
                                          g,
                                          allGoals,
                                          allMilestones,
                                          compHabitIds,
                                        );
                                        final targetStr =
                                            g.targetDate.isNotEmpty
                                                ? 'Due ${_fmtDmy(g.targetDate)}'
                                                : '';
                                        final linkedHabitIds =
                                            getLinkedHabitIdsFromGoal(g);
                                        final linkedHabits = allHabits
                                            .where((h) =>
                                                linkedHabitIds.contains(h.id))
                                            .toList();

                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 10),
                                          child: MithGlossyCard(
                                            accentBorder: g.status == 'completed'
                                                ? const Color(0xFF16A36A)
                                                : qMeta.accent
                                                    .withValues(alpha: 0.35),
                                            padding: const EdgeInsets.all(14),
                                            onTap: () => _openGoalDetailSheet(
                                                g, allGoals),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              20),
                                                      onTap: () =>
                                                          _toggleGoalComplete(
                                                              g),
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(right: 8),
                                                        child: Icon(
                                                          g.status ==
                                                                  'completed'
                                                              ? LucideIcons
                                                                  .circle_check
                                                              : LucideIcons
                                                                  .circle,
                                                          color: g.status ==
                                                                  'completed'
                                                              ? const Color(
                                                                  0xFF16A36A)
                                                              : qMeta.accent,
                                                        ),
                                                      ),
                                                    ),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(
                                                            g.name,
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              fontSize: 15.5,
                                                              decoration: g
                                                                          .status ==
                                                                      'completed'
                                                                  ? TextDecoration
                                                                      .lineThrough
                                                                  : null,
                                                            ),
                                                          ),
                                                          if (g.description
                                                              .isNotEmpty)
                                                            Text(
                                                              g.description,
                                                              maxLines: 2,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 12,
                                                                color: cs
                                                                    .onSurfaceVariant,
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    QuestProgressRing(
                                                      pct: pct,
                                                      color: qMeta.accent,
                                                      size: 42,
                                                      strokeWidth: 4.2,
                                                    ),
                                                    IconButton(
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                      icon: const Icon(
                                                          LucideIcons.trash,
                                                          size: 17),
                                                      onPressed: () =>
                                                          _deleteGoalCascade(
                                                              g.id, allGoals),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 8),
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 6,
                                                  children: [
                                                    MithGlassPill(
                                                      icon: pMeta.icon,
                                                      label: g.pillar,
                                                      color: pMeta.color,
                                                    ),
                                                    if (subGoals.isNotEmpty)
                                                      MithGlassPill(
                                                        icon: LucideIcons
                                                            .git_branch,
                                                        label:
                                                            '$subDone/${subGoals.length} sub-goals',
                                                      ),
                                                    if (targetStr.isNotEmpty)
                                                      MithGlassPill(
                                                        icon: LucideIcons
                                                            .calendar,
                                                        label: targetStr,
                                                      ),
                                                    if (reward.isNotEmpty)
                                                      MithGlassPill(
                                                        icon: LucideIcons.gift,
                                                        label: reward,
                                                        color: Colors
                                                            .amber.shade800,
                                                      ),
                                                  ],
                                                ),
                                                if (linkedHabits.isNotEmpty) ...[
                                                  const SizedBox(height: 8),
                                                  Wrap(
                                                    spacing: 6,
                                                    runSpacing: 4,
                                                    children: [
                                                      for (final lh
                                                          in linkedHabits)
                                                        ActionChip(
                                                          avatar: Icon(
                                                            compHabitIds
                                                                    .contains(
                                                                        lh.id)
                                                                ? LucideIcons
                                                                    .circle_check
                                                                : LucideIcons
                                                                    .flame,
                                                            size: 14,
                                                            color: compHabitIds
                                                                    .contains(
                                                                        lh.id)
                                                                ? const Color(
                                                                    0xFF16A36A)
                                                                : Colors.orange
                                                                    .shade700,
                                                          ),
                                                          label: Text(
                                                            lh.name,
                                                            style:
                                                                const TextStyle(
                                                              fontSize: 11.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                          ),
                                                          visualDensity:
                                                              VisualDensity
                                                                  .compact,
                                                          onPressed: () => ref
                                                              .read(
                                                                  habitsRepositoryProvider)
                                                              .toggleHabitCompletion(
                                                                habitId: lh.id,
                                                                dateKey:
                                                                    todayKey,
                                                              ),
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                                if (isJar) ...[
                                                  const SizedBox(height: 10),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.all(
                                                            10),
                                                    decoration: BoxDecoration(
                                                      color: cs
                                                          .surfaceContainerLow,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              14),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        MasonJarVisual(
                                                          current: jarCur,
                                                          capacity: jarCap,
                                                          style: jarStyle,
                                                          color: pMeta.color,
                                                          width: 68,
                                                          height: 86,
                                                        ),
                                                        const SizedBox(
                                                            width: 12),
                                                        Expanded(
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Row(
                                                                children: [
                                                                  Icon(
                                                                    jarStyle ==
                                                                            'coins'
                                                                        ? LucideIcons
                                                                            .coins
                                                                        : LucideIcons
                                                                            .droplets,
                                                                    size: 15,
                                                                    color: cs
                                                                        .primary,
                                                                  ),
                                                                  const SizedBox(
                                                                      width: 6),
                                                                  Expanded(
                                                                    child: Text(
                                                                      'Virtual Jar: $jarCur / $jarCap',
                                                                      style:
                                                                          const TextStyle(
                                                                        fontSize:
                                                                            13,
                                                                        fontWeight:
                                                                            FontWeight.w800,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                              if (jarsDone >
                                                                  0) ...[
                                                                const SizedBox(
                                                                    height: 4),
                                                                Text(
                                                                  '🏆 $jarsDone filled ${jarStyle == 'coins' ? 'coin jars' : 'liquid jars'}',
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize:
                                                                        11.5,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color: Colors
                                                                        .amber
                                                                        .shade800,
                                                                  ),
                                                                ),
                                                              ],
                                                              const SizedBox(
                                                                  height: 8),
                                                              FilledButton
                                                                  .tonalIcon(
                                                                style:
                                                                    FilledButton
                                                                        .styleFrom(
                                                                  visualDensity:
                                                                      VisualDensity
                                                                          .compact,
                                                                  padding:
                                                                      const EdgeInsets
                                                                          .symmetric(
                                                                          horizontal:
                                                                              10,
                                                                          vertical:
                                                                              4),
                                                                ),
                                                                onPressed: () =>
                                                                    _openAddJarDropDialog(
                                                                        g, cfg),
                                                                icon: const Icon(
                                                                    LucideIcons
                                                                        .plus,
                                                                    size: 14),
                                                                label:
                                                                    const Text(
                                                                        'Drop'),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        );
                                      }

                                      Widget buildPortalHub() {
                                        final doneCount = rootCandidates
                                            .where(
                                                (g) => g.status == 'completed')
                                            .length;
                                        return ListView(
                                          padding: const EdgeInsets.fromLTRB(
                                              16, 12, 16, 108),
                                          children: [
                                            MithHeroBanner(
                                              badgeText: 'MithOS · The Future',
                                              title: 'MithQuest',
                                              subtitle:
                                                  'Four distinct pillars for the life you intend to live, plus your Bucket List.',
                                              icon: LucideIcons.compass,
                                              bottom: Wrap(
                                                spacing: 8,
                                                runSpacing: 6,
                                                children: [
                                                  ActionChip(
                                                    avatar: const Icon(
                                                        LucideIcons.git_branch,
                                                        size: 15),
                                                    label: const Text(
                                                        'Open All Goals Map'),
                                                    onPressed: () => setState(
                                                        () =>
                                                            _selectedPortalPillar =
                                                                'all_map'),
                                                  ),
                                                  MithGlassPill(
                                                    icon: LucideIcons.target,
                                                    label:
                                                        '${rootCandidates.length} items',
                                                    onDarkBanner: true,
                                                  ),
                                                  MithGlassPill(
                                                    icon: LucideIcons
                                                        .circle_check,
                                                    label: '$doneCount done',
                                                    onDarkBanner: true,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 14),
                                            for (final meta
                                                in questPillarMetas) ...[
                                              Builder(builder: (_) {
                                                final pillarList = rootCandidates
                                                    .where((g) =>
                                                        g.questPillar
                                                            .toLowerCase() ==
                                                        meta.id)
                                                    .toList();
                                                final legacyList = allMqItems
                                                    .where((q) =>
                                                        q.pillar
                                                            .trim()
                                                            .toLowerCase() ==
                                                        meta.id)
                                                    .toList();
                                                final totalCount =
                                                    pillarList.length +
                                                        legacyList.length;
                                                final avgPct = pillarList.isEmpty
                                                    ? 0
                                                    : (pillarList
                                                                .map((g) =>
                                                                    computeGoalProgressPct(
                                                                      g,
                                                                      allGoals,
                                                                      allMilestones,
                                                                      compHabitIds,
                                                                    ))
                                                                .reduce((a, b) =>
                                                                    a + b) /
                                                            pillarList.length)
                                                        .round();

                                                return Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          bottom: 14),
                                                  child: MithGlossyCard(
                                                    accentBorder: meta.accent
                                                        .withValues(alpha: 0.35),
                                                    padding: EdgeInsets.zero,
                                                    onTap: () => setState(() =>
                                                        _selectedPortalPillar =
                                                            meta.id),
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                        Container(
                                                          height: 5,
                                                          decoration:
                                                              BoxDecoration(
                                                            color: meta.accent,
                                                            borderRadius:
                                                                const BorderRadius
                                                                    .vertical(
                                                              top: Radius
                                                                  .circular(20),
                                                            ),
                                                          ),
                                                        ),
                                                        Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .all(15),
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Row(
                                                                children: [
                                                                  Container(
                                                                    width: 44,
                                                                    height: 44,
                                                                    decoration:
                                                                        BoxDecoration(
                                                                      color: meta
                                                                          .accent,
                                                                      borderRadius:
                                                                          BorderRadius.circular(
                                                                              14),
                                                                    ),
                                                                    child: Icon(
                                                                        meta.icon,
                                                                        color: Colors
                                                                            .white,
                                                                        size:
                                                                            22),
                                                                  ),
                                                                  const SizedBox(
                                                                      width:
                                                                          12),
                                                                  Expanded(
                                                                    child:
                                                                        Column(
                                                                      crossAxisAlignment:
                                                                          CrossAxisAlignment
                                                                              .start,
                                                                      children: [
                                                                        Row(
                                                                          children: [
                                                                            Text(
                                                                              meta.label,
                                                                              style:
                                                                                  const TextStyle(
                                                                                fontSize: 18,
                                                                                fontWeight: FontWeight.w900,
                                                                              ),
                                                                            ),
                                                                            const SizedBox(
                                                                                width: 8),
                                                                            MithGlassPill(
                                                                              label: '$totalCount',
                                                                              color: meta.accent,
                                                                            ),
                                                                          ],
                                                                        ),
                                                                        Text(
                                                                          meta.tagline,
                                                                          style:
                                                                              TextStyle(
                                                                            fontSize:
                                                                                11.5,
                                                                            color:
                                                                                cs.onSurfaceVariant,
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    ),
                                                                  ),
                                                                  const SizedBox(
                                                                      width: 8),
                                                                  QuestProgressRing(
                                                                    pct: avgPct,
                                                                    color: meta
                                                                        .accent,
                                                                    size: 48,
                                                                  ),
                                                                ],
                                                              ),
                                                              const SizedBox(
                                                                  height: 12),
                                                              if (pillarList
                                                                      .isEmpty &&
                                                                  legacyList
                                                                      .isEmpty)
                                                                Text(
                                                                  meta.emptyPrompt,
                                                                  style: TextStyle(
                                                                      fontSize:
                                                                          12.5,
                                                                      color: cs
                                                                          .onSurfaceVariant),
                                                                )
                                                              else ...[
                                                                for (final g
                                                                    in pillarList
                                                                        .take(
                                                                            4))
                                                                  Padding(
                                                                    padding: const EdgeInsets
                                                                        .only(
                                                                        bottom:
                                                                            6),
                                                                    child:
                                                                        InkWell(
                                                                      borderRadius:
                                                                          BorderRadius.circular(
                                                                              12),
                                                                      onTap: () =>
                                                                          _openGoalDetailSheet(
                                                                              g,
                                                                              allGoals),
                                                                      child:
                                                                          Container(
                                                                        padding:
                                                                            const EdgeInsets.symmetric(
                                                                          horizontal:
                                                                              12,
                                                                          vertical:
                                                                              9,
                                                                        ),
                                                                        decoration:
                                                                            BoxDecoration(
                                                                          color:
                                                                              cs.surfaceContainerLow,
                                                                          borderRadius:
                                                                              BorderRadius.circular(12),
                                                                        ),
                                                                        child:
                                                                            Row(
                                                                          children: [
                                                                            Expanded(
                                                                              child: Text(
                                                                                g.name,
                                                                                maxLines: 1,
                                                                                overflow: TextOverflow.ellipsis,
                                                                                style: const TextStyle(
                                                                                  fontWeight: FontWeight.w700,
                                                                                  fontSize: 13,
                                                                                ),
                                                                              ),
                                                                            ),
                                                                            Text(
                                                                              '${computeGoalProgressPct(g, allGoals, allMilestones, compHabitIds)}%',
                                                                              style: TextStyle(
                                                                                fontSize: 11.5,
                                                                                fontWeight: FontWeight.w900,
                                                                                color: meta.accent,
                                                                              ),
                                                                            ),
                                                                          ],
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                              ],
                                                              const SizedBox(
                                                                  height: 10),
                                                              Wrap(
                                                                alignment:
                                                                    WrapAlignment
                                                                        .spaceBetween,
                                                                crossAxisAlignment:
                                                                    WrapCrossAlignment
                                                                        .center,
                                                                spacing: 8,
                                                                runSpacing: 8,
                                                                children: [
                                                                  TextButton
                                                                      .icon(
                                                                    onPressed:
                                                                        () {
                                                                      _questFilter =
                                                                          meta.id;
                                                                      _openCreateGoalDialog(
                                                                          happy);
                                                                    },
                                                                    icon: const Icon(
                                                                        LucideIcons
                                                                            .plus,
                                                                        size:
                                                                            15),
                                                                    label: Text(
                                                                        'Add ${meta.singular}'),
                                                                  ),
                                                                  FilledButton
                                                                      .icon(
                                                                    style: FilledButton
                                                                        .styleFrom(
                                                                      backgroundColor:
                                                                          meta.accent,
                                                                    ),
                                                                    onPressed: () =>
                                                                        setState(() =>
                                                                            _selectedPortalPillar = meta.id),
                                                                    icon: const Icon(
                                                                        LucideIcons
                                                                            .arrow_right,
                                                                        size:
                                                                            15),
                                                                    label: Text(
                                                                        'Open ${meta.label}'),
                                                                  ),
                                                                ],
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              }),
                                            ],
                                            MithGlossyCard(
                                              padding:
                                                  const EdgeInsets.all(14),
                                              onTap: () => setState(() =>
                                                  _selectedPortalPillar =
                                                      'weight_plan'),
                                              child: Row(
                                                children: [
                                                  Icon(LucideIcons.scale,
                                                      color: cs.primary,
                                                      size: 22),
                                                  const SizedBox(width: 12),
                                                  const Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          'Weight & Body Plans',
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            fontSize: 15,
                                                          ),
                                                        ),
                                                        Text(
                                                          'Track target weight & weigh-in history seamlessly',
                                                          style: TextStyle(
                                                              fontSize: 11.5),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const Icon(LucideIcons
                                                      .chevron_right),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            TrackerShelfWidget(
                                              db: db,
                                              onTapJar: (g) =>
                                                  _openGoalDetailSheet(
                                                      g, allGoals),
                                            ),
                                          ],
                                        );
                                      }

                                      Widget buildPillarDetailView(
                                          String pillarId) {
                                        final meta = questMetaFor(pillarId);
                                        final q = _questSearch
                                            .trim()
                                            .toLowerCase();
                                        final filtered = rootCandidates
                                            .where((g) =>
                                                g.questPillar.toLowerCase() ==
                                                pillarId)
                                            .where((g) {
                                              if (_questStatusFilter == 'all') {
                                                return true;
                                              }
                                              return g.status ==
                                                  _questStatusFilter;
                                            })
                                            .where((g) {
                                              if (pillarId != 'commitment' ||
                                                  _commTypeFilter == 'all') {
                                                return true;
                                              }
                                              final cfg = _decodeJson(
                                                  g.sourceConfigJson);
                                              final isJar =
                                                  cfg['commitment_type'] ==
                                                      'ongoing_jar';
                                              return _commTypeFilter ==
                                                      'ongoing_jar'
                                                  ? isJar
                                                  : !isJar;
                                            })
                                            .where((g) =>
                                                q.isEmpty ||
                                                g.name
                                                    .toLowerCase()
                                                    .contains(q) ||
                                                g.description
                                                    .toLowerCase()
                                                    .contains(q))
                                            .toList();
                                        final legacyForPillar = allMqItems
                                            .where((item) =>
                                                item.pillar
                                                    .trim()
                                                    .toLowerCase() ==
                                                pillarId)
                                            .toList();

                                        return ListView(
                                          padding: const EdgeInsets.fromLTRB(
                                              16, 10, 16, 108),
                                          children: [
                                            Row(
                                              children: [
                                                TextButton.icon(
                                                  onPressed: () => setState(() =>
                                                      _selectedPortalPillar =
                                                          null),
                                                  icon: const Icon(
                                                      LucideIcons.arrow_left,
                                                      size: 16),
                                                  label: const Text(
                                                      'All Pillars'),
                                                ),
                                                const Spacer(),
                                                FilledButton.tonalIcon(
                                                  onPressed: () => setState(() =>
                                                      _selectedPortalPillar =
                                                          'all_map'),
                                                  icon: const Icon(
                                                      LucideIcons.git_branch,
                                                      size: 15),
                                                  label: const Text('Mind Map'),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Container(
                                              padding: const EdgeInsets.all(16),
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    meta.accent,
                                                    meta.accent
                                                        .withValues(alpha: 0.8),
                                                  ],
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(22),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(meta.icon,
                                                      color: Colors.white,
                                                      size: 28),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          '${meta.label} (${filtered.length + legacyForPillar.length})',
                                                          style:
                                                              const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 20,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                          ),
                                                        ),
                                                        Text(
                                                          meta.tagline,
                                                          style: TextStyle(
                                                            color: Colors.white
                                                                .withValues(
                                                                    alpha: 0.9),
                                                            fontSize: 12,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            TextField(
                                              decoration: InputDecoration(
                                                hintText:
                                                    'Search ${meta.label.toLowerCase()}...',
                                                prefixIcon: const Icon(
                                                    LucideIcons.search,
                                                    size: 17),
                                                isDense: true,
                                              ),
                                              onChanged: (v) => setState(
                                                  () => _questSearch = v),
                                            ),
                                            const SizedBox(height: 8),
                                            SingleChildScrollView(
                                              scrollDirection: Axis.horizontal,
                                              child: Row(
                                                children: [
                                                  for (final s in const [
                                                    ('active', 'Active'),
                                                    ('completed', 'Completed'),
                                                    ('paused', 'Paused'),
                                                    ('all', 'All'),
                                                  ])
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              right: 6),
                                                      child: ChoiceChip(
                                                        label: Text(s.$2),
                                                        selected:
                                                            _questStatusFilter ==
                                                                s.$1,
                                                        visualDensity:
                                                            VisualDensity
                                                                .compact,
                                                        onSelected: (_) =>
                                                            setState(() =>
                                                                _questStatusFilter =
                                                                    s.$1),
                                                      ),
                                                    ),
                                                  if (pillarId ==
                                                      'commitment') ...[
                                                    const SizedBox(width: 6),
                                                    for (final c in const [
                                                      ('all', 'All Types'),
                                                      ('finite', 'Finite'),
                                                      ('ongoing_jar', 'Jars'),
                                                    ])
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(right: 6),
                                                        child: FilterChip(
                                                          label: Text(c.$2),
                                                          selected:
                                                              _commTypeFilter ==
                                                                  c.$1,
                                                          visualDensity:
                                                              VisualDensity
                                                                  .compact,
                                                          onSelected: (_) =>
                                                              setState(() =>
                                                                  _commTypeFilter =
                                                                      c.$1),
                                                        ),
                                                      ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            if (filtered.isEmpty &&
                                                legacyForPillar.isEmpty)
                                              EmptyState(
                                                icon: meta.icon,
                                                title: 'No ${meta.label}',
                                                subtitle: meta.emptyPrompt,
                                              )
                                            else ...[
                                              for (final g in filtered)
                                                buildGoalCard(g),
                                              for (final mq
                                                  in legacyForPillar)
                                                Card(
                                                  child: ListTile(
                                                    title: Text(mq.title,
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700)),
                                                    subtitle: mq.description
                                                            .isNotEmpty
                                                        ? Text(mq.description)
                                                        : null,
                                                    trailing: IconButton(
                                                      icon: const Icon(
                                                          LucideIcons.trash,
                                                          size: 17),
                                                      onPressed: () async {
                                                        await (db.delete(db
                                                                .mithquestItems)
                                                              ..where((r) => r
                                                                  .id
                                                                  .equals(
                                                                      mq.id)))
                                                            .go();
                                                        ref
                                                            .read(
                                                                mithDbSyncServiceProvider)
                                                            .triggerImmediateSync();
                                                      },
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ],
                                        );
                                      }

                                      return Scaffold(
                                        floatingActionButton: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (activePortal != 'bucket_list')
                                              FloatingBucketButton(
                                                count: bucketItems.length,
                                                onTap: () => setState(() =>
                                                    _selectedPortalPillar =
                                                        'bucket_list'),
                                              ),
                                            if (activePortal != 'bucket_list')
                                              const SizedBox(width: 10),
                                            FloatingActionButton.extended(
                                              heroTag: 'mithquest_fab',
                                              onPressed: () {
                                                if (activePortal ==
                                                    'bucket_list') {
                                                  _openAddBucketItemDialog();
                                                } else if (activePortal ==
                                                    'weight_plan') {
                                                  _openMithQuestWeightPlanDialog(
                                                      db);
                                                } else {
                                                  if (activePortal == 'goal' ||
                                                      activePortal ==
                                                          'commitment' ||
                                                      activePortal ==
                                                          'passion' ||
                                                      activePortal == 'dream') {
                                                    _questFilter = activePortal!;
                                                  }
                                                  _openCreateGoalDialog(happy);
                                                }
                                              },
                                              icon:
                                                  const Icon(LucideIcons.plus),
                                              label: Text(
                                                activePortal == 'bucket_list'
                                                    ? 'Add Bucket Item'
                                                    : activePortal ==
                                                            'weight_plan'
                                                        ? 'Add Weight Plan'
                                                        : 'New ${questMetaFor(activePortal ?? _questFilter).singular}',
                                              ),
                                            ),
                                          ],
                                        ),
                                        body: activePortal == null
                                            ? buildPortalHub()
                                            : activePortal == 'all_map'
                                                ? ListView(
                                                    padding: const EdgeInsets
                                                        .fromLTRB(
                                                        16, 10, 16, 100),
                                                    children: [
                                                      Row(
                                                        children: [
                                                          TextButton.icon(
                                                            onPressed: () =>
                                                                setState(() =>
                                                                    _selectedPortalPillar =
                                                                        null),
                                                            icon: const Icon(
                                                                LucideIcons
                                                                    .arrow_left,
                                                                size: 16),
                                                            label: const Text(
                                                                'All Pillars'),
                                                          ),
                                                        ],
                                                      ),
                                                      GoalMindMapCanvas(
                                                        rootGoals:
                                                            rootCandidates,
                                                        allGoals: allGoals,
                                                        allMilestones:
                                                            allMilestones,
                                                        allRelationships:
                                                            allRels,
                                                        completedHabitIdsToday:
                                                            compHabitIds,
                                                        title:
                                                            'All MithQuest Hierarchy Map',
                                                        height: 540,
                                                        onToggleDone:
                                                            _toggleGoalComplete,
                                                        onSelectGoal: (g) =>
                                                            _openGoalDetailSheet(
                                                                g, allGoals),
                                                      ),
                                                      const SizedBox(height: 14),
                                                      TrackerShelfWidget(
                                                        db: db,
                                                        onTapJar: (g) =>
                                                            _openGoalDetailSheet(
                                                                g, allGoals),
                                                      ),
                                                    ],
                                                  )
                                                : activePortal == 'weight_plan'
                                                    ? ListView(
                                                        padding:
                                                            const EdgeInsets
                                                                .fromLTRB(
                                                                16,
                                                                10,
                                                                16,
                                                                108),
                                                        children: [
                                                          Align(
                                                            alignment: Alignment
                                                                .centerLeft,
                                                            child:
                                                                TextButton.icon(
                                                              onPressed: () =>
                                                                  setState(() =>
                                                                      _selectedPortalPillar =
                                                                          null),
                                                              icon: const Icon(
                                                                  LucideIcons
                                                                      .arrow_left,
                                                                  size: 16),
                                                              label: const Text(
                                                                  'All Pillars'),
                                                            ),
                                                          ),
                                                          _buildMithQuestWeightPlansSection(
                                                              db, cs),
                                                        ],
                                                      )
                                                    : activePortal ==
                                                            'bucket_list'
                                                        ? ListView(
                                                            padding:
                                                                const EdgeInsets
                                                                    .fromLTRB(
                                                                    16,
                                                                    10,
                                                                    16,
                                                                    108),
                                                            children: [
                                                              Align(
                                                                alignment: Alignment
                                                                    .centerLeft,
                                                                child: TextButton
                                                                    .icon(
                                                                  onPressed: () =>
                                                                      setState(() =>
                                                                          _selectedPortalPillar = null),
                                                                  icon: const Icon(
                                                                      LucideIcons
                                                                          .arrow_left,
                                                                      size: 16),
                                                                  label: const Text(
                                                                      'All Pillars'),
                                                                ),
                                                              ),
                                                              if (bucketItems
                                                                  .isEmpty)
                                                                const EmptyState(
                                                                  icon: LucideIcons
                                                                      .list_checks,
                                                                  title:
                                                                      'Bucket List is empty',
                                                                  subtitle:
                                                                      'Save lifelong dreams and experiences.',
                                                                )
                                                              else
                                                                for (final b
                                                                    in bucketItems)
                                                                  Card(
                                                                    child:
                                                                        ListTile(
                                                                      leading:
                                                                          IconButton(
                                                                        icon:
                                                                            Icon(
                                                                          b.status == 'completed'
                                                                              ? LucideIcons.circle_check
                                                                              : LucideIcons.circle,
                                                                          color: b.status == 'completed'
                                                                              ? const Color(0xFF16A36A)
                                                                              : cs.primary,
                                                                        ),
                                                                        onPressed:
                                                                            () async {
                                                                          final next = b.status == 'completed'
                                                                              ? 'pending'
                                                                              : 'completed';
                                                                          await (db.update(db.mithquestItems)..where((r) => r.id.equals(b.id))).write(
                                                                            MithquestItemsCompanion(
                                                                              status: Value(next),
                                                                              updatedAt: Value(DateTime.now().toUtc()),
                                                                            ),
                                                                          );
                                                                          ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                                                                        },
                                                                      ),
                                                                      title:
                                                                          Text(
                                                                        b.title,
                                                                        style:
                                                                            TextStyle(
                                                                          fontWeight:
                                                                              FontWeight.w700,
                                                                          decoration: b.status == 'completed'
                                                                              ? TextDecoration.lineThrough
                                                                              : null,
                                                                        ),
                                                                      ),
                                                                      subtitle:
                                                                          Text(
                                                                        '${b.pillar}${b.description.isNotEmpty ? ' • ${b.description}' : ''}',
                                                                      ),
                                                                      trailing:
                                                                          IconButton(
                                                                        icon: const Icon(
                                                                            LucideIcons.trash,
                                                                            size: 18),
                                                                        onPressed:
                                                                            () async {
                                                                          await (db.delete(db.mithquestItems)..where((r) => r.id.equals(b.id))).go();
                                                                          ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                                                                        },
                                                                      ),
                                                                    ),
                                                                  ),
                                                            ],
                                                          )
                                                        : buildPillarDetailView(
                                                            activePortal),
                                      );
                                    },
                                  );
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          ),

          if (widget.singlePillarMode != 'quest')
            // TAB 3: REVIEWS (Synced Archive + Weekly Check-in)
            StreamBuilder<List<Review>>(
            stream: (db.select(db.reviews)
                  ..orderBy([(r) => OrderingTerm.desc(r.startDate)]))
                .watch(),
            builder: (context, rSnap) {
              final savedReviews = rSnap.data ?? const [];
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  MithGlossyCard(
                    padding: const EdgeInsets.all(14),
                    child: FutureBuilder<Map<String, int>>(
                      future: _computeLocalLookBack(db),
                      builder: (context, lbSnap) {
                        final lb = _prefill?['look_back'] ?? lbSnap.data ?? const {};
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('1. Look Back (Last 7 Days)',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                MithGlassPill(
                                  icon: LucideIcons.file_text,
                                  label:
                                      '${lb['journal_entries'] ?? 0} journals',
                                ),
                                MithGlassPill(
                                  icon: LucideIcons.flame,
                                  label:
                                      '${lb['habit_completions'] ?? 0} habits',
                                ),
                                MithGlassPill(
                                  icon: LucideIcons.clock,
                                  label: '${lb['focus_minutes'] ?? 0}m focus',
                                ),
                                MithGlassPill(
                                  icon: LucideIcons.wallet,
                                  label:
                                      '₹${(((lb['expense_minor'] as num?) ?? 0) / 100).toStringAsFixed(0)} spent',
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _wentWellCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: '2. What went well this week?'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _learnedCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: '3. What did I learn?'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _objectivesCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: '4. Objectives for next week'),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _saveWeeklyReview,
                    icon: const Icon(LucideIcons.circle_check),
                    label: const Text('5. Save & Close Weekly Review'),
                  ),
                  const SizedBox(height: 20),
                  Text('Saved Reviews (${savedReviews.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 8),
                  if (savedReviews.isEmpty)
                    const EmptyState(
                      icon: LucideIcons.book_open_check,
                      title: 'No saved reviews yet',
                      subtitle:
                          'Reviews saved on MithHQ or MithPoint sync through MithDB.',
                    )
                  else
                    for (final r in savedReviews)
                      Card(
                        child: ListTile(
                          onTap: () => _openReviewDetailSheet(r),
                          leading: Icon(LucideIcons.clipboard_check,
                              color: cs.primary),
                          title: Text(
                            '${r.periodType.toUpperCase()} · ${r.periodKey}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${_fmtDmy(r.startDate)} → ${_fmtDmy(r.endDate)}'
                            '${r.summaryMarkdown.trim().isNotEmpty ? '\n${r.summaryMarkdown.trim().split('\n').first}' : ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            icon: const Icon(LucideIcons.trash, size: 18),
                            onPressed: () async {
                              await (db.delete(db.reviews)
                                    ..where((x) => x.id.equals(r.id)))
                                  .go();
                              ref
                                  .read(mithDbSyncServiceProvider)
                                  .triggerImmediateSync();
                            },
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

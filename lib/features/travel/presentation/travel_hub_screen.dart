import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/mithdb_sync_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/mith_glossy_ui.dart';

class TravelTemplateSpec {
  const TravelTemplateSpec({
    required this.id,
    required this.label,
    required this.defaultPillar,
    required this.description,
    required this.icon,
  });

  final String id;
  final String label;
  final String defaultPillar;
  final String description;
  final IconData icon;
}

const kTravelTemplates = <TravelTemplateSpec>[
  TravelTemplateSpec(
    id: 'vacation',
    label: 'Vacation',
    defaultPillar: 'Heart',
    description: 'Leisure trip, solo or with contacts',
    icon: LucideIcons.sun,
  ),
  TravelTemplateSpec(
    id: 'business',
    label: 'Business Trip',
    defaultPillar: 'Career',
    description: 'Hackathons, competitions & business',
    icon: LucideIcons.briefcase,
  ),
  TravelTemplateSpec(
    id: 'short_travel',
    label: 'Short Travel',
    defaultPillar: 'Heart',
    description: "Relative's or friend's house",
    icon: LucideIcons.house,
  ),
  TravelTemplateSpec(
    id: 'outing',
    label: 'Outing',
    defaultPillar: 'Life',
    description: 'Movie theater, bakery, gaming center',
    icon: LucideIcons.store,
  ),
];

class TravelHubScreen extends ConsumerStatefulWidget {
  const TravelHubScreen({super.key});

  @override
  ConsumerState<TravelHubScreen> createState() => _TravelHubScreenState();
}

class _TravelHubScreenState extends ConsumerState<TravelHubScreen> {
  static const _uuid = Uuid();
  String _filterType = 'all';

  Future<void> _openCreateTravel(
    BuildContext context,
    AppDatabase db, {
    String initialType = 'vacation',
  }) async {
    final destCtrl = TextEditingController();
    final regionCtrl = TextEditingController();
    final placesCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var travelType = initialType;
    var pillar = kTravelTemplates
        .firstWhere((t) => t.id == initialType,
            orElse: () => kTravelTemplates.last)
        .defaultPillar;
    final tz = TimezoneService.instance;
    var startDate = tz.todayKey();
    var endDate = tz.todayKey();
    var solo = false;
    final contacts = await (db.select(db.contacts)
          ..where((c) => c.isArchived.equals(false)))
        .get();
    final selectedContacts = <String>{};
    var companionSearch = '';

    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Log Travel / Place',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Daily college/school commutes are excluded.',
                  style: TextStyle(fontSize: 11.5),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tpl in kTravelTemplates)
                      ChoiceChip(
                        label: Text(tpl.label),
                        selected: travelType == tpl.id,
                        onSelected: (_) {
                          setSheet(() {
                            travelType = tpl.id;
                            pillar = tpl.defaultPillar;
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: destCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Place / Destination'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: regionCtrl,
                  decoration: const InputDecoration(
                      labelText: 'City / Region (optional)'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: tz.parseDateKey(startDate),
                            firstDate: DateTime(2010),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setSheet(() {
                              startDate =
                                  '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                              if (endDate.compareTo(startDate) < 0) {
                                endDate = startDate;
                              }
                            });
                          }
                        },
                        child: Text(
                            'Start: ${tz.formatDdMmYyyy(tz.parseDateKey(startDate))}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: tz.parseDateKey(endDate),
                            firstDate: DateTime(2010),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setSheet(() => endDate =
                                '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
                          }
                        },
                        child: Text(
                            'End: ${tz.formatDdMmYyyy(tz.parseDateKey(endDate))}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final pm in MithPillars.all)
                      ChoiceChip(
                        label: Text(pm.name),
                        selected: pillar == pm.name,
                        onSelected: (_) => setSheet(() => pillar = pm.name),
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Solo Trip',
                      style: TextStyle(fontSize: 13.5)),
                  value: solo,
                  onChanged: (v) => setSheet(() => solo = v),
                ),
                if (!solo && contacts.isNotEmpty) ...[
                  TextField(
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(LucideIcons.search, size: 16),
                      hintText: 'Search all people...',
                    ),
                    onChanged: (v) => setSheet(() => companionSearch = v),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 150,
                    child: ListView(
                      children: [
                        for (final c in contacts.where((x) {
                          final q = companionSearch.trim().toLowerCase();
                          return q.isEmpty ||
                              x.fullName.toLowerCase().contains(q) ||
                              x.nickname.toLowerCase().contains(q);
                        }))
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: selectedContacts.contains(c.id),
                            title: Text(c.fullName,
                                style: const TextStyle(fontSize: 12.5)),
                            onChanged: (v) {
                              setSheet(() {
                                if (v == true) {
                                  selectedContacts.add(c.id);
                                } else {
                                  selectedContacts.remove(c.id);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: placesCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Places Visited (optional)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(labelText: 'Notes (optional)'),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    if (destCtrl.text.trim().isEmpty) return;
                    final compNames = solo
                        ? 'Solo'
                        : contacts
                            .where((c) => selectedContacts.contains(c.id))
                            .map((c) => c.fullName)
                            .join(', ');
                    final now = DateTime.now().toUtc();
                    await db.into(db.travelHistory).insert(
                          TravelHistoryCompanion.insert(
                            id: _uuid.v4(),
                            destination: destCtrl.text.trim(),
                            countryRegion: Value(regionCtrl.text.trim()),
                            startDate: Value(startDate),
                            endDate: Value(endDate),
                            placesVisited: Value(placesCtrl.text.trim()),
                            companions: Value(compNames),
                            notes: Value(notesCtrl.text.trim()),
                            travelType: Value(travelType),
                            pillar: Value(pillar),
                            companionIdsJson: Value(
                              solo
                                  ? '[]'
                                  : jsonEncode(selectedContacts.toList()),
                            ),
                            createdAt: now,
                            updatedAt: Value(now),
                          ),
                        );
                    ref.read(mithDbSyncServiceProvider).scheduleSync();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Travel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    destCtrl.dispose();
    regionCtrl.dispose();
    placesCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Travel · Life Category')),
      floatingActionButton: FloatingActionButton(
        heroTag: 'travel_add_fab',
        onPressed: () => _openCreateTravel(context, db),
        child: const Icon(LucideIcons.plus),
      ),
      body: StreamBuilder<List<TravelHistoryData>>(
        stream: (db.select(db.travelHistory)
              ..orderBy([(t) => OrderingTerm.desc(t.startDate)]))
            .watch(),
        builder: (context, snap) {
          final all = snap.data ?? const <TravelHistoryData>[];
          final filtered = _filterType == 'all'
              ? all
              : all.where((t) => t.travelType == _filterType).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
            children: [
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    FilterChip(
                      label: Text('All (${all.length})'),
                      selected: _filterType == 'all',
                      onSelected: (_) => setState(() => _filterType = 'all'),
                    ),
                    const SizedBox(width: 6),
                    for (final tpl in kTravelTemplates) ...[
                      FilterChip(
                        label: Text(tpl.label),
                        selected: _filterType == tpl.id,
                        onSelected: (_) =>
                            setState(() => _filterType = tpl.id),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                MithGlossyCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No travels logged yet. Tap + to log a Vacation, Business Trip, Short Travel, or Outing.',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
                )
              else
                for (final tr in filtered) ...[
                  MithGlossyCard(
                    child: ListTile(
                      title: Text(
                        tr.destination,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${tr.travelType} · ${tr.pillar} · ${tr.startDate.isNotEmpty ? tz.formatDdMmYyyy(tz.parseDateKey(tr.startDate)) : ''}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          if (tr.companions.isNotEmpty)
                            Text('With: ${tr.companions}',
                                style: const TextStyle(fontSize: 11.5)),
                          if (tr.notes.isNotEmpty)
                            Text(tr.notes,
                                style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () async {
                          await (db.delete(db.travelHistory)
                                ..where((x) => x.id.equals(tr.id)))
                              .go();
                          ref.read(mithDbSyncServiceProvider).scheduleSync();
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          );
        },
      ),
    );
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../finance/presentation/transaction_form_sheet.dart';
import '../../journal/presentation/journal_screen.dart';
import '../../map/presentation/world_map_screen.dart';
import '../data/people_repository.dart';
import 'contact_form_sheet.dart';

bool _isAcademicCategory(String cat) {
  final s = cat.trim().toLowerCase();
  return s.contains('classmate') ||
      s.contains('college') ||
      s.contains('professor') ||
      s.contains('school') ||
      s.contains('faculty') ||
      s.contains('teacher');
}

class ContactProfileScreen extends ConsumerWidget {
  const ContactProfileScreen({super.key, required this.contactId});

  final String contactId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(peopleRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return StreamBuilder<ContactProfileData?>(
      stream: repo.watchContactProfile(contactId),
      builder: (context, snap) {
        final data = snap.data;
        if (data == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Contact')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final c = data.contact;
        final phones = PeopleRepository.decodeLabeledEntries(c.phonesJson, 'Mobile');
        final emails = PeopleRepository.decodeLabeledEntries(c.emailsJson, 'Email');
        final addresses = PeopleRepository.decodeLabeledEntries(c.addressesJson, 'Address');
        final nicknames = PeopleRepository.decodeStringList(c.nicknamesJson);
        final customFields = PeopleRepository.decodeCustomFields(c.customFieldsJson);
        final socialLinks = <String, String>{};
        if (c.socialLinksJson.isNotEmpty && c.socialLinksJson != '{}') {
          try {
            final dec = jsonDecode(c.socialLinksJson);
            if (dec is Map) {
              dec.forEach((k, v) {
                final val = v?.toString().trim() ?? '';
                if (val.isNotEmpty) socialLinks[k.toString()] = val;
              });
            }
          } catch (_) {}
        }
        final hasPersonality = [
          c.interests,
          c.favoriteTopics,
          c.career,
          c.strengths,
          c.weaknesses,
          c.valuesText,
          c.goals,
          c.dislikes,
          c.funFacts,
        ].any((s) => s.trim().isNotEmpty);
        final fin = data.financialSummary;

        return Scaffold(
          appBar: AppBar(
            title: Text(c.fullName),
            actions: [
              IconButton(
                tooltip: 'Edit Contact',
                icon: const Icon(LucideIcons.pencil),
                onPressed: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ContactFormSheet(existing: c),
                ),
              ),
              IconButton(
                tooltip: 'Delete Contact',
                icon: const Icon(LucideIcons.trash),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Contact?'),
                      content: Text(
                        'Delete ${c.fullName}? Existing journal entries and financial transactions will be preserved.',
                      ),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel')),
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Delete')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await repo.deleteContactSafely(c.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              // Personal Information
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 30,
                            backgroundImage: c.photoPath != null &&
                                    File(c.photoPath!).existsSync()
                                ? FileImage(File(c.photoPath!))
                                : null,
                            child: c.photoPath == null
                                ? Text(
                                    c.fullName.trim().isEmpty
                                        ? '?'
                                        : c.fullName.trim()[0].toUpperCase(),
                                    style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.fullName,
                                    style: const TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800)),
                                if (c.organisation.isNotEmpty ||
                                    c.jobTitle.isNotEmpty)
                                  Text(
                                    [
                                      if (c.jobTitle.isNotEmpty) c.jobTitle,
                                      if (c.organisation.isNotEmpty)
                                        c.organisation,
                                    ].join(' @ '),
                                    style:
                                        TextStyle(color: cs.onSurfaceVariant),
                                  ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    if (c.relationshipCategory.isNotEmpty)
                                      Chip(
                                        label: Text(c.relationshipCategory,
                                            style:
                                                const TextStyle(fontSize: 11)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (nicknames.isNotEmpty || c.nickname.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Also known as: ${(nicknames.isNotEmpty ? nicknames : [c.nickname]).join(', ')}',
                          style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600),
                        ),
                      ],
                      if (phones.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        for (final p in phones)
                          Text('${p.label}: ${p.value}'),
                      ],
                      if (emails.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        for (final em in emails)
                          Text('${em.label}: ${em.value}'),
                      ],
                      if (addresses.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        for (final a in addresses)
                          Text('${a.label}: ${a.value}'),
                      ],
                      if (c.birthday != null && c.birthday!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Birthday: ${TimezoneService.instance.normalizeDdMmYyyy(c.birthday!)}'),
                      ],
                      if (_isAcademicCategory(c.relationshipCategory) ||
                          c.school.isNotEmpty ||
                          c.college.isNotEmpty ||
                          c.department.isNotEmpty ||
                          c.rollNumber.isNotEmpty) ...[
                        if (c.school.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('School: ${c.school}'),
                        ],
                        if (c.college.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('College: ${c.college}'),
                        ],
                        if (c.department.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('Department / Class: ${c.department}'),
                        ],
                        if (c.rollNumber.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('Roll / Reg No: ${c.rollNumber}'),
                        ],
                      ],
                      if (c.hometown.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Hometown: ${c.hometown}'),
                      ],
                      if (c.howWeMet.isNotEmpty || c.firstMet.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Context: ${[
                            if (c.howWeMet.isNotEmpty) c.howWeMet,
                            if (c.firstMet.isNotEmpty)
                              'First met ${TimezoneService.instance.normalizeDdMmYyyy(c.firstMet)}',
                          ].join(' • ')}',
                        ),
                      ],
                      if (c.gender.isNotEmpty ||
                          c.nationality.isNotEmpty ||
                          c.language.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (c.gender.isNotEmpty) c.gender,
                            if (c.nationality.isNotEmpty) c.nationality,
                            if (c.language.isNotEmpty) c.language,
                          ].join(' • '),
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      ],
                      if (socialLinks.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        for (final entry in socialLinks.entries)
                          Text('${entry.key}: ${entry.value}',
                              style: TextStyle(color: cs.primary)),
                      ],
                      if (customFields.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: customFields.entries
                              .map(
                                (entry) => Chip(
                                  label: Text(
                                    '${entry.key}: ${entry.value}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      if (data.tags.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: data.tags
                              .map((t) => Chip(
                                    avatar: const Icon(LucideIcons.tag, size: 14),
                                    label: Text(
                                      PeopleRepository.cleanLabelName(t.name),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ))
                              .toList(),
                        ),
                      ],
                      StreamBuilder<List<Place>>(
                        stream: ref.read(appDatabaseProvider).select(ref.read(appDatabaseProvider).places).watch(),
                        builder: (_, pSnap) {
                          final linkedPlaces = (pSnap.data ?? const <Place>[]).where((pl) {
                            try {
                              final ids = jsonDecode(pl.linkedContactIdsJson) as List<dynamic>;
                              return ids.map((e) => e.toString()).contains(c.id);
                            } catch (_) {
                              return false;
                            }
                          }).toList();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Text('Pinned Places',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                  const Spacer(),
                                  TextButton.icon(
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => WorldMapScreen(
                                          pickForContactId: c.id,
                                          pickForContactName: c.fullName,
                                        ),
                                      ),
                                    ),
                                    icon: const Icon(LucideIcons.map_pin, size: 14),
                                    label: const Text('Choose on Map',
                                        style: TextStyle(fontSize: 11.5)),
                                  ),
                                ],
                              ),
                              if (linkedPlaces.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: linkedPlaces
                                      .map((pl) => ActionChip(
                                            avatar: const Icon(LucideIcons.map_pin, size: 14),
                                            label: Text(pl.name, style: const TextStyle(fontSize: 11.5)),
                                            visualDensity: VisualDensity.compact,
                                            onPressed: () => Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) => WorldMapScreen(initialQuery: pl.name),
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      if (c.notes.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: cs.outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'NOTES',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(c.notes, style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (hasPersonality) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Personality & Background',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 15.5)),
                        const SizedBox(height: 8),
                        for (final item in [
                          if (c.career.isNotEmpty) ('Career / Studies', c.career),
                          if (c.interests.isNotEmpty)
                            ('Interests & Hobbies', c.interests),
                          if (c.favoriteTopics.isNotEmpty)
                            ('Favorite Topics', c.favoriteTopics),
                          if (c.strengths.isNotEmpty) ('Strengths', c.strengths),
                          if (c.weaknesses.isNotEmpty)
                            ('Weaknesses', c.weaknesses),
                          if (c.valuesText.isNotEmpty)
                            ('Values & Beliefs', c.valuesText),
                          if (c.goals.isNotEmpty) ('Goals', c.goals),
                          if (c.dislikes.isNotEmpty) ('Dislikes', c.dislikes),
                          if (c.funFacts.isNotEmpty) ('Fun Facts', c.funFacts),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text('${item.$1}: ${item.$2}'),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Relationships
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('Relationships',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15.5)),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                _addRelationshipDialog(context, repo, c.id),
                            icon: const Icon(LucideIcons.plus, size: 16),
                            label: const Text('Link'),
                          ),
                        ],
                      ),
                      if (data.relationships.isEmpty)
                        Text('No relationships linked.',
                            style: TextStyle(color: cs.onSurfaceVariant))
                      else
                        for (final r in data.relationships)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ContactProfileScreen(
                                    contactId: r.otherContact.id),
                              ),
                            ),
                            title: Text(
                              r.isOutgoing
                                  ? '${c.fullName} → ${r.otherContact.fullName}'
                                  : '${r.otherContact.fullName} → ${c.fullName}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(r.relationship.relationshipLabel),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon:
                                      const Icon(LucideIcons.pencil, size: 16),
                                  onPressed: () => _editRelLabel(
                                      context, repo, r.relationship),
                                ),
                                IconButton(
                                  icon: const Icon(LucideIcons.trash,
                                      size: 16),
                                  onPressed: () => repo.deleteRelationship(
                                      r.relationship.id),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Financial Summary
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Financial Summary',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15.5)),
                      const SizedBox(height: 8),
                      if (!fin.hasTransactions)
                        Text('No financial activity recorded.',
                            style: TextStyle(color: cs.onSurfaceVariant))
                      else ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Paid: ₹${(fin.totalPaidMinor / 100).toStringAsFixed(0)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'Received: ₹${(fin.totalReceivedMinor / 100).toStringAsFixed(0)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (!fin.hasLoans)
                          Text('No outstanding balance.',
                              style: TextStyle(color: cs.onSurfaceVariant))
                        else ...[
                          if (fin.netLoanLentMinor != 0)
                            Text(
                              fin.netLoanLentMinor > 0
                                  ? '${c.fullName} owes you: ₹${(fin.netLoanLentMinor / 100).toStringAsFixed(0)}'
                                  : 'Over-repaid lent: ₹${(-fin.netLoanLentMinor / 100).toStringAsFixed(0)}',
                              style: TextStyle(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w700),
                            ),
                          if (fin.netLoanBorrowedMinor != 0)
                            Text(
                              fin.netLoanBorrowedMinor > 0
                                  ? 'You owe ${c.fullName}: ₹${(fin.netLoanBorrowedMinor / 100).toStringAsFixed(0)}'
                                  : 'Over-repaid borrowed: ₹${(-fin.netLoanBorrowedMinor / 100).toStringAsFixed(0)}',
                              style: TextStyle(
                                  color: cs.error, fontWeight: FontWeight.w700),
                            ),
                          if (fin.netLoanLentMinor == 0 &&
                              fin.netLoanBorrowedMinor == 0)
                            Text('No outstanding balance.',
                                style: TextStyle(color: cs.onSurfaceVariant)),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Chronological Interactions & Follow-ups
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text('Follow-ups',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15.5)),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => _addFollowupDialog(context, repo, c.id),
                            icon: const Icon(LucideIcons.alarm_clock_plus, size: 16),
                            label: const Text('Follow-up'),
                          ),
                        ],
                      ),
                      StreamBuilder<List<PersonFollowup>>(
                        stream: repo.watchFollowupsForContact(c.id),
                        builder: (context, fSnap) {
                          final fups = fSnap.data ?? const [];
                          if (fups.isEmpty) return const SizedBox.shrink();
                          return Column(
                            children: [
                              for (final f in fups)
                                CheckboxListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  value: f.isCompleted,
                                  onChanged: (_) => repo.toggleFollowup(f),
                                  title: Text(
                                    f.note,
                                    style: TextStyle(
                                      decoration: f.isCompleted
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Due ${f.dueDate.toLocal().toString().split(' ').first}',
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      StreamBuilder<List<PersonInteraction>>(
                        stream: repo.watchInteractionsForContact(c.id),
                        builder: (context, iSnap) {
                          final logs = iSnap.data ?? const [];
                          if (logs.isEmpty) return const SizedBox.shrink();
                          return Column(
                            children: [
                              for (final log in logs)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(LucideIcons.message_circle,
                                      size: 18, color: cs.primary),
                                  title: Text(log.description),
                                  subtitle: Text(
                                      '${log.interactionType} • ${log.dateKey}'),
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

              // Chronological Interactions
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Interactions History',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15.5)),
                      if (data.firstInteractionDateKey != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'First recorded: ${data.firstInteractionDateKey}  •  Latest: ${data.lastInteractionDateKey}',
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                      const SizedBox(height: 8),
                      if (data.interactions.isEmpty)
                        Text('No recorded interactions yet.',
                            style: TextStyle(color: cs.onSurfaceVariant))
                      else
                        for (final item in data.interactions)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              item.module == 'Journal'
                                  ? LucideIcons.book_open
                                  : item.module == 'Finance'
                                      ? LucideIcons.wallet
                                      : LucideIcons.calendar,
                              color: cs.primary,
                              size: 20,
                            ),
                            title: Text(item.title,
                                maxLines: 2, overflow: TextOverflow.ellipsis),
                            subtitle: Text(item.subtitle),
                            onTap: () async {
                              if (item.module == 'Journal') {
                                ref
                                    .read(selectedDateKeyProvider.notifier)
                                    .state = item.dateKey;
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => const JournalScreen()),
                                );
                              } else if (item.module == 'Finance') {
                                final tx = data.transactions
                                    .where((t) => t.id == item.referenceId)
                                    .firstOrNull;
                                if (tx != null) {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) =>
                                        TransactionFormSheet(existing: tx),
                                  );
                                }
                              }
                            },
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addRelationshipDialog(
    BuildContext context,
    PeopleRepository repo,
    String fromId,
  ) async {
    final others = (await repo.getAllActiveContacts())
        .where((c) => c.id != fromId)
        .toList();
    if (others.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add another contact first.')),
        );
      }
      return;
    }
    var selectedToId = others.first.id;
    final labelCtrl = TextEditingController();

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Link Relationship'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedToId,
                decoration: const InputDecoration(labelText: 'Person'),
                items: others
                    .map((c) => DropdownMenuItem(
                        value: c.id, child: Text(c.fullName)))
                    .toList(),
                onChanged: (v) =>
                    setState(() => selectedToId = v ?? others.first.id),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Relationship Label',
                  hintText: 'e.g. Brother, Friend, Classmate, Mentor',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (labelCtrl.text.trim().isEmpty) return;
                await repo.addRelationship(
                  fromContactId: fromId,
                  toContactId: selectedToId,
                  relationshipLabel: labelCtrl.text,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Link'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editRelLabel(
    BuildContext context,
    PeopleRepository repo,
    ContactRelationship rel,
  ) async {
    final ctrl = TextEditingController(text: rel.relationshipLabel);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Relationship'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Relationship Label'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              await repo.updateRelationship(rel.id, ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _logInteractionDialog(
    BuildContext context,
    PeopleRepository repo,
    String contactId,
  ) async {
    var type = 'meeting';
    final descCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Log Interaction'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(value: 'meeting', child: Text('Meeting')),
                  DropdownMenuItem(value: 'call', child: Text('Call')),
                  DropdownMenuItem(value: 'chat', child: Text('Conversation')),
                  DropdownMenuItem(value: 'project', child: Text('Project')),
                  DropdownMenuItem(value: 'shared', child: Text('Shared Info')),
                ],
                onChanged: (v) => setState(() => type = v ?? 'meeting'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'What happened?'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (descCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().toUtc();
                final dk = now.toIso8601String().split('T').first;
                await repo.addInteraction(
                  contactId: contactId,
                  interactionType: type,
                  occurredAt: now,
                  dateKey: dk,
                  description: descCtrl.text,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    descCtrl.dispose();
  }

  Future<void> _addFollowupDialog(
    BuildContext context,
    PeopleRepository repo,
    String contactId,
  ) async {
    final noteCtrl = TextEditingController();
    var daysAhead = 3;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Follow-up Reminder'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Reminder Note'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: daysAhead,
                decoration: const InputDecoration(labelText: 'Due In'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('Tomorrow')),
                  DropdownMenuItem(value: 3, child: Text('3 Days')),
                  DropdownMenuItem(value: 7, child: Text('1 Week')),
                  DropdownMenuItem(value: 30, child: Text('1 Month')),
                ],
                onChanged: (v) => setState(() => daysAhead = v ?? 3),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (noteCtrl.text.trim().isEmpty) return;
                await repo.addFollowup(
                  contactId: contactId,
                  dueDate: DateTime.now().toUtc().add(Duration(days: daysAhead)),
                  note: noteCtrl.text,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    noteCtrl.dispose();
  }
}

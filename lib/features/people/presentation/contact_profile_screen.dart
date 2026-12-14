import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../finance/presentation/transaction_form_sheet.dart';
import '../../journal/presentation/journal_screen.dart';
import '../data/people_repository.dart';
import 'contact_form_sheet.dart';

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
        final phones = PeopleRepository.decodeStringList(c.phonesJson);
        final emails = PeopleRepository.decodeStringList(c.emailsJson);
        final fin = data.financialSummary;

        return Scaffold(
          appBar: AppBar(
            title: Text(c.fullName),
            actions: [
              IconButton(
                tooltip: 'Edit Contact',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ContactFormSheet(existing: c),
                ),
              ),
              IconButton(
                tooltip: 'Delete Contact',
                icon: const Icon(Icons.delete_outline),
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
                                    c.fullName[0].toUpperCase(),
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
                                    Chip(
                                      label: Text(c.source.toUpperCase(),
                                          style: const TextStyle(fontSize: 11)),
                                      visualDensity: VisualDensity.compact,
                                    ),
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
                      if (phones.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text('Phone: ${phones.join(', ')}'),
                      ],
                      if (emails.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Email: ${emails.join(', ')}'),
                      ],
                      if (c.birthday != null && c.birthday!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Birthday: ${c.birthday}'),
                      ],
                      if (data.tags.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          children: data.tags
                              .map((t) => Chip(
                                    label: Text('#${t.name}'),
                                    visualDensity: VisualDensity.compact,
                                  ))
                              .toList(),
                        ),
                      ],
                      if (c.notes.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(c.notes,
                            style: TextStyle(color: cs.onSurfaceVariant)),
                      ],
                    ],
                  ),
                ),
              ),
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

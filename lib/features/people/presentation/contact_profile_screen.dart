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
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15.5)),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                _addRelationshipDialog(context, repo, c.id),
                            icon: const Icon(Icons.add_rounded, size: 16),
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
                                      const Icon(Icons.edit_outlined, size: 16),
                                  onPressed: () => _editRelLabel(
                                      context, repo, r.relationship),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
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
                                  ? Icons.menu_book_rounded
                                  : item.module == 'Finance'
                                      ? Icons.account_balance_wallet_rounded
                                      : Icons.event_rounded,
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
}

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../../core/providers/module_providers.dart';
import '../finance/presentation/transaction_form_sheet.dart';
import '../knowledge/presentation/knowledge_screen.dart';
import '../learnings/presentation/save_learning_screen.dart';
import '../library/presentation/library_screen.dart';
import '../people/presentation/contact_form_sheet.dart';

Future<void> showQuickCaptureSheet(BuildContext context, WidgetRef ref) async {
  final registry = ref.read(moduleRegistryProvider);
  final disabled = ref.read(disabledModuleIdsProvider);
  final extCaptures = registry.quickCaptures(disabledModules: disabled);

  await showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quick Capture',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _QuickChip(
                  icon: LucideIcons.banknote,
                  label: 'Expense',
                  onTap: () {
                    Navigator.pop(ctx);
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const TransactionFormSheet(),
                    );
                  },
                ),
                _QuickChip(
                  icon: LucideIcons.lightbulb,
                  label: 'Learning',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const SaveLearningScreen()));
                  },
                ),
                _QuickChip(
                  icon: LucideIcons.user_plus,
                  label: 'Person',
                  onTap: () {
                    Navigator.pop(ctx);
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const ContactFormSheet(),
                    );
                  },
                ),
                _QuickChip(
                  icon: LucideIcons.circle_check_big,
                  label: 'Task',
                  onTap: () {
                    Navigator.pop(ctx);
                    _quickAddTaskDialog(context, ref);
                  },
                ),
                _QuickChip(
                  icon: LucideIcons.book_open_text,
                  label: 'Knowledge',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const KnowledgeScreen()));
                  },
                ),
                _QuickChip(
                  icon: LucideIcons.library,
                  label: 'Library',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const LibraryScreen()));
                  },
                ),
                for (final act in extCaptures)
                  _QuickChip(
                    icon: act.icon,
                    label: act.label,
                    onTap: () {
                      Navigator.pop(ctx);
                      act.onTrigger(context);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _quickAddTaskDialog(BuildContext context, WidgetRef ref) async {
  final ctrl = TextEditingController();
  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Quick Task'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Task title'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () async {
            if (ctrl.text.trim().isEmpty) return;
            await ref
                .read(googleTasksRepositoryProvider)
                .createTask(title: ctrl.text);
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Add'),
        ),
      ],
    ),
  );
  ctrl.dispose();
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      onPressed: onTap,
    );
  }
}

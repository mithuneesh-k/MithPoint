import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  bool _syncing = false;
  bool _showCompleted = false;
  String _selectedListId = 'all';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(googleTasksRepositoryProvider);
    final prefs = ref.watch(preferencesServiceProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks'),
        actions: [
          IconButton(
            tooltip: _showCompleted ? 'Hide Completed' : 'Show Completed',
            icon: Icon(
              _showCompleted
                  ? LucideIcons.circle_check
                  : LucideIcons.circle_check,
            ),
            onPressed: () => setState(() => _showCompleted = !_showCompleted),
          ),
          IconButton(
            tooltip: 'Sync Google Tasks',
            icon: _syncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.refresh_ccw),
            onPressed: _syncing
                ? null
                : () async {
                    setState(() => _syncing = true);
                    final msg = await repo.syncWithGoogleTasks(interactive: true);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(msg)));
                      setState(() => _syncing = false);
                    }
                  },
          ),
        ],
      ),
      body: StreamBuilder<List<Task>>(
        stream: repo.watchAllTasks(),
        builder: (context, snap) {
          final all = snap.data ?? const [];
          final listIds = <String>{
            '@default',
            for (final t in all) t.googleTaskListId,
          }.toList();
          final filteredByList = _selectedListId == 'all'
              ? all
              : all.where((t) => t.googleTaskListId == _selectedListId).toList();
          final tasks = _showCompleted
              ? filteredByList
              : filteredByList.where((t) => !t.isCompleted).toList();
          return Column(
            children: [
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: const Text('All Lists'),
                        selected: _selectedListId == 'all',
                        onSelected: (_) =>
                            setState(() => _selectedListId = 'all'),
                      ),
                    ),
                    for (final lid in listIds)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(
                            prefs.googleTaskLists
                                    .where((l) => l['id'] == lid)
                                    .firstOrNull?['title'] ??
                                (lid == '@default' ? 'My Tasks' : lid),
                          ),
                          selected: _selectedListId == lid,
                          onSelected: (_) =>
                              setState(() => _selectedListId = lid),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: tasks.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.circle_check_big,
                                  size: 48,
                                  color: cs.primary.withValues(alpha: 0.6)),
                              const SizedBox(height: 12),
                              const Text(
                                'No tasks here yet.\nAdd a task or sync with Google Tasks.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        itemCount: tasks.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final t = tasks[i];
                          return Card(
                            child: CheckboxListTile(
                              value: t.isCompleted,
                              onChanged: (_) => repo.toggleTask(t),
                              title: Text(
                                t.title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  decoration: t.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  t.categoryName,
                                  if (t.dueDate != null)
                                    'Due ${DateFormat('d MMM').format(t.dueDate!.toLocal())}',
                                  if (t.googleTaskId != null) 'Google Tasks',
                                ].join(' • '),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addTaskDialog(context, repo),
        icon: const Icon(LucideIcons.list_plus),
        label: const Text('New Task'),
      ),
    );
  }

  Future<void> _addTaskDialog(BuildContext context, dynamic repo) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Task'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              await repo.createTask(
                title: titleCtrl.text,
                description: descCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
  }
}

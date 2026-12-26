import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/events/activity_repository.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/widgets/empty_state.dart';

class GlobalSearchScreen extends ConsumerStatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  ConsumerState<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends ConsumerState<GlobalSearchScreen> {
  String _query = '';
  List<SearchHit> _hits = const [];
  bool _loading = false;

  Future<void> _runSearch(String q) async {
    setState(() {
      _query = q;
      _loading = true;
    });
    final results = await ref.read(activityRepositoryProvider).globalSearch(q);
    if (mounted) {
      setState(() {
        _hits = results;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Search Finance, Habits, Tasks, Journal, Focus...',
            filled: false,
          ),
          onChanged: _runSearch,
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _query.trim().isEmpty
              ? const EmptyState(
                  icon: LucideIcons.search,
                  title: 'Search across MithPoint',
                  subtitle:
                      'Find transactions, habits, tasks, journal entries, focus sessions, and calendar events.',
                )
              : _hits.isEmpty
                  ? const EmptyState(
                      icon: LucideIcons.search_x,
                      title: 'No results found',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _hits.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final h = _hits[i];
                        return Card(
                          child: ListTile(
                            leading: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: cs.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                h.module,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onPrimaryContainer,
                                ),
                              ),
                            ),
                            title: Text(h.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              '${h.dateKey} • ${h.subtitle}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}

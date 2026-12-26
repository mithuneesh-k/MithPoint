import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/widgets/empty_state.dart';
import 'save_learning_screen.dart';

class LearningLibraryScreen extends ConsumerStatefulWidget {
  const LearningLibraryScreen({super.key});

  @override
  ConsumerState<LearningLibraryScreen> createState() =>
      _LearningLibraryScreenState();
}

class _LearningLibraryScreenState extends ConsumerState<LearningLibraryScreen> {
  String _search = '';
  String _category = 'All';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(learningRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Learning Library')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SaveLearningScreen()),
        ),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Add Learning'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search saved links, domains, notes...',
                prefixIcon: Icon(LucideIcons.search),
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<LearningResource>>(
              stream: repo.watchAll(search: _search, category: _category),
              builder: (context, snap) {
                final items = snap.data ?? const [];
                final categories = <String>{
                  'All',
                  ...items.map((e) => e.category),
                }.toList();

                return Column(
                  children: [
                    if (categories.length > 1)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: categories.map((cat) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilterChip(
                                label: Text(cat),
                                selected: _category == cat,
                                onSelected: (_) =>
                                    setState(() => _category = cat),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    Expanded(
                      child: items.isEmpty
                          ? const EmptyState(
                              icon: LucideIcons.bookmark,
                              title: 'No learning links yet',
                              subtitle:
                                  'Share a link from YouTube, Chrome, or any app to save it here.',
                            )
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 8, 16, 96),
                              itemCount: items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, i) {
                                final r = items[i];
                                return Card(
                                  child: ListTile(
                                    onTap: () => _openUrl(context, r.url),
                                    leading: CircleAvatar(
                                      backgroundColor:
                                          cs.primary.withValues(alpha: 0.12),
                                      child: Icon(LucideIcons.link,
                                          color: cs.primary),
                                    ),
                                    title: Text(
                                      r.title.isNotEmpty ? r.title : r.url,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text(
                                      '${r.sourceDomain} • ${r.category} • ${r.dateKey}${r.notes.isNotEmpty ? '\n${r.notes}' : ''}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: PopupMenuButton<String>(
                                      onSelected: (v) {
                                        if (v == 'open') {
                                          _openUrl(context, r.url);
                                        } else if (v == 'edit') {
                                          Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  SaveLearningScreen(
                                                      existing: r),
                                            ),
                                          );
                                        } else if (v == 'delete') {
                                          repo.deleteResource(r.id);
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                            value: 'open',
                                            child: Text('Open Link')),
                                        PopupMenuItem(
                                            value: 'edit', child: Text('Edit')),
                                        PopupMenuItem(
                                            value: 'delete',
                                            child: Text('Delete')),
                                      ],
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
          ),
        ],
      ),
    );
  }

  Future<void> _openUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $rawUrl')),
      );
    }
  }
}

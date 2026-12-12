import 'package:flutter/material.dart';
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
        icon: const Icon(Icons.add_link_rounded),
        label: const Text('Save Link'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(

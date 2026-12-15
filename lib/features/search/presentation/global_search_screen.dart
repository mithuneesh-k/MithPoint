import 'package:flutter/material.dart';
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

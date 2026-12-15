import 'package:flutter/material.dart';

import '../../calendar/presentation/calendar_screen.dart';
import '../../export/presentation/export_centre_screen.dart';
import '../../focus/presentation/focus_screen.dart';
import '../../learnings/presentation/learning_library_screen.dart';
import '../../manage/presentation/manage_screen.dart';
import '../../people/presentation/people_screen.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../search/presentation/global_search_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = [
      (
        icon: Icons.tune_rounded,
        title: 'Manage & Libraries',
        subtitle:
            'Central hub for Finance, Habits, Food, Clothing, People & Settings',
        page: const ManageScreen(),
      ),
      (
        icon: Icons.people_rounded,
        title: 'People (Contacts)',
        subtitle: 'Personal CRM, VCF import, relationships & history',
        page: const PeopleScreen(),
      ),
      (
        icon: Icons.bookmarks_rounded,

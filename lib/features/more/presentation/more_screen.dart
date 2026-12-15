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
        title: 'Learning Library',
        subtitle: 'Saved YouTube, article & web learning links',
        page: const LearningLibraryScreen(),
      ),
      (
        icon: Icons.timer_rounded,
        title: 'Focus Timer',
        subtitle: 'Pomodoro, custom countdown, stopwatch & reports',
        page: const FocusScreen(),
      ),
      (
        icon: Icons.event_rounded,
        title: 'Google Calendar',
        subtitle: 'Agenda, week & month views, optional OAuth sync',
        page: const CalendarScreen(),
      ),
      (
        icon: Icons.ios_share_rounded,
        title: 'Export Centre',
        subtitle: 'Export selected modules & date ranges (MD, TXT, CSV)',
        page: const ExportCentreScreen(),
      ),
      (
        icon: Icons.insights_rounded,
        title: 'Reports',
        subtitle: 'Cross-module finance, habits, focus & mood analytics',
        page: const ReportsScreen(),
      ),
      (
        icon: Icons.search_rounded,
        title: 'Global Search',
        subtitle: 'Search across transactions, habits, journal & focus',
        page: const GlobalSearchScreen(),

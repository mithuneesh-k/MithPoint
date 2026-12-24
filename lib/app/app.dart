import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/app_database.dart';
import '../core/providers/core_providers.dart';
import '../core/providers/module_providers.dart';
import '../features/learnings/data/learning_repository.dart';
import '../features/learnings/presentation/save_learning_screen.dart';
import '../features/people/presentation/contact_profile_screen.dart';
import 'navigation/app_shell.dart';
import 'theme/mithpoint_theme.dart';

class MithPointApp extends ConsumerStatefulWidget {
  const MithPointApp({super.key});

  @override
  ConsumerState<MithPointApp> createState() => _MithPointAppState();
}

class _MithPointAppState extends ConsumerState<MithPointApp>
    with WidgetsBindingObserver {
  late bool _locked;
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  static const _shareChannel = MethodChannel('com.mithpoint.mithpoint/share');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = ref.read(preferencesServiceProvider).appLockEnabled;
    _initShareHandling();
    _initMithDbSync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Future.microtask(() async {
        final syncSvc = ref.read(mithDbSyncServiceProvider);
        if (await syncSvc.hasSession()) {
          await syncSvc.syncNow();
        }
      });
    }
  }

  void _initMithDbSync() {
    Future.microtask(() async {
      final syncSvc = ref.read(mithDbSyncServiceProvider);
      await syncSvc.wakeServer();
      if (await syncSvc.hasSession()) {
        await syncSvc.syncNow();
      }
    });
  }

  void _initShareHandling() {
    _shareChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText' && call.arguments is String) {
        _openSharedLearning(call.arguments as String);
      }
    });
    Future.microtask(() async {
      try {
        final initial =
            await _shareChannel.invokeMethod<String>('getInitialSharedText');
        if (initial != null && initial.isNotEmpty) {
          _openSharedLearning(initial);
        }
      } catch (_) {}
    });
  }

  void _openSharedLearning(String sharedText) {
    final url = LearningRepository.extractUrlFromText(sharedText);
    if (url == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _navKey.currentContext;
      if (ctx == null) return;
      showModalBottomSheet(
        context: ctx,
        builder: (sheetCtx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.lightbulb_outline_rounded),
                title: const Text('Save to Learnings'),
                subtitle: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _navKey.currentState?.push(
                    MaterialPageRoute(
                        builder: (_) => SaveLearningScreen(initialUrl: url)),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_add_alt_1_outlined),
                title: const Text('Save Link to Person'),
                subtitle: const Text('Attach URL to a Contact profile'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _pickPersonForSharedUrl(ctx, url);
                },
              ),
            ],
          ),
        ),
      );
    });
  }

  Future<void> _pickPersonForSharedUrl(BuildContext context, String url) async {
    final repo = ref.read(peopleRepositoryProvider);
    final contacts = await repo.getAllActiveContacts();
    if (!context.mounted) return;
    final labelCtrl = TextEditingController(text: 'Link');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Link to Person'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: Column(
            children: [
              TextField(
                controller: labelCtrl,
                decoration:
                    const InputDecoration(labelText: 'Link Label (e.g. Instagram)'),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: contacts.length,
                  itemBuilder: (_, i) {
                    final c = contacts[i];
                    return ListTile(
                      title: Text(c.fullName),
                      onTap: () async {
                        Map<String, String> existingLinks = {};
                        try {
                          final d = jsonDecode(c.socialLinksJson);
                          if (d is Map) {
                            existingLinks = d.map((k, v) =>
                                MapEntry(k.toString(), v.toString()));
                          }
                        } catch (_) {}
                        final key = labelCtrl.text.trim().isEmpty
                            ? 'Link'
                            : labelCtrl.text.trim();
                        existingLinks[key] = url;
                        await (ref.read(appDatabaseProvider).update(
                                ref.read(appDatabaseProvider).contacts)
                              ..where((t) => t.id.equals(c.id)))
                            .write(
                          ContactsCompanion(
                            socialLinksJson:
                                Value(jsonEncode(existingLinks)),
                            updatedAt: Value(DateTime.now().toUtc()),
                          ),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _navKey.currentState?.push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ContactProfileScreen(contactId: c.id),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    labelCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final useDynamic = ref.watch(useDynamicColorProvider);
    final seedValue = ref.watch(seedColorProvider);
    final amoledDark = ref.watch(amoledDarkProvider);
    final cardRadius = ref.watch(cardRadiusProvider);
    final compactDensity = ref.watch(compactDensityProvider);

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        final lightScheme = (useDynamic && lightDynamic != null)
            ? lightDynamic
            : ColorScheme.fromSeed(
                seedColor: Color(seedValue),
                brightness: Brightness.light,
              );
        final darkScheme = (useDynamic && darkDynamic != null)
            ? darkDynamic
            : ColorScheme.fromSeed(
                seedColor: Color(seedValue),
                brightness: Brightness.dark,
              );

        return MaterialApp(
          navigatorKey: _navKey,
          title: 'MithPoint',
          debugShowCheckedModeBanner: false,
          themeMode: themeMode,
          theme: MithPointTheme.buildTheme(
            colorScheme: lightScheme,
            cardRadius: cardRadius,
            compactDensity: compactDensity,
          ),
          darkTheme: MithPointTheme.buildTheme(
            colorScheme: darkScheme,
            amoledDark: amoledDark,
            cardRadius: cardRadius,
            compactDensity: compactDensity,
          ),
          home: _locked
              ? _LockScreen(onUnlocked: () => setState(() => _locked = false))
              : const AppShell(),
        );
      },
    );
  }
}

class _LockScreen extends ConsumerStatefulWidget {
  const _LockScreen({required this.onUnlocked});
  final VoidCallback onUnlocked;

  @override
  ConsumerState<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<_LockScreen> {
  final _pinCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_tryBiometric);
  }

  Future<void> _tryBiometric() async {
    final prefs = ref.read(preferencesServiceProvider);
    if (!prefs.biometricEnabled) return;
    final ok = await ref.read(securityServiceProvider).authenticateBiometric();
    if (ok && mounted) widget.onUnlocked();
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesServiceProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, size: 48, color: cs.primary),
                const SizedBox(height: 16),
                Text(
                  'MithPoint Locked',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    labelText: 'Enter PIN',
                    errorText: _error,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final ok = await ref
                        .read(securityServiceProvider)
                        .verifyPin(_pinCtrl.text.trim());
                    if (ok) {
                      widget.onUnlocked();
                    } else {
                      setState(() => _error = 'Incorrect PIN');
                    }
                  },
                  child: const Text('Unlock'),
                ),
                if (prefs.biometricEnabled) ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _tryBiometric,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: const Text('Use Biometrics'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

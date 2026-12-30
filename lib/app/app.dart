import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/app_database.dart';
import '../core/providers/core_providers.dart';
import '../core/providers/module_providers.dart';
import '../core/services/security_service.dart';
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
  bool _weeklyRequired = false;
  DateTime? _pausedAt;
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  static const _shareChannel = MethodChannel('com.mithpoint.mithpoint/share');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final prefs = ref.read(preferencesServiceProvider);
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final weeklyOk = syncSvc.isWeeklyPasswordVerifiedSync;
    _weeklyRequired = !weeklyOk;
    _locked = prefs.appLockEnabled || _weeklyRequired;
    _initShareHandling();
    _initMithDbSync();
  }

  @override
  void dispose() {
    ref.read(mithDbSyncServiceProvider).stopForegroundFreshnessPolling();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
      ref.read(mithDbSyncServiceProvider).stopForegroundFreshnessPolling();
    } else if (state == AppLifecycleState.resumed) {
      final prefs = ref.read(preferencesServiceProvider);
      Future.microtask(() async {
        final syncSvc = ref.read(mithDbSyncServiceProvider);
        final hasSess = await syncSvc.hasSession();
        if (!hasSess && mounted) {
          setState(() {
            _weeklyRequired = true;
            _locked = true;
          });
          return;
        }
        if (prefs.appLockEnabled && _pausedAt != null && mounted) {
          if (DateTime.now().difference(_pausedAt!) >
              const Duration(seconds: 15)) {
            setState(() {
              _weeklyRequired = false;
              _locked = true;
            });
          }
        }
        _pausedAt = null;
        await syncSvc.syncNow();
        syncSvc.startForegroundFreshnessPolling();
      });
    }
  }

  void _initMithDbSync() {
    Future.microtask(() async {
      final syncSvc = ref.read(mithDbSyncServiceProvider);
      await syncSvc.wakeServer();
      final hasSess = await syncSvc.hasSession();
      if (!hasSess) {
        if (mounted) {
          setState(() {
            _weeklyRequired = true;
            _locked = true;
          });
        }
        return;
      }
      await syncSvc.syncNow();
      syncSvc.startForegroundFreshnessPolling();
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
                leading: const Icon(LucideIcons.lightbulb),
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
                leading: const Icon(LucideIcons.user_plus),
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
    final seedValue = ref.watch(seedColorProvider);
    final amoledDark = ref.watch(amoledDarkProvider);
    final cardRadius = ref.watch(cardRadiusProvider);
    final compactDensity = ref.watch(compactDensityProvider);

    final primary = Color(seedValue);
    final lightScheme = MithPointTheme.buildLightColorScheme(primary);
    final darkScheme = MithPointTheme.buildDarkColorScheme(
      primary: primary,
      amoled: amoledDark,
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
          ? _LockScreen(
              weeklyRequired: _weeklyRequired,
              onUnlocked: () {
                final wasWeekly = _weeklyRequired;
                setState(() {
                  _locked = false;
                  _weeklyRequired = false;
                });
                Future.microtask(() async {
                  final syncSvc = ref.read(mithDbSyncServiceProvider);
                  if (await syncSvc.hasSession()) {
                    await syncSvc.syncNow(force: true, fullPull: wasWeekly);
                    syncSvc.startForegroundFreshnessPolling();
                  }
                });
              },
            )
          : const AppShell(),
    );
  }
}

class _LockScreen extends ConsumerStatefulWidget {
  const _LockScreen({
    required this.onUnlocked,
    required this.weeklyRequired,
  });

  final VoidCallback onUnlocked;
  final bool weeklyRequired;

  @override
  ConsumerState<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<_LockScreen> {
  final _pwCtrl = TextEditingController();
  final _ans1Ctrl = TextEditingController();
  final _ans2Ctrl = TextEditingController();
  String _mode = 'password'; // password, personal
  String? _error;
  bool _busy = false;
  bool _obscure = true;
  bool _hasSecQuestions = false;
  bool _biometricReady = false;
  bool _weeklyRequired = false;
  SecurityQuestionPair _questions = const SecurityQuestionPair(
    question1: 'What is your college name?',
    question2: 'What is your hometown / birth city?',
  );
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;

  @override
  void initState() {
    super.initState();
    _weeklyRequired = widget.weeklyRequired;
    Future.microtask(_initGate);
  }

  Future<void> _initGate() async {
    final sec = ref.read(securityServiceProvider);
    final prefs = ref.read(preferencesServiceProvider);
    final syncSvc = ref.read(mithDbSyncServiceProvider);

    final hasSess = await syncSvc.hasSession();
    final bioLinked = await sec.isBiometricLinked();
    final canBio = await sec.canUseBiometrics();
    final hasQ = await sec.hasSecurityQuestions();
    final q = await sec.getSecurityQuestions();

    final needsWeekly = widget.weeklyRequired || !hasSess;
    final canDailyBio =
        !needsWeekly && prefs.biometricEnabled && bioLinked && canBio;

    if (!mounted) return;
    setState(() {
      _weeklyRequired = needsWeekly;
      _biometricReady = canDailyBio;
      _hasSecQuestions = !needsWeekly && hasQ;
      _questions = q;
      if (_weeklyRequired) _mode = 'password';
    });

    if (canDailyBio) {
      await _tryBiometric();
    }
  }

  Future<void> _tryBiometric() async {
    if (_weeklyRequired || !_biometricReady) return;
    final prefs = ref.read(preferencesServiceProvider);
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final sec = ref.read(securityServiceProvider);
    if (!prefs.biometricEnabled || !await sec.isBiometricLinked()) return;
    if (!await syncSvc.hasSession()) {
      if (mounted) setState(() => _weeklyRequired = true);
      return;
    }
    final ok = await sec.authenticateBiometric();
    if (ok && mounted) widget.onUnlocked();
  }

  @override
  void dispose() {
    _pwCtrl.dispose();
    _ans1Ctrl.dispose();
    _ans2Ctrl.dispose();
    super.dispose();
  }

  bool get _isLockedOut =>
      _lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!);

  void _recordFailure(String message) {
    _failedAttempts++;
    if (_failedAttempts >= 5) {
      _lockoutUntil = DateTime.now().add(const Duration(seconds: 30));
      _failedAttempts = 0;
      setState(() => _error = 'Too many attempts. Wait 30 seconds.');
    } else {
      setState(() => _error = message);
    }
  }

  Future<void> _unlockWithPasswordOrPin() async {
    if (_isLockedOut || _busy) return;
    final input = _pwCtrl.text.trim();
    if (input.isEmpty) {
      setState(() => _error = _weeklyRequired
          ? 'Enter your main MithDB password for weekly verification'
          : 'Enter your MithDB password or PIN');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final sec = ref.read(securityServiceProvider);
    final syncSvc = ref.read(mithDbSyncServiceProvider);

    // 1. Quick PIN is ONLY permitted during an already-verified week.
    if (!_weeklyRequired && await sec.hasPin() && await sec.verifyPin(input)) {
      if (mounted) widget.onUnlocked();
      return;
    }

    // 2. Verify main MithDB password online first (required for weekly token renewal)
    final authRes = await syncSvc.authenticateWithPasswordDetailed(input);
    if (authRes.ok) {
      await sec.cachePassword(input);
      if (mounted) {
        setState(() => _busy = false);
        widget.onUnlocked();
      }
      return;
    }

    // If the live server explicitly rejected the password, NEVER fall back to stale cache!
    if (authRes.serverRejected) {
      if (mounted) {
        setState(() => _busy = false);
        _recordFailure(authRes.error ?? 'Incorrect MithDB database password.');
      }
      return;
    }

    // 3. Offline fallback ONLY when MithDB server is unreachable & real DB password was cached previously
    final offlineOk = await sec.verifyOfflinePassword(input);
    if (!mounted) return;
    setState(() => _busy = false);
    if (offlineOk) {
      widget.onUnlocked();
    } else {
      _recordFailure(_weeklyRequired
          ? 'Connect to internet to verify weekly MithDB password (or use previously verified DB password).'
          : 'Incorrect MithDB password or PIN');
    }
  }

  Future<void> _unlockWithPersonalDetails() async {
    if (_isLockedOut || _busy || _weeklyRequired) return;
    final a1 = _ans1Ctrl.text.trim();
    final a2 = _ans2Ctrl.text.trim();
    if (a1.isEmpty || a2.isEmpty) {
      setState(() => _error = 'Answer both personal security questions');
      return;
    }
    final sec = ref.read(securityServiceProvider);
    final ok = await sec.verifySecurityAnswers(a1, a2);
    if (!mounted) return;
    if (ok) {
      widget.onUnlocked();
    } else {
      _recordFailure('Personal details did not match');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        _weeklyRequired
                            ? LucideIcons.key_round
                            : LucideIcons.shield_check,
                        size: 44,
                        color: cs.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _weeklyRequired
                            ? 'Weekly MithDB Unlock'
                            : 'MithPoint Security Gate',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _weeklyRequired
                            ? 'Enter your main MithDB database password to unlock another week of database access.'
                            : 'Verify your identity to access MithOS & MithDB',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_hasSecQuestions && !_weeklyRequired) ...[
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: 'password',
                              label: Text('Password / PIN'),
                            ),
                            ButtonSegment(
                              value: 'personal',
                              label: Text('Personal Details'),
                            ),
                          ],
                          selected: {_mode},
                          onSelectionChanged: (s) => setState(() {
                            _mode = s.first;
                            _error = null;
                          }),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_mode == 'password') ...[
                        TextField(
                          controller: _pwCtrl,
                          obscureText: _obscure,
                          onSubmitted: (_) => _unlockWithPasswordOrPin(),
                          decoration: InputDecoration(
                            labelText: _weeklyRequired
                                ? 'Main MithDB Database Password'
                                : 'MithDB Password or PIN',
                            errorText: _error,
                            suffixIcon: IconButton(
                              icon: Icon(_obscure
                                  ? LucideIcons.eye
                                  : LucideIcons.eye_off),
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed:
                              _busy ? null : _unlockWithPasswordOrPin,
                          child: Text(_busy
                              ? 'Verifying with MithDB...'
                              : (_weeklyRequired
                                  ? 'Unlock 7-Day Access'
                                  : 'Unlock MithOS')),
                        ),
                      ] else ...[
                        Text(
                          _questions.question1,
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _ans1Ctrl,
                          decoration: const InputDecoration(
                            hintText: 'Your answer',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _questions.question2,
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _ans2Ctrl,
                          decoration: InputDecoration(
                            hintText: 'Your answer',
                            errorText: _error,
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _unlockWithPersonalDetails,
                          child: const Text('Verify Personal Details'),
                        ),
                      ],
                      if (_biometricReady) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _tryBiometric,
                          icon: const Icon(LucideIcons.fingerprint_pattern),
                          label: const Text('Unlock with Linked Biometrics'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

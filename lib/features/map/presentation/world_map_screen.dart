import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/location_weather_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/icon_color_picker.dart';

class WorldMapScreen extends ConsumerStatefulWidget {
  const WorldMapScreen({
    super.key,
    this.initialQuery,
    this.pickForContactId,
    this.pickForContactName,
  });

  final String? initialQuery;
  final String? pickForContactId;
  final String? pickForContactName;

  @override
  ConsumerState<WorldMapScreen> createState() => _WorldMapScreenState();
}

class _WorldMapScreenState extends ConsumerState<WorldMapScreen> {
  final _mapController = MapController();
  final _searchCtrl = TextEditingController();
  final _pickNameCtrl = TextEditingController();

  String _filterKind = 'all'; // all, saved, travel, happiness
  String _selectedLabelFilter = '';
  String _selectedPersonFilterId = '';
  String _regionQuery = '';
  bool _showSavedPlacesView = false;
  String _savedTab = 'all'; // all, travel, happiness
  String _savedSearch = '';

  LatLng? _selectedPoint;
  LatLng? _currentGpsPoint;
  Place? _selectedPlace;
  String? _selectedTravelLabel;
  bool _searching = false;
  bool _locating = false;
  bool _satelliteMode = true;
  bool _didInitialFocus = false;
  bool _didAutoGps = false;
  double _currentZoom = 15.8;
  List<Map<String, dynamic>> _searchResults = const [];

  // Contact picker state
  bool _pickIsHome = false;
  List<String> _pickLabels = [];
  String _pickIcon = 'map_pin';
  String _pickColorHex = '#2563EB';
  String _pickStreet = '';
  String _pickTown = '';
  String _pickCity = '';
  String _pickState = '';
  String _pickCountry = '';
  bool _savingPick = false;

  bool get _isPickerMode =>
      widget.pickForContactId != null || widget.pickForContactName != null;

  List<String> _parseLabels(Place p) {
    final raw = p.customLabel.trim();
    if (raw.startsWith('[')) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        final list = decoded
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();
        if (list.isNotEmpty) return list;
      } catch (_) {}
    }
    if (raw.isNotEmpty) {
      return raw
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    if (p.placeType.trim().isNotEmpty &&
        p.placeType != 'custom' &&
        p.placeType != 'place') {
      return [p.placeType.trim()];
    }
    return const [];
  }

  (String street, String town) _parseStreetAndTown(String address) {
    if (address.contains('|')) {
      final parts = address.split('|');
      return (parts[0].trim(), parts.length > 1 ? parts[1].trim() : '');
    }
    return (address.trim(), '');
  }

  String _formatStreetAndTown(String street, String town) {
    final s = street.trim();
    final t = town.trim();
    if (s.isNotEmpty && t.isNotEmpty) return '$s | $t';
    return s.isNotEmpty ? s : t;
  }

  String _placeIconName(Place p) {
    if (p.iconName.trim().isNotEmpty) return p.iconName.trim();
    if (p.placeType == 'home') return 'house';
    return 'map_pin';
  }

  Color _placeColor(Place p, Color fallback) {
    if (p.colorHex.trim().isNotEmpty) {
      return CategoryIcons.parseHex(p.colorHex, fallback);
    }
    if (p.placeType == 'home') return const Color(0xFF2563EB);
    return fallback;
  }

  String _locationLine(Place p) {
    final (street, town) = _parseStreetAndTown(p.address);
    return [street, town, p.cityRegion, p.stateRegion, p.country]
        .where((s) => s.trim().isNotEmpty)
        .join(', ');
  }

  List<String> _decodeIds(String raw) {
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Strict People Here matcher: explicitly linked contacts OR specific street/town/place-name match.
  /// Never dumps everyone sharing the same broad city.
  List<Contact> _peopleAtPlace(Place? place, List<Contact> contacts) {
    if (place == null) return const [];
    final linkedIds = _decodeIds(place.linkedContactIdsJson).toSet();
    final (street, town) = _parseStreetAndTown(place.address);
    final specificTokens = [
      street.toLowerCase(),
      town.toLowerCase(),
      place.name.toLowerCase(),
    ].where((t) => t.trim().length >= 3).toList();

    return contacts.where((c) {
      if (linkedIds.contains(c.id)) return true;
      if (specificTokens.isEmpty) return false;
      final addrBlob = '${c.addressesJson} ${c.notes}'.toLowerCase();
      return specificTokens.any((tok) => addrBlob.contains(tok));
    }).toList();
  }

  LatLng _initialCenterFromPrefs() {
    final prefs = ref.read(preferencesServiceProvider);
    final lat = prefs.homeLat;
    final lng = prefs.homeLng;
    if (lat != null && lng != null) {
      return LatLng(lat, lng);
    }
    return const LatLng(20.5937, 78.9629);
  }

  double _initialZoomFromPrefs() {
    final prefs = ref.read(preferencesServiceProvider);
    if (prefs.homeLat != null && prefs.homeLng != null) {
      return 15.8;
    }
    return 4.5;
  }

  @override
  void initState() {
    super.initState();
    _currentZoom = _initialZoomFromPrefs();
    final prefs = ref.read(preferencesServiceProvider);
    if (prefs.homeLat != null && prefs.homeLng != null) {
      _selectedPoint = LatLng(prefs.homeLat!, prefs.homeLng!);
    }
    if (_isPickerMode) {
      final who = (widget.pickForContactName ?? '').trim();
      _pickNameCtrl.text = who.isNotEmpty ? "$who's Place" : 'Pinned Location';
    }
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
      _regionQuery = widget.initialQuery!.trim();
      Future.microtask(
          () => _searchNominatim(widget.initialQuery!, autoSelectFirst: true));
    } else {
      Future.microtask(_autoLocateHomeIfUncached);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _pickNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _autoLocateHomeIfUncached() async {
    if (_didAutoGps || !mounted) return;
    _didAutoGps = true;
    final db = ref.read(appDatabaseProvider);
    final places = await db.select(db.places).get();
    final home = places
        .where((p) =>
            (p.placeType == 'home' || p.name.toLowerCase().contains('house')) &&
            p.latitude != null &&
            p.longitude != null)
        .firstOrNull;
    if (home != null && home.latitude != null && home.longitude != null) {
      final pt = LatLng(home.latitude!, home.longitude!);
      await ref
          .read(preferencesServiceProvider)
          .setHomeCoordinates(pt.latitude, pt.longitude, label: home.name);
      if (mounted && !_didInitialFocus) {
        _didInitialFocus = true;
        setState(() {
          _selectedPlace = _isPickerMode ? null : home;
          _selectedPoint = pt;
          _currentZoom = 16.0;
        });
        _mapController.move(pt, 16.0);
      }
      return;
    }

    final prefs = ref.read(preferencesServiceProvider);
    if (prefs.homeLat != null && prefs.homeLng != null) {
      final pt = LatLng(prefs.homeLat!, prefs.homeLng!);
      if (mounted && !_didInitialFocus) {
        _didInitialFocus = true;
        setState(() {
          _selectedPoint = pt;
          _currentZoom = 15.8;
        });
        _mapController.move(pt, 15.8);
      }
      return;
    }

    final snap = await LocationWeatherService.instance
        .fetchCurrentLocationAndWeather(includeWeather: false);
    if (!mounted || snap?.latitude == null || snap?.longitude == null) return;
    final pt = LatLng(snap!.latitude!, snap.longitude!);
    await prefs.setHomeCoordinates(pt.latitude, pt.longitude,
        label: snap.locationName);
    setState(() => _currentGpsPoint = pt);
    if (!_didInitialFocus) {
      _didInitialFocus = true;
      setState(() {
        _selectedPoint = pt;
        _currentZoom = 15.8;
        if (_isPickerMode && snap.locationName.isNotEmpty) {
          _pickCity = snap.locationName;
        }
      });
      _mapController.move(pt, 15.8);
    }
  }

  Future<void> _locateCurrentGps() async {
    setState(() => _locating = true);
    try {
      final snap = await LocationWeatherService.instance
          .fetchCurrentLocationAndWeather(includeWeather: false);
      if (!mounted) return;
      if (snap?.latitude == null || snap?.longitude == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Could not read GPS location. Ensure Location permission is enabled.'),
          ),
        );
        return;
      }
      final pt = LatLng(snap!.latitude!, snap.longitude!);
      _didInitialFocus = true;
      setState(() {
        _currentGpsPoint = pt;
        _selectedPoint = pt;
        _selectedPlace = null;
        _selectedTravelLabel = null;
        _currentZoom = 16.5;
      });
      _mapController.move(pt, 16.5);
      if (_isPickerMode) {
        _reverseGeocodePoint(pt);
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _searchNominatim(String q, {bool autoSelectFirst = false}) async {
    final trimmed = q.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _regionQuery = '';
        _searchResults = const [];
      });
      return;
    }
    setState(() {
      _searching = true;
      _regionQuery = trimmed;
    });
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?format=json&addressdetails=1&limit=5&q=${Uri.encodeComponent(trimmed)}',
      );
      final res = await http
          .get(uri, headers: {'User-Agent': 'MithPoint/4.5'})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        final typed = list.whereType<Map<String, dynamic>>().toList();
        if (mounted) {
          setState(() => _searchResults = typed);
          if (autoSelectFirst && typed.isNotEmpty) {
            _selectNominatimResult(typed.first);
          }
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _selectNominatimResult(Map<String, dynamic> r) {
    final lat = double.tryParse(r['lat']?.toString() ?? '');
    final lon = double.tryParse(r['lon']?.toString() ?? '');
    if (lat == null || lon == null) return;
    final target = LatLng(lat, lon);
    final addr = (r['address'] as Map<String, dynamic>?) ?? const {};
    final street = (addr['road'] ?? addr['neighbourhood'] ?? addr['suburb'] ?? '').toString();
    final town = (addr['town'] ?? addr['village'] ?? addr['hamlet'] ?? '').toString();
    final city = (addr['city'] ?? addr['county'] ?? addr['state_district'] ?? '').toString();
    final state = (addr['state'] ?? '').toString();
    final country = (addr['country'] ?? '').toString();
    final displayFirst =
        (r['display_name']?.toString() ?? '').split(',').first.trim();

    _didInitialFocus = true;
    setState(() {
      _selectedPoint = target;
      _selectedPlace = null;
      _selectedTravelLabel = null;
      _searchResults = const [];
      _currentZoom = 16.0;
      if (_isPickerMode) {
        if (displayFirst.isNotEmpty) _pickNameCtrl.text = displayFirst;
        _pickStreet = street;
        _pickTown = town;
        _pickCity = city;
        _pickState = state;
        _pickCountry = country;
      }
    });
    _mapController.move(target, 16.0);
  }

  Future<void> _reverseGeocodePoint(LatLng pt) async {
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&lat=${pt.latitude}&lon=${pt.longitude}',
      );
      final res = await http
          .get(uri, headers: {'User-Agent': 'MithPoint/4.5'})
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 200 && mounted) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final addr = (data['address'] as Map<String, dynamic>?) ?? const {};
        setState(() {
          _pickStreet = (addr['road'] ?? addr['neighbourhood'] ?? addr['suburb'] ?? '').toString();
          _pickTown = (addr['town'] ?? addr['village'] ?? addr['hamlet'] ?? '').toString();
          _pickCity = (addr['city'] ?? addr['county'] ?? addr['state_district'] ?? '').toString();
          _pickState = (addr['state'] ?? '').toString();
          _pickCountry = (addr['country'] ?? '').toString();
        });
      }
    } catch (_) {}
  }

  Future<void> _openInGoogleMaps(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _confirmContactPick() async {
    final pt = _selectedPoint;
    if (pt == null) return;
    setState(() => _savingPick = true);
    try {
      final finalName = _pickNameCtrl.text.trim().isNotEmpty
          ? _pickNameCtrl.text.trim()
          : (_pickTown.isNotEmpty
              ? _pickTown
              : (_pickCity.isNotEmpty ? _pickCity : 'Pinned Location'));
      final streetTown = _formatStreetAndTown(_pickStreet, _pickTown);

      if (widget.pickForContactId != null &&
          widget.pickForContactId!.trim().isNotEmpty) {
        final db = ref.read(appDatabaseProvider);
        final now = DateTime.now().toUtc();
        final pType = _pickIsHome ? 'home' : 'custom';
        await db.into(db.places).insert(
              PlacesCompanion.insert(
                id: const Uuid().v4(),
                name: finalName,
                placeType: Value(pType),
                customLabel: Value(jsonEncode(_pickLabels)),
                iconName: Value(_pickIcon),
                colorHex: Value(_pickColorHex),
                latitude: Value(pt.latitude),
                longitude: Value(pt.longitude),
                address: Value(streetTown),
                cityRegion: Value(_pickCity),
                stateRegion: Value(_pickState),
                country: Value(_pickCountry),
                linkedContactIdsJson:
                    Value(jsonEncode([widget.pickForContactId!])),
                notes: Value(
                    'Pinned for ${widget.pickForContactName ?? "Contact"}'),
                createdAt: now,
                updatedAt: Value(now),
              ),
            );
        ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
      }

      if (mounted) {
        Navigator.of(context).pop(<String, dynamic>{
          'lat': pt.latitude,
          'lng': pt.longitude,
          'name': finalName,
          'street': _pickStreet,
          'town': _pickTown,
          'city': _pickCity,
          'state': _pickState,
          'country': _pickCountry,
          'labels': _pickLabels,
          'icon': _pickIcon,
          'color': _pickColorHex,
        });
      }
    } finally {
      if (mounted) setState(() => _savingPick = false);
    }
  }

  Future<List<String>?> _openLabelsDialog(
    BuildContext context,
    List<String> currentLabels,
    List<String> allKnownLabels,
  ) async {
    final selected = currentLabels.toSet();
    final newCtrl = TextEditingController();
    final searchCtrl = TextEditingController();
    final known = {...allKnownLabels, ...currentLabels}.toList()..sort();

    return showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final sq = searchCtrl.text.trim().toLowerCase();
          final filtered = known
              .where((l) => sq.isEmpty || l.toLowerCase().contains(sq))
              .toList();
          return AlertDialog(
            title: const Text('Labels'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: searchCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(LucideIcons.search, size: 16),
                      hintText: 'Search labels...',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setDlg(() {}),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: newCtrl,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'New label name...',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.tonal(
                        onPressed: () {
                          final v = newCtrl.text.trim();
                          if (v.isEmpty) return;
                          setDlg(() {
                            if (!known.contains(v)) known.add(v);
                            selected.add(v);
                            newCtrl.clear();
                          });
                        },
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: filtered.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text(
                              'No labels yet. Create one above.',
                              style: TextStyle(fontSize: 12),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final label = filtered[idx];
                              final checked = selected.contains(label);
                              return CheckboxListTile(
                                dense: true,
                                value: checked,
                                title: Text(label),
                                onChanged: (val) => setDlg(() {
                                  if (val == true) {
                                    selected.add(label);
                                  } else {
                                    selected.remove(label);
                                  }
                                }),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, selected.toList()),
                child: Text('Done (${selected.length})'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openFilterDialog(
    BuildContext context,
    List<String> allLabels,
    List<Contact> contacts,
  ) async {
    String tmpKind = _filterKind;
    String tmpLabel = _selectedLabelFilter;
    String tmpPerson = _selectedPersonFilterId;
    final labelSearch = TextEditingController();
    final personSearch = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final lq = labelSearch.text.trim().toLowerCase();
          final pq = personSearch.text.trim().toLowerCase();
          final shownLabels = allLabels
              .where((l) => lq.isEmpty || l.toLowerCase().contains(lq))
              .toList();
          final shownContacts = contacts
              .where((c) => pq.isEmpty || c.fullName.toLowerCase().contains(pq))
              .take(30)
              .toList();
          return AlertDialog(
            title: const Text('Filter MithMap'),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Layer',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final f in const [
                          ('all', 'All Pins'),
                          ('saved', 'Saved Places'),
                          ('travel', 'Travel'),
                          ('happiness', 'Happy Places'),
                        ])
                          ChoiceChip(
                            label: Text(f.$2,
                                style: const TextStyle(fontSize: 11.5)),
                            selected: tmpKind == f.$1,
                            onSelected: (_) => setDlg(() => tmpKind = f.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('Filter by Label',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    TextField(
                      controller: labelSearch,
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'Search labels...',
                        prefixIcon: Icon(LucideIcons.search, size: 15),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDlg(() {}),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          label: const Text('Any Label',
                              style: TextStyle(fontSize: 11)),
                          selected: tmpLabel.isEmpty,
                          onSelected: (_) => setDlg(() => tmpLabel = ''),
                        ),
                        for (final lb in shownLabels)
                          ChoiceChip(
                            label:
                                Text(lb, style: const TextStyle(fontSize: 11)),
                            selected: tmpLabel == lb,
                            onSelected: (_) => setDlg(() => tmpLabel = lb),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('Filter by Person',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    TextField(
                      controller: personSearch,
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'Search people...',
                        prefixIcon: Icon(LucideIcons.search, size: 15),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDlg(() {}),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          label: const Text('Everyone',
                              style: TextStyle(fontSize: 11)),
                          selected: tmpPerson.isEmpty,
                          onSelected: (_) => setDlg(() => tmpPerson = ''),
                        ),
                        for (final c in shownContacts)
                          ChoiceChip(
                            label: Text(c.fullName,
                                style: const TextStyle(fontSize: 11)),
                            selected: tmpPerson == c.id,
                            onSelected: (_) => setDlg(() => tmpPerson = c.id),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  setState(() {
                    _filterKind = 'all';
                    _selectedLabelFilter = '';
                    _selectedPersonFilterId = '';
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('Reset'),
              ),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _filterKind = tmpKind;
                    _selectedLabelFilter = tmpLabel;
                    _selectedPersonFilterId = tmpPerson;
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final db = ref.watch(appDatabaseProvider);
    final rq = _regionQuery.toLowerCase();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isPickerMode
            ? 'Pin Map · ${widget.pickForContactName ?? "Contact"}'
            : 'MithMap'),
        actions: [
          if (!_isPickerMode)
            TextButton.icon(
              onPressed: () =>
                  setState(() => _showSavedPlacesView = !_showSavedPlacesView),
              icon: Icon(
                _showSavedPlacesView ? LucideIcons.map : LucideIcons.bookmark,
                size: 16,
              ),
              label: Text(_showSavedPlacesView ? 'Map' : 'Saved Places'),
            ),
          IconButton(
            tooltip:
                _satelliteMode ? 'Switch to Street Map' : 'Switch to Satellite',
            icon: Icon(_satelliteMode ? LucideIcons.map : LucideIcons.globe),
            onPressed: () => setState(() => _satelliteMode = !_satelliteMode),
          ),
          IconButton(
            tooltip: 'GPS Locate',
            icon: _locating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.crosshair),
            onPressed: _locating ? null : () => _locateCurrentGps(),
          ),
        ],
      ),
      body: StreamBuilder<List<Place>>(
        stream: db.select(db.places).watch(),
        builder: (context, pSnap) {
          final places = pSnap.data ?? const <Place>[];
          final allKnownLabels = <String>{
            for (final p in places) ..._parseLabels(p),
          }.toList()
            ..sort();

          final homePlace = places
              .where((p) =>
                  (p.placeType == 'home' ||
                      p.name.toLowerCase().contains('house')) &&
                  p.latitude != null &&
                  p.longitude != null)
              .firstOrNull;

          if (!_didInitialFocus && homePlace != null) {
            _didInitialFocus = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final homePt =
                  LatLng(homePlace.latitude!, homePlace.longitude!);
              ref.read(preferencesServiceProvider).setHomeCoordinates(
                  homePt.latitude, homePt.longitude,
                  label: homePlace.name);
              setState(() {
                _selectedPlace = _isPickerMode ? null : homePlace;
                _selectedPoint = homePt;
                _currentZoom = 16.0;
              });
              _mapController.move(homePt, 16.0);
            });
          }

          return StreamBuilder<List<TravelHistoryData>>(
            stream: db.select(db.travelHistory).watch(),
            builder: (context, tSnap) {
              final trips = tSnap.data ?? const <TravelHistoryData>[];
              return StreamBuilder<List<Contact>>(
                stream: (db.select(db.contacts)
                      ..where((c) => c.isArchived.equals(false))
                      ..orderBy([(c) => OrderingTerm.asc(c.fullName)]))
                    .watch(),
                builder: (context, cSnap) {
                  final contacts = cSnap.data ?? const <Contact>[];

                  final filteredPlaces = places.where((p) {
                    if (_filterKind == 'happiness' &&
                        !_parseLabels(p)
                            .any((l) => l.toLowerCase().contains('happy'))) {
                      return false;
                    }
                    if (_filterKind == 'travel' &&
                        !_parseLabels(p)
                            .any((l) => l.toLowerCase().contains('travel'))) {
                      return false;
                    }
                    if (_selectedLabelFilter.isNotEmpty &&
                        !_parseLabels(p).contains(_selectedLabelFilter)) {
                      return false;
                    }
                    if (_selectedPersonFilterId.isNotEmpty &&
                        !_decodeIds(p.linkedContactIdsJson)
                            .contains(_selectedPersonFilterId)) {
                      return false;
                    }
                    if (rq.isEmpty) return true;
                    return '${p.name} ${p.address} ${p.cityRegion} ${p.stateRegion} ${p.country} ${_parseLabels(p).join(' ')}'
                        .toLowerCase()
                        .contains(rq);
                  }).toList();

                  if (_showSavedPlacesView && !_isPickerMode) {
                    final sq = _savedSearch.trim().toLowerCase();
                    final savedList = places.where((p) {
                      if (sq.isNotEmpty) {
                        final hay =
                            '${p.name} ${_locationLine(p)} ${_parseLabels(p).join(' ')}'
                                .toLowerCase();
                        if (!hay.contains(sq)) return false;
                      }
                      if (_savedTab == 'happiness') {
                        return _parseLabels(p)
                            .any((l) => l.toLowerCase().contains('happy'));
                      }
                      return true;
                    }).toList();

                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: TextField(
                            decoration: const InputDecoration(
                              isDense: true,
                              prefixIcon: Icon(LucideIcons.search, size: 17),
                              hintText: 'Search saved places, labels, towns...',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) =>
                                setState(() => _savedSearch = v),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              for (final tab in [
                                ('all', 'All Saved (${places.length})'),
                                ('travel', 'Travel (${trips.length})'),
                                ('happiness', 'Happy Places'),
                              ])
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(tab.$2,
                                        style: const TextStyle(fontSize: 11.5)),
                                    selected: _savedTab == tab.$1,
                                    onSelected: (_) =>
                                        setState(() => _savedTab = tab.$1),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: _savedTab == 'travel'
                              ? ListView.builder(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: trips.length,
                                  itemBuilder: (_, idx) {
                                    final t = trips[idx];
                                    return Card(
                                      child: ListTile(
                                        leading: const CircleAvatar(
                                          backgroundColor: Color(0xFFF59E0B),
                                          child: Icon(LucideIcons.plane,
                                              color: Colors.white, size: 17),
                                        ),
                                        title: Text(t.destination,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700)),
                                        subtitle: Text(
                                            '${t.startDate} • ${t.travelType}'),
                                        trailing: const Icon(
                                            LucideIcons.map_pin,
                                            size: 16),
                                        onTap: () {
                                          if (t.latitude != null &&
                                              t.longitude != null) {
                                            final pt = LatLng(
                                                t.latitude!, t.longitude!);
                                            setState(() {
                                              _showSavedPlacesView = false;
                                              _selectedPlace = null;
                                              _selectedPoint = pt;
                                              _selectedTravelLabel =
                                                  '${t.destination} (${t.startDate})';
                                              _currentZoom = 15.0;
                                            });
                                            _mapController.move(pt, 15.0);
                                          }
                                        },
                                      ),
                                    );
                                  },
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: savedList.length,
                                  itemBuilder: (_, idx) {
                                    final p = savedList[idx];
                                    final labels = _parseLabels(p);
                                    return Card(
                                      child: ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor:
                                              _placeColor(p, cs.primary),
                                          child: Icon(
                                            CategoryIcons.forName(
                                                _placeIconName(p)),
                                            color: Colors.white,
                                            size: 17,
                                          ),
                                        ),
                                        title: Text(p.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700)),
                                        subtitle: Text(
                                          [
                                            if (labels.isNotEmpty)
                                              labels.join(', '),
                                            _locationLine(p),
                                          ]
                                              .where((s) => s.isNotEmpty)
                                              .join(' • '),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: const Icon(
                                                  LucideIcons.pencil,
                                                  size: 16),
                                              onPressed: () {
                                                if (p.latitude != null &&
                                                    p.longitude != null) {
                                                  _openPlaceSheet(
                                                    context,
                                                    db,
                                                    LatLng(p.latitude!,
                                                        p.longitude!),
                                                    contacts,
                                                    allKnownLabels,
                                                    existing: p,
                                                  );
                                                }
                                              },
                                            ),
                                            const Icon(
                                                LucideIcons.chevron_right,
                                                size: 16),
                                          ],
                                        ),
                                        onTap: () {
                                          if (p.latitude != null &&
                                              p.longitude != null) {
                                            final pt = LatLng(
                                                p.latitude!, p.longitude!);
                                            setState(() {
                                              _showSavedPlacesView = false;
                                              _selectedPlace = p;
                                              _selectedPoint = pt;
                                              _selectedTravelLabel = null;
                                              _currentZoom = 16.0;
                                            });
                                            _mapController.move(pt, 16.0);
                                          }
                                        },
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  }

                  final markers = <Marker>[];
                  if (_filterKind == 'all' ||
                      _filterKind == 'saved' ||
                      _filterKind == 'happiness') {
                    for (final p in filteredPlaces) {
                      if (p.latitude == null || p.longitude == null) continue;
                      final pinColor = _placeColor(p, cs.primary);
                      final pinIcon = CategoryIcons.forName(_placeIconName(p));
                      markers.add(
                        Marker(
                          point: LatLng(p.latitude!, p.longitude!),
                          width: 42,
                          height: 42,
                          child: GestureDetector(
                            onTap: () {
                              final pt = LatLng(p.latitude!, p.longitude!);
                              setState(() {
                                _selectedPlace = p;
                                _selectedPoint = pt;
                                _selectedTravelLabel = null;
                              });
                              _mapController.move(pt, 16.0);
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: pinColor,
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2.2),
                                boxShadow: const [
                                  BoxShadow(
                                      color: Colors.black38, blurRadius: 5),
                                ],
                              ),
                              child: Icon(
                                pinIcon,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                  }

                  if (_filterKind == 'all' || _filterKind == 'travel') {
                    for (final t in trips) {
                      if (t.latitude == null || t.longitude == null) continue;
                      markers.add(
                        Marker(
                          point: LatLng(t.latitude!, t.longitude!),
                          width: 38,
                          height: 38,
                          child: GestureDetector(
                            onTap: () {
                              final pt = LatLng(t.latitude!, t.longitude!);
                              setState(() {
                                _selectedPlace = null;
                                _selectedPoint = pt;
                                _selectedTravelLabel =
                                    '${t.destination} (${t.startDate})';
                              });
                              _mapController.move(pt, 14.5);
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B),
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2),
                                boxShadow: const [
                                  BoxShadow(
                                      color: Colors.black26, blurRadius: 4),
                                ],
                              ),
                              child: const Icon(LucideIcons.plane,
                                  color: Colors.white, size: 16),
                            ),
                          ),
                        ),
                      );
                    }
                  }

                  if (_currentGpsPoint != null) {
                    markers.add(
                      Marker(
                        point: _currentGpsPoint!,
                        width: 30,
                        height: 30,
                        child: Container(
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF06B6D4).withValues(alpha: 0.25),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: const Color(0xFF06B6D4), width: 2),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x9906B6D4), blurRadius: 10),
                            ],
                          ),
                          child: Center(
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0891B2),
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  if (_selectedPoint != null) {
                    final selColor = _selectedPlace != null
                        ? _placeColor(_selectedPlace!, cs.primary)
                        : cs.primary;
                    final selIcon = _selectedPlace != null
                        ? CategoryIcons.forName(_placeIconName(_selectedPlace!))
                        : LucideIcons.crosshair;
                    markers.add(
                      Marker(
                        point: _selectedPoint!,
                        width: 44,
                        height: 44,
                        child: Container(
                          decoration: BoxDecoration(
                            color: selColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [
                              BoxShadow(color: Colors.black45, blurRadius: 8),
                            ],
                          ),
                          child: Icon(
                            selIcon,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    );
                  }

                  final peopleHere = _peopleAtPlace(_selectedPlace, contacts);
                  final hasActiveFilter = _filterKind != 'all' ||
                      _selectedLabelFilter.isNotEmpty ||
                      _selectedPersonFilterId.isNotEmpty;

                  return Stack(
                    children: [
                      // Full-Screen Interactive Satellite / Street Map
                      Positioned.fill(
                        child: FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter:
                                _selectedPoint ?? _initialCenterFromPrefs(),
                            initialZoom: _currentZoom,
                            onPositionChanged: (pos, _) {
                              _currentZoom = pos.zoom;
                            },
                            onTap: (_, latLng) {
                              setState(() {
                                _selectedPoint = latLng;
                                _selectedPlace = null;
                                _selectedTravelLabel = null;
                                _searchResults = const [];
                              });
                              if (_isPickerMode) {
                                _reverseGeocodePoint(latLng);
                              }
                            },
                            onLongPress: (_, latLng) {
                              if (!_isPickerMode) {
                                _openPlaceSheet(context, db, latLng, contacts,
                                    allKnownLabels);
                              }
                            },
                          ),
                          children: [
                            if (_satelliteMode) ...[
                              TileLayer(
                                urlTemplate:
                                    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                                userAgentPackageName: 'com.mithos.mithpoint',
                              ),
                              TileLayer(
                                urlTemplate:
                                    'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
                                userAgentPackageName: 'com.mithos.mithpoint',
                              ),
                            ] else
                              TileLayer(
                                urlTemplate:
                                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName: 'com.mithos.mithpoint',
                              ),
                            MarkerLayer(markers: markers),
                          ],
                        ),
                      ),

                      // Top Search + Filter Bar (clean, no 4 pill row, no Focus Home)
                      Positioned(
                        top: 10,
                        left: 12,
                        right: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Material(
                              elevation: 4,
                              shadowColor: Colors.black26,
                              borderRadius: BorderRadius.circular(18),
                              color: cs.surface.withValues(alpha: 0.88),
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(10, 6, 8, 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _searchCtrl,
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          border: InputBorder.none,
                                          hintText:
                                              'Search street, town, city, place...',
                                          prefixIcon: Icon(LucideIcons.search,
                                              size: 16),
                                        ),
                                        onSubmitted: (q) => _searchNominatim(q,
                                            autoSelectFirst: true),
                                      ),
                                    ),
                                    if (!_isPickerMode)
                                      IconButton(
                                        tooltip: 'Filter',
                                        icon: Badge(
                                          isLabelVisible: hasActiveFilter,
                                          child: const Icon(
                                              LucideIcons.sliders_horizontal,
                                              size: 18),
                                        ),
                                        onPressed: () => _openFilterDialog(
                                            context, allKnownLabels, contacts),
                                      ),
                                    FilledButton.tonal(
                                      onPressed: _searching
                                          ? null
                                          : () => _searchNominatim(
                                              _searchCtrl.text,
                                              autoSelectFirst: true),
                                      style: FilledButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12),
                                      ),
                                      child: Text(_searching ? '...' : 'Go'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_searchResults.isNotEmpty)
                              Container(
                                margin: const EdgeInsets.only(top: 6),
                                constraints:
                                    const BoxConstraints(maxHeight: 190),
                                decoration: BoxDecoration(
                                  color: cs.surface.withValues(alpha: 0.96),
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: const [
                                    BoxShadow(
                                        color: Colors.black26, blurRadius: 8)
                                  ],
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: _searchResults.length,
                                  separatorBuilder: (_, __) =>
                                      const Divider(height: 1),
                                  itemBuilder: (_, idx) {
                                    final r = _searchResults[idx];
                                    return ListTile(
                                      dense: true,
                                      leading: const Icon(LucideIcons.map_pin,
                                          size: 16),
                                      title: Text(
                                        r['display_name']?.toString() ?? '',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      onTap: () => _selectNominatimResult(r),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),

                      // Top-Left Translucent "People Here" Overlay (strict matching)
                      if (!_isPickerMode && _selectedPlace != null)
                        Positioned(
                          left: 12,
                          top: 72,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                                maxWidth: 215, maxHeight: 190),
                            child: Material(
                              elevation: 4,
                              borderRadius: BorderRadius.circular(16),
                              color: cs.surface.withValues(alpha: 0.84),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(LucideIcons.users,
                                            size: 13, color: cs.primary),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            'People Here (${peopleHere.length})',
                                            style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    if (peopleHere.isEmpty)
                                      Text(
                                        'No contacts linked to this street/place.',
                                        style: TextStyle(
                                            fontSize: 10.5,
                                            color: cs.onSurfaceVariant),
                                      )
                                    else
                                      Flexible(
                                        child: ListView.builder(
                                          shrinkWrap: true,
                                          itemCount: peopleHere.length,
                                          itemBuilder: (_, idx) {
                                            final c = peopleHere[idx];
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 3),
                                              child: Text(
                                                '• ${c.fullName}',
                                                style: const TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight:
                                                        FontWeight.w600),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                      // Right Floating Control Column (Zoom + Pin)
                      Positioned(
                        right: 12,
                        top: 72,
                        child: Column(
                          children: [
                            _MapFloatButton(
                              icon: LucideIcons.plus,
                              tooltip: 'Zoom In',
                              onPressed: () {
                                final next =
                                    (_currentZoom + 1.2).clamp(2.0, 18.5);
                                _currentZoom = next;
                                _mapController.move(
                                  _selectedPoint ?? _initialCenterFromPrefs(),
                                  next,
                                );
                              },
                            ),
                            const SizedBox(height: 6),
                            _MapFloatButton(
                              icon: LucideIcons.minus,
                              tooltip: 'Zoom Out',
                              onPressed: () {
                                final next =
                                    (_currentZoom - 1.2).clamp(2.0, 18.5);
                                _currentZoom = next;
                                _mapController.move(
                                  _selectedPoint ?? _initialCenterFromPrefs(),
                                  next,
                                );
                              },
                            ),
                            if (!_isPickerMode) ...[
                              const SizedBox(height: 8),
                              _MapFloatButton(
                                icon: LucideIcons.map_pin,
                                tooltip: 'Pin Place Here',
                                highlight: true,
                                onPressed: () => _openPlaceSheet(
                                  context,
                                  db,
                                  _selectedPoint ?? _initialCenterFromPrefs(),
                                  contacts,
                                  allKnownLabels,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Docked Contact Location Picker Card OR Translucent Bottom Selected Place Card
                      if (_isPickerMode)
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 14,
                          child: Material(
                            elevation: 10,
                            borderRadius: BorderRadius.circular(22),
                            color: cs.surface,
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(LucideIcons.map_pin,
                                          size: 17, color: cs.primary),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          _selectedPoint != null
                                              ? 'Pin: ${_selectedPoint!.latitude.toStringAsFixed(5)}, ${_selectedPoint!.longitude.toStringAsFixed(5)}'
                                              : 'Tap anywhere on the map or search above',
                                          style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          icon: const Icon(LucideIcons.tag,
                                              size: 15),
                                          label: Text(
                                              'Labels (${_pickLabels.length})'),
                                          onPressed: () async {
                                            final res = await _openLabelsDialog(
                                              context,
                                              _pickLabels,
                                              allKnownLabels,
                                            );
                                            if (res != null) {
                                              setState(() => _pickLabels = res);
                                            }
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FilterChip(
                                        label: const Text('My House'),
                                        selected: _pickIsHome,
                                        onSelected: (v) =>
                                            setState(() => _pickIsHome = v),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  IconAndColorSelectorRow(
                                    iconName: _pickIcon,
                                    colorHex: _pickColorHex,
                                    onIconChanged: (ic) =>
                                        setState(() => _pickIcon = ic),
                                    onColorChanged: (hex) =>
                                        setState(() => _pickColorHex = hex),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _pickNameCtrl,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: 'Location Name',
                                      hintText: [
                                        _pickStreet,
                                        _pickTown,
                                        _pickCity,
                                        _pickState,
                                        _pickCountry
                                      ].where((s) => s.isNotEmpty).join(', '),
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  FilledButton.icon(
                                    onPressed: (_selectedPoint == null ||
                                            _savingPick)
                                        ? null
                                        : _confirmContactPick,
                                    icon: const Icon(LucideIcons.check,
                                        size: 17),
                                    label: Text(_savingPick
                                        ? 'Saving...'
                                        : 'Save & Link Location'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else if (_selectedPoint != null)
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 14,
                          child: Material(
                            elevation: 6,
                            borderRadius: BorderRadius.circular(20),
                            color: cs.surface.withValues(alpha: 0.87),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 16,
                                        backgroundColor: _selectedPlace != null
                                            ? _placeColor(
                                                _selectedPlace!, cs.primary)
                                            : cs.primary,
                                        child: Icon(
                                          _selectedPlace != null
                                              ? CategoryIcons.forName(
                                                  _placeIconName(
                                                      _selectedPlace!))
                                              : LucideIcons.map_pin,
                                          color: Colors.white,
                                          size: 15,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _selectedPlace?.name ??
                                                  _selectedTravelLabel ??
                                                  'Pinned (${_selectedPoint!.latitude.toStringAsFixed(4)}, ${_selectedPoint!.longitude.toStringAsFixed(4)})',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14),
                                            ),
                                            if (_selectedPlace != null &&
                                                _locationLine(_selectedPlace!)
                                                    .isNotEmpty)
                                              Text(
                                                _locationLine(_selectedPlace!),
                                                style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: cs.onSurfaceVariant),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (_selectedPlace != null) ...[
                                        IconButton(
                                          tooltip: 'Edit',
                                          icon: const Icon(LucideIcons.pencil,
                                              size: 16),
                                          onPressed: () => _openPlaceSheet(
                                            context,
                                            db,
                                            LatLng(
                                              _selectedPlace!.latitude ??
                                                  _selectedPoint!.latitude,
                                              _selectedPlace!.longitude ??
                                                  _selectedPoint!.longitude,
                                            ),
                                            contacts,
                                            allKnownLabels,
                                            existing: _selectedPlace,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete',
                                          icon: Icon(LucideIcons.trash,
                                              size: 16, color: cs.error),
                                          onPressed: () async {
                                            final p = _selectedPlace!;
                                            await (db.delete(db.places)
                                                  ..where((x) =>
                                                      x.id.equals(p.id)))
                                                .go();
                                            ref
                                                .read(
                                                    mithDbSyncServiceProvider)
                                                .triggerImmediateSync();
                                            setState(
                                                () => _selectedPlace = null);
                                          },
                                        ),
                                      ],
                                      IconButton(
                                        tooltip: 'Google Maps',
                                        icon: const Icon(
                                            LucideIcons.external_link,
                                            size: 16),
                                        onPressed: () => _openInGoogleMaps(
                                          _selectedPoint!.latitude,
                                          _selectedPoint!.longitude,
                                        ),
                                      ),
                                      if (_selectedPlace == null)
                                        FilledButton.tonal(
                                          onPressed: () => _openPlaceSheet(
                                            context,
                                            db,
                                            _selectedPoint!,
                                            contacts,
                                            allKnownLabels,
                                          ),
                                          child: const Text('Pin Here'),
                                        ),
                                    ],
                                  ),
                                  if (_selectedPlace != null &&
                                      _parseLabels(_selectedPlace!)
                                          .isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 4,
                                      children: [
                                        for (final lb
                                            in _parseLabels(_selectedPlace!))
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: cs.primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              lb,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: cs.onPrimaryContainer,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openPlaceSheet(
    BuildContext context,
    AppDatabase db,
    LatLng point,
    List<Contact> contacts,
    List<String> allKnownLabels, {
    Place? existing,
  }) async {
    final versions = await db.select(db.lifeVersions).get();
    final quests = await db.select(db.goals).get();
    if (!context.mounted) return;

    final (initStreet, initTown) =
        _parseStreetAndTown(existing?.address ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final streetCtrl = TextEditingController(text: initStreet);
    final townCtrl = TextEditingController(text: initTown);
    final cityCtrl = TextEditingController(text: existing?.cityRegion ?? '');
    final stateCtrl = TextEditingController(text: existing?.stateRegion ?? '');
    final countryCtrl = TextEditingController(text: existing?.country ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    final driveCtrl = TextEditingController(text: existing?.driveUrl ?? '');
    final peopleSearchCtrl = TextEditingController();

    final selectedContactIds =
        _decodeIds(existing?.linkedContactIdsJson ?? '[]').toSet();
    final selectedVersionIds =
        _decodeIds(existing?.linkedVersionIdsJson ?? '[]').toSet();
    final selectedQuestIds =
        _decodeIds(existing?.linkedQuestIdsJson ?? '[]').toSet();

    bool isHome = existing?.placeType == 'home';
    List<String> selectedLabels =
        existing != null ? _parseLabels(existing) : [];
    String iconName = existing != null && existing.iconName.trim().isNotEmpty
        ? existing.iconName.trim()
        : (isHome ? 'house' : 'map_pin');
    String colorHex = existing != null && existing.colorHex.trim().isNotEmpty
        ? existing.colorHex.trim()
        : '#2563EB';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final pq = peopleSearchCtrl.text.trim().toLowerCase();
          final shownContacts = contacts
              .where(
                  (c) => pq.isEmpty || c.fullName.toLowerCase().contains(pq))
              .take(24)
              .toList();
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 12,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? 'Pin New Place' : 'Edit Saved Place',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Place Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: streetCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Street / Area',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: townCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Town / Village',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(
                            labelText: 'City',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: stateCtrl,
                          decoration: const InputDecoration(
                            labelText: 'State',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: countryCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Country',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(LucideIcons.tag, size: 15),
                          label: Text('Labels (${selectedLabels.length})'),
                          onPressed: () async {
                            final res = await _openLabelsDialog(
                              ctx,
                              selectedLabels,
                              allKnownLabels,
                            );
                            if (res != null) {
                              setSheet(() => selectedLabels = res);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        avatar: const Icon(LucideIcons.house, size: 14),
                        label: const Text('My House'),
                        selected: isHome,
                        onSelected: (v) => setSheet(() {
                          isHome = v;
                          if (v && iconName == 'map_pin') iconName = 'house';
                        }),
                      ),
                    ],
                  ),
                  if (selectedLabels.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final lb in selectedLabels)
                          Chip(
                            label:
                                Text(lb, style: const TextStyle(fontSize: 11)),
                            onDeleted: () => setSheet(() =>
                                selectedLabels =
                                    selectedLabels.where((x) => x != lb).toList()),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  const Text('Pin Icon & Colour',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  IconAndColorSelectorRow(
                    iconName: iconName,
                    colorHex: colorHex,
                    onIconChanged: (ic) => setSheet(() => iconName = ic),
                    onColorChanged: (hex) => setSheet(() => colorHex = hex),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: driveCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Google Drive URL (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text('Link People',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  TextField(
                    controller: peopleSearchCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(LucideIcons.search, size: 15),
                      hintText: 'Search contacts...',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setSheet(() {}),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final c in shownContacts)
                        FilterChip(
                          label: Text(c.fullName,
                              style: const TextStyle(fontSize: 11)),
                          selected: selectedContactIds.contains(c.id),
                          onSelected: (sel) => setSheet(() {
                            if (sel) {
                              selectedContactIds.add(c.id);
                            } else {
                              selectedContactIds.remove(c.id);
                            }
                          }),
                        ),
                    ],
                  ),
                  if (versions.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text('Link MithNicle Versions',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final v
                            in versions.where((x) => x.status != 'future'))
                          FilterChip(
                            label: Text('V${v.versionNumber} ${v.name}',
                                style: const TextStyle(fontSize: 11)),
                            selected: selectedVersionIds.contains(v.id),
                            onSelected: (sel) => setSheet(() {
                              if (sel) {
                                selectedVersionIds.add(v.id);
                              } else {
                                selectedVersionIds.remove(v.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                  if (quests.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text('Link MithQuest',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final qst in quests.take(16))
                          FilterChip(
                            label: Text(qst.name,
                                style: const TextStyle(fontSize: 11)),
                            selected: selectedQuestIds.contains(qst.id),
                            onSelected: (sel) => setSheet(() {
                              if (sel) {
                                selectedQuestIds.add(qst.id);
                              } else {
                                selectedQuestIds.remove(qst.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      final now = DateTime.now().toUtc();
                      final streetTown = _formatStreetAndTown(
                          streetCtrl.text, townCtrl.text);
                      final pType = isHome ? 'home' : 'custom';
                      final labelsJson = jsonEncode(selectedLabels);
                      if (existing == null) {
                        await db.into(db.places).insert(
                              PlacesCompanion.insert(
                                id: const Uuid().v4(),
                                name: nameCtrl.text.trim(),
                                placeType: Value(pType),
                                customLabel: Value(labelsJson),
                                iconName: Value(iconName),
                                colorHex: Value(colorHex),
                                latitude: Value(point.latitude),
                                longitude: Value(point.longitude),
                                address: Value(streetTown),
                                cityRegion: Value(cityCtrl.text.trim()),
                                stateRegion: Value(stateCtrl.text.trim()),
                                country: Value(countryCtrl.text.trim()),
                                driveUrl: Value(driveCtrl.text.trim()),
                                linkedContactIdsJson: Value(
                                    jsonEncode(selectedContactIds.toList())),
                                linkedVersionIdsJson: Value(
                                    jsonEncode(selectedVersionIds.toList())),
                                linkedQuestIdsJson:
                                    Value(jsonEncode(selectedQuestIds.toList())),
                                notes: Value(notesCtrl.text.trim()),
                                createdAt: now,
                                updatedAt: Value(now),
                              ),
                            );
                      } else {
                        await (db.update(db.places)
                              ..where((p) => p.id.equals(existing.id)))
                            .write(
                          PlacesCompanion(
                            name: Value(nameCtrl.text.trim()),
                            placeType: Value(pType),
                            customLabel: Value(labelsJson),
                            iconName: Value(iconName),
                            colorHex: Value(colorHex),
                            address: Value(streetTown),
                            cityRegion: Value(cityCtrl.text.trim()),
                            stateRegion: Value(stateCtrl.text.trim()),
                            country: Value(countryCtrl.text.trim()),
                            driveUrl: Value(driveCtrl.text.trim()),
                            linkedContactIdsJson: Value(
                                jsonEncode(selectedContactIds.toList())),
                            linkedVersionIdsJson: Value(
                                jsonEncode(selectedVersionIds.toList())),
                            linkedQuestIdsJson:
                                Value(jsonEncode(selectedQuestIds.toList())),
                            notes: Value(notesCtrl.text.trim()),
                            updatedAt: Value(now),
                          ),
                        );
                      }
                      if (isHome) {
                        await ref
                            .read(preferencesServiceProvider)
                            .setHomeCoordinates(
                              point.latitude,
                              point.longitude,
                              label: nameCtrl.text.trim(),
                            );
                      }
                      ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child:
                        Text(existing == null ? 'Save Place' : 'Update Place'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MapFloatButton extends StatelessWidget {
  const _MapFloatButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.highlight = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      elevation: 5,
      shadowColor: Colors.black26,
      shape: const CircleBorder(),
      color: highlight ? cs.primary : cs.surface.withValues(alpha: 0.9),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon,
            size: 19, color: highlight ? cs.onPrimary : cs.onSurface),
        onPressed: onPressed,
      ),
    );
  }
}

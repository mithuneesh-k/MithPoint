import 'dart:convert';

import 'package:drift/drift.dart' show Value;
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

class WorldMapScreen extends ConsumerStatefulWidget {
  const WorldMapScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  ConsumerState<WorldMapScreen> createState() => _WorldMapScreenState();
}

class _WorldMapScreenState extends ConsumerState<WorldMapScreen> {
  final _mapCtrl = MapController();
  final _searchCtrl = TextEditingController();
  String _filterKind = 'all'; // all, place, travel, happiness
  String _regionQuery = '';
  LatLng? _selectedPoint;
  Place? _selectedPlace;
  bool _searching = false;
  bool _didAutoFocusHome = false;

  static const _placeLabelOptions = [
    ('home', 'Home'),
    ('property', 'Property'),
    ('workplace', 'Workplace'),
    ('office', 'Office'),
    ('college', 'College'),
    ('school', 'School'),
    ('landmark', 'Landmark'),
    ('custom', '+ Custom'),
  ];

  String _badgeLabel(Place p) {
    if (p.placeType == 'custom' && p.customLabel.trim().isNotEmpty) {
      return p.customLabel.trim();
    }
    for (final opt in _placeLabelOptions) {
      if (opt.$1 == p.placeType) return opt.$2;
    }
    return p.customLabel.isNotEmpty ? p.customLabel : p.placeType;
  }

  String _locationLine(Place p) {
    return [p.cityRegion, p.stateRegion, p.country]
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

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
      _regionQuery = widget.initialQuery!.trim();
      _didAutoFocusHome = true;
      Future.microtask(() => _searchNominatim(widget.initialQuery!));
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchNominatim(String q) async {
    final trimmed = q.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _searching = true;
      _regionQuery = trimmed;
    });
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?format=json&addressdetails=1&limit=3&q=${Uri.encodeComponent(trimmed)}',
      );
      final res = await http.get(uri, headers: {'User-Agent': 'MithPoint/4.5'});
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        if (list.isNotEmpty) {
          final first = list.first as Map<String, dynamic>;
          final lat = double.tryParse(first['lat'].toString());
          final lon = double.tryParse(first['lon'].toString());
          if (lat != null && lon != null) {
            final target = LatLng(lat, lon);
            _mapCtrl.move(target, 12);
            if (mounted) setState(() => _selectedPoint = target);
          }
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _openGoogleMaps(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Place? _findHomePlace(List<Place> places) {
    return places.where((p) => p.placeType == 'home' && p.latitude != null && p.longitude != null).firstOrNull ??
        places.where((p) => p.name.trim().toLowerCase() == 'home' && p.latitude != null && p.longitude != null).firstOrNull ??
        places.where((p) => p.latitude != null && p.longitude != null).firstOrNull;
  }

  void _focusHome(List<Place> places) {
    final home = _findHomePlace(places);
    if (home == null || home.latitude == null || home.longitude == null) return;
    final pt = LatLng(home.latitude!, home.longitude!);
    _mapCtrl.move(pt, 15.0);
    setState(() {
      _selectedPlace = home;
      _selectedPoint = pt;
      _regionQuery = home.cityRegion.isNotEmpty ? home.cityRegion : home.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('World Map & Places'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Search city, state, country...',
                      prefixIcon: Icon(LucideIcons.search, size: 18),
                    ),
                    onSubmitted: _searchNominatim,
                  ),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: _searching ? null : () => _searchNominatim(_searchCtrl.text),
                  child: Text(_searching ? '...' : 'Go'),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final item in const [
                  ('all', 'All Pins'),
                  ('place', 'Saved Places'),
                  ('travel', 'Travel'),
                  ('happiness', 'Happy Places'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _filterKind == item.$1,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _filterKind = item.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: StreamBuilder<List<Place>>(
              stream: db.select(db.places).watch(),
              builder: (ctx, pSnap) {
                final places = pSnap.data ?? const <Place>[];
                final home = _findHomePlace(places);
                if (!_didAutoFocusHome && home != null && home.latitude != null && home.longitude != null) {
                  _didAutoFocusHome = true;
                  final homePt = LatLng(home.latitude!, home.longitude!);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    _mapCtrl.move(homePt, 15.0);
                    setState(() {
                      _selectedPlace = home;
                      _selectedPoint = homePt;
                      _regionQuery = home.cityRegion.isNotEmpty ? home.cityRegion : home.name;
                    });
                  });
                }

                return StreamBuilder<List<TravelHistoryData>>(
                  stream: db.select(db.travelHistory).watch(),
                  builder: (ctx, tSnap) {
                    final trips = tSnap.data ?? const <TravelHistoryData>[];
                    return StreamBuilder<List<Contact>>(
                      stream: (db.select(db.contacts)
                            ..where((c) => c.isArchived.equals(false)))
                          .watch(),
                      builder: (ctx, cSnap) {
                        final contacts = cSnap.data ?? const <Contact>[];

                        final markers = <Marker>[];
                        if (_filterKind == 'all' || _filterKind == 'place') {
                          for (final p in places) {
                            if (p.latitude == null || p.longitude == null) continue;
                            final isHome = p.placeType == 'home';
                            markers.add(
                              Marker(
                                point: LatLng(p.latitude!, p.longitude!),
                                width: 34,
                                height: 34,
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _selectedPlace = p;
                                    _selectedPoint = LatLng(p.latitude!, p.longitude!);
                                    _regionQuery = p.cityRegion.isNotEmpty ? p.cityRegion : p.name;
                                  }),
                                  child: Icon(
                                    isHome ? Icons.home_rounded : Icons.location_on,
                                    color: isHome ? const Color(0xFF2563EB) : const Color(0xFF0EA5E9),
                                    size: 30,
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
                                width: 32,
                                height: 32,
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _selectedPlace = null;
                                    _selectedPoint = LatLng(t.latitude!, t.longitude!);
                                    _regionQuery = t.destination;
                                  }),
                                  child: const Icon(
                                    Icons.flight_takeoff,
                                    color: Color(0xFFF59E0B),
                                    size: 26,
                                  ),
                                ),
                              ),
                            );
                          }
                        }
                        if (_selectedPoint != null) {
                          markers.add(
                            Marker(
                              point: _selectedPoint!,
                              width: 30,
                              height: 30,
                              child: const Icon(
                                Icons.my_location,
                                color: Color(0xFF16A36A),
                                size: 22,
                              ),
                            ),
                          );
                        }

                        final matchedPeople = contacts.where((c) {
                          if (_selectedPlace != null) {
                            final linked = _decodeIds(_selectedPlace!.linkedContactIdsJson);
                            if (linked.contains(c.id)) return true;
                          }
                          if (_regionQuery.isEmpty) return false;
                          final q = _regionQuery.toLowerCase();
                          return c.hometown.toLowerCase().contains(q) ||
                              c.addressesJson.toLowerCase().contains(q);
                        }).toList();

                        final initialCenter = home != null && home.latitude != null
                            ? LatLng(home.latitude!, home.longitude!)
                            : const LatLng(20.5937, 78.9629);
                        final initialZoom = home != null ? 15.0 : 4.0;

                        return Column(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Stack(
                                children: [
                                  FlutterMap(
                                    mapController: _mapCtrl,
                                    options: MapOptions(
                                      initialCenter: initialCenter,
                                      initialZoom: initialZoom,
                                      onTap: (_, latLng) {
                                        setState(() {
                                          _selectedPoint = latLng;
                                          _selectedPlace = null;
                                        });
                                        _openPlaceSheet(context, db, latLng, contacts);
                                      },
                                    ),
                                    children: [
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
                                      MarkerLayer(markers: markers),
                                    ],
                                  ),
                                  if (home != null)
                                    Positioned(
                                      top: 10,
                                      right: 10,
                                      child: FloatingActionButton.small(
                                        heroTag: 'map_focus_home',
                                        onPressed: () => _focusHome(places),
                                        child: const Icon(Icons.home_rounded, size: 18),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  border: Border(
                                    top: BorderSide(color: cs.outlineVariant),
                                  ),
                                ),
                                child: ListView(
                                  children: [
                                    if (_selectedPoint != null)
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  _selectedPlace?.name ??
                                                      (_regionQuery.isNotEmpty
                                                          ? _regionQuery
                                                          : 'Pinned (${_selectedPoint!.latitude.toStringAsFixed(3)}, ${_selectedPoint!.longitude.toStringAsFixed(3)})'),
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                                if (_selectedPlace != null)
                                                  Text(
                                                    '${_badgeLabel(_selectedPlace!)} • ${_locationLine(_selectedPlace!)}',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: cs.onSurfaceVariant,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          if (_selectedPlace != null)
                                            IconButton(
                                              icon: const Icon(LucideIcons.pencil, size: 16),
                                              onPressed: () => _openPlaceSheet(
                                                context,
                                                db,
                                                LatLng(_selectedPlace!.latitude ?? _selectedPoint!.latitude,
                                                    _selectedPlace!.longitude ?? _selectedPoint!.longitude),
                                                contacts,
                                                existing: _selectedPlace,
                                              ),
                                            ),
                                          TextButton.icon(
                                            onPressed: () => _openGoogleMaps(
                                              _selectedPoint!.latitude,
                                              _selectedPoint!.longitude,
                                            ),
                                            icon: const Icon(LucideIcons.external_link, size: 14),
                                            label: const Text('Maps'),
                                          ),
                                        ],
                                      ),
                                    if (places.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      SizedBox(
                                        height: 32,
                                        child: ListView(
                                          scrollDirection: Axis.horizontal,
                                          children: [
                                            for (final p in places)
                                              Padding(
                                                padding: const EdgeInsets.only(right: 6),
                                                child: ActionChip(
                                                  label: Text(
                                                    '${p.name} (${_badgeLabel(p)})',
                                                    style: const TextStyle(fontSize: 11),
                                                  ),
                                                  visualDensity: VisualDensity.compact,
                                                  onPressed: () {
                                                    if (p.latitude != null && p.longitude != null) {
                                                      final pt = LatLng(p.latitude!, p.longitude!);
                                                      _mapCtrl.move(pt, p.placeType == 'home' ? 15 : 13);
                                                      setState(() {
                                                        _selectedPlace = p;
                                                        _selectedPoint = pt;
                                                        _regionQuery = p.cityRegion.isNotEmpty ? p.cityRegion : p.name;
                                                      });
                                                    }
                                                  },
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 6),
                                    Text(
                                      'People Here (${matchedPeople.length})',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    if (matchedPeople.isEmpty)
                                      Text(
                                        'Search a city/state or tap a saved place to see connected people.',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      )
                                    else
                                      for (final c in matchedPeople)
                                        ListTile(
                                          dense: true,
                                          contentPadding: EdgeInsets.zero,
                                          leading: const Icon(LucideIcons.user, size: 16),
                                          title: Text(c.fullName, style: const TextStyle(fontSize: 13)),
                                          subtitle: Text(
                                            c.hometown.isNotEmpty ? c.hometown : 'Connected person',
                                            style: const TextStyle(fontSize: 11),
                                          ),
                                        ),
                                  ],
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
          ),
        ],
      ),
    );
  }

  Future<void> _openPlaceSheet(
    BuildContext context,
    AppDatabase db,
    LatLng point,
    List<Contact> contacts, {
    Place? existing,
  }) async {
    final versions = await db.select(db.lifeVersions).get();
    final quests = await db.select(db.goals).get();
    if (!context.mounted) return;

    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final cityCtrl = TextEditingController(text: existing?.cityRegion ?? '');
    final stateCtrl = TextEditingController(text: existing?.stateRegion ?? '');
    final countryCtrl = TextEditingController(text: existing?.country ?? '');
    final customLabelCtrl = TextEditingController(text: existing?.customLabel ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    final driveCtrl = TextEditingController(text: existing?.driveUrl ?? '');

    final selectedContactIds = _decodeIds(existing?.linkedContactIdsJson ?? '[]').toSet();
    final selectedVersionIds = _decodeIds(existing?.linkedVersionIdsJson ?? '[]').toSet();
    final selectedQuestIds = _decodeIds(existing?.linkedQuestIdsJson ?? '[]').toSet();

    String placeType = existing != null &&
            _placeLabelOptions.any((o) => o.$1 == existing.placeType)
        ? existing.placeType
        : 'home';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Pin New Place' : 'Edit Saved Place',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Place Name (Home, Property, College...)',
                    border: OutlineInputBorder(),
                  ),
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
                const Text('Place Label',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final pt in _placeLabelOptions)
                      ChoiceChip(
                        label: Text(pt.$2),
                        selected: placeType == pt.$1,
                        onSelected: (_) => setSheet(() => placeType = pt.$1),
                      ),
                  ],
                ),
                if (placeType == 'custom') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: customLabelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Custom Label',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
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
                const SizedBox(height: 8),
                const Text('Link People',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final c in contacts.take(18))
                      FilterChip(
                        label: Text(c.fullName, style: const TextStyle(fontSize: 11)),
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
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final v in versions.where((x) => x.status != 'future'))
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
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final qst in quests.take(16))
                        FilterChip(
                          label: Text(qst.name, style: const TextStyle(fontSize: 11)),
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
                    final fullAddr = [
                      cityCtrl.text.trim(),
                      stateCtrl.text.trim(),
                      countryCtrl.text.trim(),
                    ].where((s) => s.isNotEmpty).join(', ');
                    if (existing == null) {
                      await db.into(db.places).insert(
                            PlacesCompanion.insert(
                              id: const Uuid().v4(),
                              name: nameCtrl.text.trim(),
                              placeType: Value(placeType),
                              customLabel: Value(placeType == 'custom' ? customLabelCtrl.text.trim() : ''),
                              latitude: Value(point.latitude),
                              longitude: Value(point.longitude),
                              address: Value(fullAddr),
                              cityRegion: Value(cityCtrl.text.trim()),
                              stateRegion: Value(stateCtrl.text.trim()),
                              country: Value(countryCtrl.text.trim()),
                              driveUrl: Value(driveCtrl.text.trim()),
                              linkedContactIdsJson:
                                  Value(jsonEncode(selectedContactIds.toList())),
                              linkedVersionIdsJson:
                                  Value(jsonEncode(selectedVersionIds.toList())),
                              linkedQuestIdsJson:
                                  Value(jsonEncode(selectedQuestIds.toList())),
                              notes: Value(notesCtrl.text.trim()),
                              createdAt: now,
                              updatedAt: Value(now),
                            ),
                          );
                    } else {
                      await (db.update(db.places)..where((p) => p.id.equals(existing.id))).write(
                        PlacesCompanion(
                          name: Value(nameCtrl.text.trim()),
                          placeType: Value(placeType),
                          customLabel: Value(placeType == 'custom' ? customLabelCtrl.text.trim() : ''),
                          address: Value(fullAddr),
                          cityRegion: Value(cityCtrl.text.trim()),
                          stateRegion: Value(stateCtrl.text.trim()),
                          country: Value(countryCtrl.text.trim()),
                          driveUrl: Value(driveCtrl.text.trim()),
                          linkedContactIdsJson:
                              Value(jsonEncode(selectedContactIds.toList())),
                          linkedVersionIdsJson:
                              Value(jsonEncode(selectedVersionIds.toList())),
                          linkedQuestIdsJson:
                              Value(jsonEncode(selectedQuestIds.toList())),
                          notes: Value(notesCtrl.text.trim()),
                          updatedAt: Value(now),
                        ),
                      );
                    }
                    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(existing == null ? 'Save Place' : 'Update Place'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

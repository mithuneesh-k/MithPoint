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

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
      _regionQuery = widget.initialQuery!.trim();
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
        'https://nominatim.openstreetmap.org/search?format=json&limit=3&q=${Uri.encodeComponent(trimmed)}',
      );
      final res = await http.get(uri, headers: {'User-Agent': 'MithPoint/4.0'});
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        if (list.isNotEmpty) {
          final first = list.first as Map<String, dynamic>;
          final lat = double.tryParse(first['lat'].toString());
          final lon = double.tryParse(first['lon'].toString());
          if (lat != null && lon != null) {
            final target = LatLng(lat, lon);
            _mapCtrl.move(target, 11);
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
                      hintText: 'Search city, state (e.g. Erode, UP)...',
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
                                  child: const Icon(
                                    Icons.location_on,
                                    color: Color(0xFF2563EB),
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
                                size: 24,
                              ),
                            ),
                          );
                        }

                        final matchedPeople = contacts.where((c) {
                          if (_selectedPlace != null) {
                            final linked = _selectedPlace!.linkedContactIdsJson;
                            if (linked.contains(c.id)) return true;
                          }
                          if (_regionQuery.isEmpty) return false;
                          final q = _regionQuery.toLowerCase();
                          return c.hometown.toLowerCase().contains(q) ||
                              c.addressesJson.toLowerCase().contains(q);
                        }).toList();

                        return Column(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Stack(
                                children: [
                                  FlutterMap(
                                    mapController: _mapCtrl,
                                    options: MapOptions(
                                      initialCenter: const LatLng(20.5937, 78.9629),
                                      initialZoom: 4,
                                      onTap: (_, latLng) {
                                        setState(() {
                                          _selectedPoint = latLng;
                                          _selectedPlace = null;
                                        });
                                        _openAddPlaceSheet(context, db, latLng, contacts);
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
                                  Positioned(
                                    top: 10,
                                    right: 10,
                                    child: FloatingActionButton.small(
                                      heroTag: 'map_gps_pin',
                                      onPressed: () {
                                        if (_selectedPoint != null) {
                                          _mapCtrl.move(_selectedPoint!, 12);
                                        }
                                      },
                                      child: const Icon(Icons.my_location, size: 18),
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
                                            child: Text(
                                              _selectedPlace?.name ??
                                                  (_regionQuery.isNotEmpty
                                                      ? _regionQuery
                                                      : 'Pinned (${_selectedPoint!.latitude.toStringAsFixed(3)}, ${_selectedPoint!.longitude.toStringAsFixed(3)})'),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                          TextButton.icon(
                                            onPressed: () => _openGoogleMaps(
                                              _selectedPoint!.latitude,
                                              _selectedPoint!.longitude,
                                            ),
                                            icon: const Icon(LucideIcons.external_link, size: 14),
                                            label: const Text('Google Maps'),
                                          ),
                                        ],
                                      ),
                                    Text(
                                      'People in this region (${matchedPeople.length})',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    if (matchedPeople.isEmpty)
                                      Text(
                                        'Search a city/state (e.g. Erode) or tap a saved place to see connected people.',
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
                                            c.hometown.isNotEmpty ? c.hometown : 'Address match',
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

  void _openAddPlaceSheet(
    BuildContext context,
    AppDatabase db,
    LatLng point,
    List<Contact> contacts,
  ) {
    final nameCtrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final driveCtrl = TextEditingController();
    final selectedContactIds = <String>{};
    String placeType = 'landmark';

    showModalBottomSheet(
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
                const Text(
                  'Pin New Place',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Place Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: cityCtrl,
                  decoration: const InputDecoration(
                    labelText: 'City / State (e.g. Erode, Tamil Nadu)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final pt in ['home', 'hometown', 'travel', 'favorite', 'landmark'])
                      ChoiceChip(
                        label: Text(pt),
                        selected: placeType == pt,
                        onSelected: (_) => setSheet(() => placeType = pt),
                      ),
                  ],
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
                const SizedBox(height: 8),
                const Text('Link People',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final c in contacts.take(16))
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
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    final now = DateTime.now().toUtc();
                    await db.into(db.places).insert(
                          PlacesCompanion.insert(
                            id: const Uuid().v4(),
                            name: nameCtrl.text.trim(),
                            placeType: Value(placeType),
                            latitude: Value(point.latitude),
                            longitude: Value(point.longitude),
                            cityRegion: Value(cityCtrl.text.trim()),
                            driveUrl: Value(driveCtrl.text.trim()),
                            linkedContactIdsJson:
                                Value(jsonEncode(selectedContactIds.toList())),
                            notes: Value(notesCtrl.text.trim()),
                            createdAt: now,
                            updatedAt: Value(now),
                          ),
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Place'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

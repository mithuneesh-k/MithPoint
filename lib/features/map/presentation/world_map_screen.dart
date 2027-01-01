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

  String _filterKind = 'all'; // all, place, travel, happiness
  String _regionQuery = '';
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
  String _pickLabel = 'Home';
  String _pickIcon = 'house';
  String _pickColorHex = '#2563EB';
  String _pickCity = '';
  String _pickState = '';
  String _pickCountry = '';
  bool _savingPick = false;

  static const _placeLabelOptions = <(String, String, String, String)>[
    ('home', 'Home', 'house', '#2563EB'),
    ('hometown', 'Hometown', 'map_pinned', '#0EA5E9'),
    ('office', 'Office', 'building', '#14B8A6'),
    ('college', 'College', 'graduation_cap', '#8B5CF6'),
    ('property', 'Property', 'briefcase', '#0284C7'),
    ('hangout', 'Hangout Spot', 'coffee', '#F97316'),
    ('trip_spot', 'Trip Spot', 'plane', '#F59E0B'),
    ('happy', 'Happy Place', 'heart', '#EF4444'),
    ('custom', 'Custom', 'star', '#EC4899'),
  ];

  String _defaultIconForType(String placeType) {
    for (final opt in _placeLabelOptions) {
      if (opt.$1 == placeType) return opt.$3;
    }
    return 'map_pin';
  }

  String _defaultColorHexForType(String placeType) {
    for (final opt in _placeLabelOptions) {
      if (opt.$1 == placeType) return opt.$4;
    }
    return '#6366F1';
  }

  String _placeIconName(Place p) {
    if (p.iconName.trim().isNotEmpty) return p.iconName.trim();
    return _defaultIconForType(p.placeType);
  }

  Color _placeColor(Place p, Color fallback) {
    if (p.colorHex.trim().isNotEmpty) {
      return CategoryIcons.parseHex(p.colorHex, fallback);
    }
    return CategoryIcons.parseHex(_defaultColorHexForType(p.placeType), fallback);
  }

  bool get _isPickerMode =>
      widget.pickForContactId != null || widget.pickForContactName != null;

  String _badgeLabel(Place p) {
    if (p.placeType == 'custom' && p.customLabel.trim().isNotEmpty) {
      return p.customLabel.trim();
    }
    for (final opt in _placeLabelOptions) {
      if (opt.$1 == p.placeType) return opt.$2;
    }
    return 'Place';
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
      _pickNameCtrl.text = who.isNotEmpty ? "$who's Home" : 'Pinned Location';
    }
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
      _regionQuery = widget.initialQuery!.trim();
      Future.microtask(() => _searchNominatim(widget.initialQuery!, autoSelectFirst: true));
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

    // No saved house & no cached prefs -> silently fetch current device GPS to center near home
    final snap = await LocationWeatherService.instance
        .fetchCurrentLocationAndWeather(includeWeather: false);
    if (!mounted || snap?.latitude == null || snap?.longitude == null) return;
    final pt = LatLng(snap!.latitude!, snap.longitude!);
    await prefs.setHomeCoordinates(pt.latitude, pt.longitude, label: snap.locationName);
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

  Future<void> _locateCurrentGps({bool pinHome = false}) async {
    setState(() => _locating = true);
    try {
      final snap = await LocationWeatherService.instance
          .fetchCurrentLocationAndWeather(includeWeather: false);
      if (!mounted) return;
      if (snap?.latitude == null || snap?.longitude == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not read GPS location. Ensure Location permission is enabled.'),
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

      if (pinHome) {
        final db = ref.read(appDatabaseProvider);
        final now = DateTime.now().toUtc();
        await db.into(db.places).insert(
              PlacesCompanion.insert(
                id: const Uuid().v4(),
                name: 'My House',
                placeType: const Value('home'),
                iconName: const Value('house'),
                colorHex: const Value('#2563EB'),
                latitude: Value(pt.latitude),
                longitude: Value(pt.longitude),
                cityRegion: Value(snap.locationName),
                address: Value(snap.locationName),
                createdAt: now,
                updatedAt: Value(now),
              ),
            );
        await ref
            .read(preferencesServiceProvider)
            .setHomeCoordinates(pt.latitude, pt.longitude, label: 'My House');
        ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('My House saved as your default Map location.')),
          );
        }
      } else if (_isPickerMode) {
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
    final city = (addr['city'] ?? addr['town'] ?? addr['village'] ?? addr['suburb'] ?? '')
        .toString();
    final state = (addr['state'] ?? '').toString();
    final country = (addr['country'] ?? '').toString();
    final displayFirst = (r['display_name']?.toString() ?? '').split(',').first.trim();

    _didInitialFocus = true;
    setState(() {
      _selectedPoint = target;
      _selectedPlace = null;
      _selectedTravelLabel = null;
      _searchResults = const [];
      _currentZoom = 16.0;
      if (_isPickerMode) {
        if (displayFirst.isNotEmpty) _pickNameCtrl.text = displayFirst;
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
          _pickCity = (addr['city'] ?? addr['town'] ?? addr['village'] ?? addr['suburb'] ?? '')
              .toString();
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

  Future<void> _focusHome(List<Place> places) async {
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
      _didInitialFocus = true;
      setState(() {
        _selectedPlace = home;
        _selectedPoint = pt;
        _selectedTravelLabel = null;
        _currentZoom = 16.5;
      });
      _mapController.move(pt, 16.5);
      return;
    }

    final prefs = ref.read(preferencesServiceProvider);
    if (prefs.homeLat != null && prefs.homeLng != null) {
      final pt = LatLng(prefs.homeLat!, prefs.homeLng!);
      _didInitialFocus = true;
      setState(() {
        _selectedPoint = pt;
        _selectedPlace = null;
        _currentZoom = 16.0;
      });
      _mapController.move(pt, 16.0);
      return;
    }

    await _locateCurrentGps();
  }

  Future<void> _confirmContactPick() async {
    final pt = _selectedPoint;
    if (pt == null) return;
    setState(() => _savingPick = true);
    try {
      final finalName = _pickNameCtrl.text.trim().isNotEmpty
          ? _pickNameCtrl.text.trim()
          : (_pickCity.isNotEmpty ? _pickCity : '$_pickLabel Pin');
      final fullAddr = [_pickCity, _pickState, _pickCountry]
          .where((s) => s.trim().isNotEmpty)
          .join(', ');

      if (widget.pickForContactId != null && widget.pickForContactId!.trim().isNotEmpty) {
        final db = ref.read(appDatabaseProvider);
        final now = DateTime.now().toUtc();
        final pType = switch (_pickLabel.toLowerCase()) {
          'home' => 'home',
          'hometown' => 'hometown',
          'office' => 'office',
          'college' => 'college',
          'property' => 'property',
          _ => 'custom',
        };
        await db.into(db.places).insert(
              PlacesCompanion.insert(
                id: const Uuid().v4(),
                name: finalName,
                placeType: Value(pType),
                customLabel: Value(pType == 'custom' ? _pickLabel : ''),
                iconName: Value(_pickIcon),
                colorHex: Value(_pickColorHex),
                latitude: Value(pt.latitude),
                longitude: Value(pt.longitude),
                address: Value(fullAddr),
                cityRegion: Value(_pickCity),
                stateRegion: Value(_pickState),
                country: Value(_pickCountry),
                linkedContactIdsJson: Value(jsonEncode([widget.pickForContactId!])),
                notes: Value('$_pickLabel pin for ${widget.pickForContactName ?? "Contact"}'),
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
          'city': _pickCity,
          'state': _pickState,
          'country': _pickCountry,
          'label': _pickLabel,
          'icon': _pickIcon,
          'color': _pickColorHex,
        });
      }
    } finally {
      if (mounted) setState(() => _savingPick = false);
    }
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
            : 'World Map'),
        actions: [
          IconButton(
            tooltip: _satelliteMode ? 'Switch to Street Map' : 'Switch to Satellite',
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
          final hasDedicatedHome = places.any(
            (p) => p.placeType == 'home' && p.latitude != null && p.longitude != null,
          );
          final homePlace = places
              .where((p) =>
                  (p.placeType == 'home' || p.name.toLowerCase().contains('house')) &&
                  p.latitude != null &&
                  p.longitude != null)
              .firstOrNull;

          if (!_didInitialFocus && homePlace != null) {
            _didInitialFocus = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final homePt = LatLng(homePlace.latitude!, homePlace.longitude!);
              ref
                  .read(preferencesServiceProvider)
                  .setHomeCoordinates(homePt.latitude, homePt.longitude, label: homePlace.name);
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
                    if (rq.isEmpty) return true;
                    return '${p.name} ${p.cityRegion} ${p.stateRegion} ${p.country} ${p.placeType}'
                        .toLowerCase()
                        .contains(rq);
                  }).toList();

                  final markers = <Marker>[];
                  if (_filterKind == 'all' || _filterKind == 'place') {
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
                                border: Border.all(color: Colors.white, width: 2.2),
                                boxShadow: const [
                                  BoxShadow(color: Colors.black38, blurRadius: 5),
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
                                border: Border.all(color: Colors.white, width: 2),
                                boxShadow: const [
                                  BoxShadow(color: Colors.black26, blurRadius: 4),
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
                            color: const Color(0xFF06B6D4).withValues(alpha: 0.25),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF06B6D4), width: 2),
                            boxShadow: const [
                              BoxShadow(color: Color(0x9906B6D4), blurRadius: 10),
                            ],
                          ),
                          child: Center(
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0891B2),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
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

                  return Stack(
                    children: [
                      // Full-Screen Interactive Satellite / Street Map
                      Positioned.fill(
                        child: FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: _selectedPoint ?? _initialCenterFromPrefs(),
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
                                _openPlaceSheet(context, db, latLng, contacts);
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
                                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName: 'com.mithos.mithpoint',
                              ),
                            MarkerLayer(markers: markers),
                          ],
                        ),
                      ),

                      // Floating Top Search Bar + Filters + Pin House Prompt
                      Positioned(
                        top: 10,
                        left: 12,
                        right: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Material(
                              elevation: 6,
                              shadowColor: Colors.black26,
                              borderRadius: BorderRadius.circular(18),
                              color: cs.surface.withValues(alpha: 0.95),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _searchCtrl,
                                            decoration: const InputDecoration(
                                              isDense: true,
                                              border: InputBorder.none,
                                              hintText: 'Search house, street, city...',
                                              prefixIcon: Icon(LucideIcons.search, size: 17),
                                            ),
                                            onSubmitted: (q) => _searchNominatim(q, autoSelectFirst: true),
                                          ),
                                        ),
                                        FilledButton.tonal(
                                          onPressed: _searching
                                              ? null
                                              : () => _searchNominatim(_searchCtrl.text, autoSelectFirst: true),
                                          style: FilledButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 12),
                                          ),
                                          child: Text(_searching ? '...' : 'Go'),
                                        ),
                                      ],
                                    ),
                                    if (!_isPickerMode)
                                      SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: [
                                            for (final f in const [
                                              ('all', 'All'),
                                              ('place', 'Places'),
                                              ('travel', 'Travels'),
                                              ('happiness', 'Happy Places'),
                                            ])
                                              Padding(
                                                padding: const EdgeInsets.only(right: 6, top: 4),
                                                child: ChoiceChip(
                                                  label: Text(f.$2, style: const TextStyle(fontSize: 11)),
                                                  selected: _filterKind == f.$1,
                                                  visualDensity: VisualDensity.compact,
                                                  onSelected: (_) => setState(() => _filterKind = f.$1),
                                                ),
                                              ),
                                            if (!hasDedicatedHome)
                                              Padding(
                                                padding: const EdgeInsets.only(top: 4),
                                                child: ActionChip(
                                                  avatar: const Icon(LucideIcons.house, size: 13),
                                                  label: const Text('Pin My House (GPS)',
                                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                                  visualDensity: VisualDensity.compact,
                                                  onPressed: _locating
                                                      ? null
                                                      : () => _locateCurrentGps(pinHome: true),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            if (_searchResults.isNotEmpty)
                              Container(
                                margin: const EdgeInsets.only(top: 6),
                                constraints: const BoxConstraints(maxHeight: 190),
                                decoration: BoxDecoration(
                                  color: cs.surface.withValues(alpha: 0.97),
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: _searchResults.length,
                                  separatorBuilder: (_, __) => const Divider(height: 1),
                                  itemBuilder: (_, idx) {
                                    final r = _searchResults[idx];
                                    return ListTile(
                                      dense: true,
                                      leading: const Icon(LucideIcons.map_pin, size: 16),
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

                      // Right Floating Control Column (Focus Home / Zoom / Pin)
                      Positioned(
                        right: 12,
                        top: _isPickerMode ? 96 : 138,
                        child: Column(
                          children: [
                            _MapFloatButton(
                              icon: LucideIcons.house,
                              tooltip: 'Focus My House',
                              onPressed: () => _focusHome(places),
                            ),
                            const SizedBox(height: 8),
                            _MapFloatButton(
                              icon: LucideIcons.plus,
                              tooltip: 'Zoom In',
                              onPressed: () {
                                final next = (_currentZoom + 1.2).clamp(2.0, 18.5);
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
                                final next = (_currentZoom - 1.2).clamp(2.0, 18.5);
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
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Docked Contact Location Picker Card OR Interactive Draggable Drawer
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
                                      Icon(LucideIcons.map_pin, size: 17, color: cs.primary),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          _selectedPoint != null
                                              ? 'Pin: ${_selectedPoint!.latitude.toStringAsFixed(5)}, ${_selectedPoint!.longitude.toStringAsFixed(5)}'
                                              : 'Tap anywhere on the map or search above',
                                          style: const TextStyle(
                                              fontSize: 12.5, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        for (final opt in const [
                                          ('Home', 'house', '#2563EB'),
                                          ('Hometown', 'map_pinned', '#0EA5E9'),
                                          ('Office', 'building', '#14B8A6'),
                                          ('College', 'graduation_cap', '#8B5CF6'),
                                          ('Property', 'briefcase', '#0284C7'),
                                          ('Other', 'star', '#EC4899'),
                                        ])
                                          Padding(
                                            padding: const EdgeInsets.only(right: 6),
                                            child: ChoiceChip(
                                              label: Text(opt.$1, style: const TextStyle(fontSize: 11)),
                                              selected: _pickLabel == opt.$1,
                                              visualDensity: VisualDensity.compact,
                                              onSelected: (_) => setState(() {
                                                _pickLabel = opt.$1;
                                                _pickIcon = opt.$2;
                                                _pickColorHex = opt.$3;
                                              }),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  IconAndColorSelectorRow(
                                    iconName: _pickIcon,
                                    colorHex: _pickColorHex,
                                    onIconChanged: (ic) => setState(() => _pickIcon = ic),
                                    onColorChanged: (hex) => setState(() => _pickColorHex = hex),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _pickNameCtrl,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: 'Location Name',
                                      hintText: [_pickCity, _pickState, _pickCountry]
                                          .where((s) => s.isNotEmpty)
                                          .join(', '),
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  FilledButton.icon(
                                    onPressed: (_selectedPoint == null || _savingPick)
                                        ? null
                                        : _confirmContactPick,
                                    icon: const Icon(LucideIcons.check, size: 17),
                                    label: Text(_savingPick ? 'Saving...' : 'Save & Link Location'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        DraggableScrollableSheet(
                          initialChildSize: 0.25,
                          minChildSize: 0.12,
                          maxChildSize: 0.84,
                          builder: (context, scrollCtrl) {
                            return Material(
                              elevation: 12,
                              borderRadius:
                                  const BorderRadius.vertical(top: Radius.circular(24)),
                              color: cs.surface,
                              child: ListView(
                                controller: scrollCtrl,
                                padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                                children: [
                                  Center(
                                    child: Container(
                                      width: 40,
                                      height: 4,
                                      margin: const EdgeInsets.only(bottom: 10),
                                      decoration: BoxDecoration(
                                        color: cs.outlineVariant,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                  if (_selectedPoint != null)
                                    Card(
                                      elevation: 0,
                                      color: cs.primaryContainer.withValues(alpha: 0.35),
                                      child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(LucideIcons.map_pin,
                                                    size: 16, color: cs.primary),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    _selectedPlace?.name ??
                                                        _selectedTravelLabel ??
                                                        'Pinned (${_selectedPoint!.latitude.toStringAsFixed(4)}, ${_selectedPoint!.longitude.toStringAsFixed(4)})',
                                                    style: const TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 13.5),
                                                  ),
                                                ),
                                                if (_selectedPlace != null)
                                                  IconButton(
                                                    icon: const Icon(LucideIcons.pencil, size: 15),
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
                                                      existing: _selectedPlace,
                                                    ),
                                                  ),
                                                IconButton(
                                                  tooltip: 'Google Maps',
                                                  icon: const Icon(LucideIcons.external_link,
                                                      size: 15),
                                                  onPressed: () => _openInGoogleMaps(
                                                    _selectedPoint!.latitude,
                                                    _selectedPoint!.longitude,
                                                  ),
                                                ),
                                                FilledButton.tonal(
                                                  onPressed: () => _openPlaceSheet(
                                                    context,
                                                    db,
                                                    _selectedPoint!,
                                                    contacts,
                                                  ),
                                                  child: const Text('Pin Here'),
                                                ),
                                              ],
                                            ),
                                            if (_selectedPlace != null) ...[
                                              Text(
                                                '${_badgeLabel(_selectedPlace!)} • ${_locationLine(_selectedPlace!)}',
                                                style: TextStyle(
                                                    fontSize: 11.5, color: cs.onSurfaceVariant),
                                              ),
                                              if (_selectedPlace!.notes.isNotEmpty)
                                                Padding(
                                                  padding: const EdgeInsets.only(top: 4),
                                                  child: Text(_selectedPlace!.notes,
                                                      style: const TextStyle(fontSize: 11.5)),
                                                ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Text(
                                        'Saved Places (${filteredPlaces.length}) & Trips (${trips.where((t) => t.latitude != null).length})',
                                        style: const TextStyle(
                                            fontSize: 13, fontWeight: FontWeight.w800),
                                      ),
                                      const Spacer(),
                                      Text(
                                        'Long-press map to pin',
                                        style: TextStyle(
                                            fontSize: 10.5, color: cs.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  for (final p in filteredPlaces)
                                    Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        leading: CircleAvatar(
                                          radius: 18,
                                          backgroundColor: _placeColor(p, cs.primary),
                                          child: Icon(
                                            CategoryIcons.forName(_placeIconName(p)),
                                            color: Colors.white,
                                            size: 17,
                                          ),
                                        ),
                                        title: Text(
                                          '${p.name} (${_badgeLabel(p)})',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700, fontSize: 13.5),
                                        ),
                                        subtitle: Text(
                                          _locationLine(p).isEmpty
                                              ? (p.latitude != null
                                                  ? '${p.latitude!.toStringAsFixed(4)}, ${p.longitude!.toStringAsFixed(4)}'
                                                  : 'No coordinates')
                                              : _locationLine(p),
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        trailing: const Icon(LucideIcons.chevron_right, size: 16),
                                        onTap: () {
                                          if (p.latitude != null && p.longitude != null) {
                                            final pt = LatLng(p.latitude!, p.longitude!);
                                            setState(() {
                                              _selectedPlace = p;
                                              _selectedPoint = pt;
                                              _selectedTravelLabel = null;
                                              _currentZoom = 16.0;
                                            });
                                            _mapController.move(pt, 16.0);
                                          }
                                        },
                                      ),
                                    ),
                                  if (filteredPlaces.isEmpty && trips.isEmpty)
                                    const Padding(
                                      padding: EdgeInsets.all(16),
                                      child: Text(
                                        'Tap any spot on the satellite map to drop a pin or search a city above.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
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
    String iconName = existing != null && existing.iconName.trim().isNotEmpty
        ? existing.iconName.trim()
        : _defaultIconForType(placeType);
    String colorHex = existing != null && existing.colorHex.trim().isNotEmpty
        ? existing.colorHex.trim()
        : _defaultColorHexForType(placeType);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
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
                        avatar: Icon(CategoryIcons.forName(pt.$3), size: 14),
                        label: Text(pt.$2),
                        selected: placeType == pt.$1,
                        onSelected: (_) => setSheet(() {
                          placeType = pt.$1;
                          iconName = pt.$3;
                          colorHex = pt.$4;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Pin Icon & Colour',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                IconAndColorSelectorRow(
                  iconName: iconName,
                  colorHex: colorHex,
                  onIconChanged: (ic) => setSheet(() => iconName = ic),
                  onColorChanged: (hex) => setSheet(() => colorHex = hex),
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
                              customLabel: Value(
                                  placeType == 'custom' ? customLabelCtrl.text.trim() : ''),
                              iconName: Value(iconName),
                              colorHex: Value(colorHex),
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
                      await (db.update(db.places)..where((p) => p.id.equals(existing.id)))
                          .write(
                        PlacesCompanion(
                          name: Value(nameCtrl.text.trim()),
                          placeType: Value(placeType),
                          customLabel: Value(
                              placeType == 'custom' ? customLabelCtrl.text.trim() : ''),
                          iconName: Value(iconName),
                          colorHex: Value(colorHex),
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
                    if (placeType == 'home') {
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
      color: highlight ? cs.primary : cs.surface.withValues(alpha: 0.95),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 19, color: highlight ? cs.onPrimary : cs.onSurface),
        onPressed: onPressed,
      ),
    );
  }
}

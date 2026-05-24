// radar/map_radar_screen.dart
// Flight radar overlaid on a real OpenStreetMap tile map.
// Uses flutter_map (no API key required for OSM tiles).
//
// Aircraft positions are placed as Flutter widgets over the map using
// flutter_map's MarkerLayer, so they stay locked to geographic coordinates
// as you pan or zoom.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../models/aircraft.dart';
import '../models/radar_settings.dart';
import '../models/theme.dart';
import '../providers/radar_view_model.dart';

class MapRadarScreen extends StatefulWidget {
  const MapRadarScreen({super.key});

  @override
  State<MapRadarScreen> createState() => _MapRadarScreenState();
}

class _MapRadarScreenState extends State<MapRadarScreen> {
  late MapController _mapController;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    final vm       = context.watch<RadarViewModel>();
    final colours  = settings.colours;

    // Nominal zoom level from range — larger range = more zoomed out
    final zoom = _rangeToZoom(settings.rangeNm);

    return Scaffold(
      backgroundColor: colours.background,
      body: Stack(
        children: [
          // =========================================================
          // Real tile map
          // =========================================================
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: LatLng(settings.centerLat, settings.centerLon),
              initialZoom: zoom,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.pinchZoom |
                       InteractiveFlag.drag |
                       InteractiveFlag.scrollWheelZoom,
              ),
              onTap: (_, __) => vm.selectAircraft(null),
            ),
            children: [
              // OSM tile layer — no API key required
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.xchangeuk.flight_radar_widget',
                // Dark-style tiles that work better with coloured blips
                // Falls back to standard OSM if custom tile server unavailable
                tileProvider: NetworkTileProvider(),
              ),

              // Range ring overlay
              if (settings.showRangeRings)
                CircleLayer(
                  circles: _buildRangeRings(settings, colours),
                ),

              // Aircraft trail polylines
              if (settings.showTrails)
                PolylineLayer(
                  polylines: _buildTrails(vm.aircraft, colours),
                ),

              // Aircraft markers
              MarkerLayer(
                markers: _buildMarkers(
                  vm.aircraft, settings, colours, vm.selectedIcao,
                  (icao) => vm.selectAircraft(icao),
                ),
              ),

              // Centre crosshair
              MarkerLayer(
                markers: [
                  Marker(
                    point: LatLng(settings.centerLat, settings.centerLon),
                    width: 16,
                    height: 16,
                    child: Icon(Icons.add, color: colours.sweep.withOpacity(0.6), size: 16),
                  ),
                ],
              ),
            ],
          ),

          // =========================================================
          // Selected aircraft detail panel
          // =========================================================
          if (vm.selectedAircraft != null)
            Positioned(
              bottom: 24,
              right: 12,
              child: _DetailCard(
                aircraft: vm.selectedAircraft!,
                colours:  colours,
                onClose:  () => vm.selectAircraft(null),
              ),
            ),

          // =========================================================
          // Top bar — back button + status
          // =========================================================
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Row(
              children: [
                _MapButton(
                  icon: Icons.radar,
                  label: 'Radar view',
                  colours: colours,
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 8),
                _MapButton(
                  icon: Icons.my_location,
                  label: 'Re-centre',
                  colours: colours,
                  onTap: () => _mapController.move(
                    LatLng(settings.centerLat, settings.centerLon),
                    zoom,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colours.background.withOpacity(0.85),
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: colours.grid.withOpacity(0.4), width: 0.5),
                  ),
                  child: Text(
                    '${vm.aircraft.length} AC  ·  ${settings.rangeNm.toStringAsFixed(0)} nm',
                    style: TextStyle(
                      color: colours.label,
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Loading indicator
          if (vm.loading)
            const Positioned(
              top: 8, right: 8,
              child: SizedBox(
                width: 14, height: 14,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            ),
        ],
      ),
    );
  }

  // =========================================================
  // Map layer builders
  // =========================================================

  List<CircleMarker> _buildRangeRings(RadarSettings settings, ThemeColours colours) {
    final centre = LatLng(settings.centerLat, settings.centerLon);
    final n = settings.numberOfRings;
    return List.generate(n, (i) {
      final nm = settings.rangeNm * (i + 1) / n;
      return CircleMarker(
        point: centre,
        radius: _nmToMetres(nm),
        useRadiusInMeter: true,
        color: Colors.transparent,
        borderColor: colours.ring.withOpacity(0.5),
        borderStrokeWidth: 0.8,
      );
    });
  }

  List<Polyline> _buildTrails(List<Aircraft> aircraft, ThemeColours colours) {
    final polylines = <Polyline>[];
    for (final a in aircraft) {
      if (a.trail.length < 2) continue;
      // Trail points are stored as radar-disc coords — convert back to geo
      // using the centre and range
      // Actually they're stored as (radarX, radarY) fractions of rangeNm,
      // so we can't recover lat/lon without the centre. Skip trail on map view
      // unless we store raw lat/lon in trail (future improvement).
    }
    return polylines;
  }

  List<Marker> _buildMarkers(
    List<Aircraft> aircraft,
    RadarSettings settings,
    ThemeColours colours,
    String? selectedId,
    void Function(String?) onSelect,
  ) {
    return aircraft.map((a) {
      // radarX = raw lon, radarY = raw lat (stored by OpenSky parser before projection)
      // After projection radarX/Y are disc coords, not geographic.
      // We need the geographic position. Since radarX/Y are disc coords at this point,
      // reconstruct from distanceNm and bearingDeg which are stored correctly.
      final pos = _geoFromBearingDistance(
        settings.centerLat, settings.centerLon,
        a.bearingDeg, a.distanceNm,
      );

      final selected = a.icao24 == selectedId;

      return Marker(
        point: pos,
        width: selected ? 80 : 60,
        height: selected ? 48 : 32,
        child: GestureDetector(
          onTap: () => onSelect(selected ? null : a.icao24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Blip with heading indicator
              Transform.rotate(
                angle: (a.headingDeg ?? 0) * math.pi / 180,
                child: Icon(
                  Icons.navigation,
                  size: selected ? 18 : 14,
                  color: selected ? colours.targetHighlight : colours.target,
                ),
              ),
              // Label
              if (settings.labelMode != LabelMode.none)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                  decoration: BoxDecoration(
                    color: colours.background.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Text(
                    a.label(settings.labelMode),
                    style: TextStyle(
                      color: selected ? colours.targetHighlight : colours.label,
                      fontSize: 8,
                      fontFamily: 'monospace',
                      fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      );
    }).toList();
  }

  // =========================================================
  // Helpers
  // =========================================================

  /// Zoom level that shows approximately [rangeNm] in each direction.
  double _rangeToZoom(double rangeNm) {
    if (rangeNm <= 15)  return 11;
    if (rangeNm <= 30)  return 10;
    if (rangeNm <= 60)  return 9;
    if (rangeNm <= 120) return 8;
    if (rangeNm <= 250) return 7;
    return 6;
  }

  double _nmToMetres(double nm) => nm * 1852.0;

  /// Reconstruct a geographic position from centre + bearing + distance.
  LatLng _geoFromBearingDistance(
      double lat, double lon, double bearingDeg, double distanceNm) {
    const r = 6371000.0; // Earth radius metres
    final d = distanceNm * 1852.0;
    final brg = bearingDeg * math.pi / 180;
    final lat1 = lat * math.pi / 180;
    final lon1 = lon * math.pi / 180;

    final lat2 = math.asin(
      math.sin(lat1) * math.cos(d / r) +
      math.cos(lat1) * math.sin(d / r) * math.cos(brg),
    );
    final lon2 = lon1 + math.atan2(
      math.sin(brg) * math.sin(d / r) * math.cos(lat1),
      math.cos(d / r) - math.sin(lat1) * math.sin(lat2),
    );

    return LatLng(lat2 * 180 / math.pi, lon2 * 180 / math.pi);
  }
}

// =========================================================
// Widgets
// =========================================================

class _MapButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final ThemeColours colours;
  final VoidCallback onTap;

  const _MapButton({
    required this.icon,
    required this.label,
    required this.colours,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: colours.background.withOpacity(0.85),
          border: Border.all(color: colours.sweep.withOpacity(0.6), width: 0.8),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: colours.sweep),
            const SizedBox(width: 5),
            Text(label,
                style: TextStyle(
                    color: colours.sweep, fontSize: 10, fontFamily: 'monospace')),
          ],
        ),
      ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  final Aircraft aircraft;
  final ThemeColours colours;
  final VoidCallback onClose;

  const _DetailCard({
    required this.aircraft,
    required this.colours,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final c = colours;
    return Container(
      width: 200,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.background.withOpacity(0.93),
        border: Border.all(color: c.grid.withOpacity(0.7), width: 1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: DefaultTextStyle(
        style: TextStyle(color: c.label, fontSize: 11, fontFamily: 'monospace'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(aircraft.displayLabel,
                    style: TextStyle(color: c.target, fontSize: 14,
                        fontWeight: FontWeight.bold)),
                GestureDetector(
                    onTap: onClose,
                    child: Icon(Icons.close, size: 14, color: c.label)),
              ],
            ),
            if (aircraft.tailNumber != null) ...[
              const SizedBox(height: 3),
              Text(aircraft.tailNumber!,
                  style: TextStyle(color: c.grid, fontSize: 10)),
            ],
            const SizedBox(height: 6),
            _Row('Altitude', aircraft.altitudeLabel, c),
            _Row('Speed', aircraft.speedKts != null
                ? '${aircraft.speedKts!.toStringAsFixed(0)} kt' : '---', c),
            _Row('Heading', aircraft.headingDeg != null
                ? '${aircraft.headingDeg!.toStringAsFixed(0)}°' : '---', c),
            _Row('V/S', aircraft.verticalRateFpm != null
                ? '${aircraft.verticalRateFpm! > 0 ? "+" : ""}${aircraft.verticalRateFpm!.toStringAsFixed(0)} fpm'
                : '---', c),
            _Row('Distance', '${aircraft.distanceNm.toStringAsFixed(1)} nm', c),
            _Row('Bearing', '${aircraft.bearingDeg.toStringAsFixed(0)}°', c),
            if (aircraft.routeLabel != null) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: c.sweep.withOpacity(0.08),
                  border: Border.all(color: c.sweep.withOpacity(0.3), width: 0.5),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.flight_takeoff, size: 10, color: c.sweep),
                    const SizedBox(width: 5),
                    Text(aircraft.routeLabel!,
                        style: TextStyle(color: c.sweep, fontSize: 11,
                            fontFamily: 'monospace', fontWeight: FontWeight.bold,
                            letterSpacing: 1)),
                    const SizedBox(width: 5),
                    Icon(Icons.flight_land, size: 10, color: c.sweep),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final ThemeColours c;
  const _Row(this.label, this.value, this.c);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 1),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: c.grid, fontSize: 10)),
        Text(value,  style: TextStyle(color: c.label, fontSize: 10)),
      ],
    ),
  );
}

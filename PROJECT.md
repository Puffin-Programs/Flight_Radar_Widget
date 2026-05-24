# Flight Radar Widget
## A DIY Desktop Flight Radar — Learning Flutter While Tracking Planes Overhead

> *"I really wanted a Tiny Desk Radar. It wasn't going to happen. So I built my own."*
> — Puffin Programs

---

## Contents

1. [The Origin Story](#1-the-origin-story)
2. [What This Project Is — And Isn't](#2-what-this-project-is--and-isnt)
3. [Learning Resources](#3-learning-resources)
4. [Architecture Overview](#4-architecture-overview)
5. [Project Structure](#5-project-structure)
6. [Data Models](#6-data-models)
7. [Data Sources and APIs](#7-data-sources-and-apis)
8. [The Provider Layer](#8-the-provider-layer)
9. [State Management](#9-state-management)
10. [The Radar Display](#10-the-radar-display)
11. [The Map View](#11-the-map-view)
12. [Settings and Persistence](#12-settings-and-persistence)
13. [Debug Logging](#13-debug-logging)
14. [Cross-Platform Build Guide](#14-cross-platform-build-guide)
15. [Limitations and Known Issues](#15-limitations-and-known-issues)
16. [Licence](#16-licence)

---

## 1. The Origin Story

[Tiny Desk Radar](https://www.gadgies.co.uk/) by Tom Haczewski is a beautifully designed physical desktop gadget — a circular radar screen that sits on your desk and sweeps through the airspace above you, showing real aircraft passing overhead. It is exactly the sort of thing that makes you smile every time you glance at it.

Alas, acquiring one proved impossible. So the next best thing was a software equivalent: a desktop widget that mimics the same satisfying PPI (Plan Position Indicator) radar aesthetic, pulls real ADS-B flight data from the internet, and sits unobtrusively on the screen doing exactly what the physical device does.

This project is the result. It is written in Flutter and Dart, runs natively on macOS, Linux, and Windows, and uses a cascade of free public aviation APIs to show aircraft in a configurable radius around your location — complete with a rotating green sweep, callsign labels, route information, and a tap-to-inspect detail panel.

---

## 2. What This Project Is — And Isn't

**This is:**
- A learning project for Flutter and Dart developers
- A thought experiment in cross-platform desktop development
- A genuinely functional flight radar widget
- An exploration of public aviation data APIs
- Open source, free to use, modify, and extend

**This is not:**
- A replacement for [FlightRadar24](https://www.flightradar24.com), [FlightAware](https://www.flightaware.com), or similar professional services
- A safety-critical or operationally reliable tool
- A real-time flight tracker with guaranteed accuracy

Route information in particular has fundamental limitations that are explained in detail in [Section 15](#15-limitations-and-known-issues). The short version: origin and destination data is not transmitted by aircraft — it has to be inferred from secondary databases, and for low-cost carriers with rotating callsign suffixes it is often wrong. The application uses every freely available source to do the best it can, but "about as good as it gets" with non-subscription resources is the honest description.

That said, the core positional data — where an aircraft is, how high, how fast, which direction — is accurate and real-time, because that comes directly from ADS-B transponder broadcasts.

---

## 3. Learning Resources

The development of this project was influenced by the excellent **Flutter Masterclass** series by The Net Ninja at [netninja.dev](https://netninja.dev/p/flutter-masterclass). If you are new to Flutter and Dart, that course provides the foundation you need to understand the patterns used here — particularly:

- `StatefulWidget` and `StatelessWidget`
- `CustomPainter` for low-level canvas drawing
- The `provider` package for state management
- `ChangeNotifier` and `ChangeNotifierProvider`
- `Navigator` for screen routing
- Async/await and `Future` patterns

This project extends those fundamentals into real-world territory: network calls, platform-specific window management, persistent settings, animated graphics, and multi-source data integration.

**Recommended learning path:**
1. Complete the Net Ninja Flutter Masterclass
2. Read through this document before touching the code
3. Run the application in Mock data mode (no API keys needed)
4. Switch to OpenSky with a registered account
5. Explore the code file by file following the architecture described below

---

## 4. Architecture Overview

The application follows a clean layered architecture:

```
┌─────────────────────────────────────────────────────────┐
│                     Flutter UI Layer                     │
│                                                         │
│  RadarScreen          MapRadarScreen     SettingsPanel  │
│  (PPI sweep display)  (OSM tile map)     (configuration) │
│         │                   │                  │        │
│         └───────────────────┴──────────────────┘        │
│                             │                           │
│                    RadarViewModel                       │
│              (ChangeNotifier — state hub)               │
└─────────────────────────────┬───────────────────────────┘
                              │
┌─────────────────────────────▼───────────────────────────┐
│                   Provider Layer                         │
│                                                         │
│   OpenSkyClient    AirLabsClient    RouteEnrichment     │
│   (positions)      (positions +     (adsbdb / hexdb /   │
│                     routes)          OpenSky routes)    │
└─────────────────────────────┬───────────────────────────┘
                              │ HTTP
┌─────────────────────────────▼───────────────────────────┐
│                   External APIs                          │
│                                                         │
│  OpenSky Network   AirLabs          adsbdb.com          │
│  (ADS-B positions) (positions +     hexdb.io            │
│                     routes)         OpenSky routes      │
└─────────────────────────────────────────────────────────┘
```

### Key design principles

**Single source of truth.** `RadarSettings` is a `ChangeNotifier` that holds all user preferences. Any part of the UI that reads settings rebuilds automatically when they change. Any change saves immediately to `SharedPreferences`.

**Provider-agnostic view model.** `RadarViewModel` does not know or care whether data comes from OpenSky, AirLabs, or the mock generator. It calls the appropriate client based on `settings.dataProvider` and processes the results identically.

**Layered route enrichment.** Route data (origin/destination) is a separate concern from positional data. `RouteEnrichmentService` runs entirely in the background and populates the `Aircraft` objects asynchronously after the main position fetch completes.

**Separation of rendering from data.** `RadarPainter` is a pure `CustomPainter` — it receives a list of `Aircraft` objects and a sweep angle and draws them. It has no knowledge of HTTP, timers, or settings persistence.

---

## 5. Project Structure

```
flutter_app/
└── lib/
    ├── main.dart                    Entry point, window configuration
    │
    ├── models/
    │   ├── aircraft.dart            Aircraft data model + ICAO→IATA map
    │   ├── radar_settings.dart      All user settings + SharedPreferences persistence
    │   └── theme.dart               Radar colour theme definitions
    │
    ├── providers/
    │   ├── opensky_provider.dart    OpenSky Network REST client (OAuth2)
    │   ├── airlabs_provider.dart    AirLabs real-time flights client
    │   ├── route_enrichment.dart    Multi-source route lookup service
    │   ├── radar_view_model.dart    Central state hub (ChangeNotifier)
    │   └── location_service.dart   GPS/location abstraction (geolocator)
    │
    ├── radar/
    │   ├── radar_screen.dart        Main PPI radar screen + toolbar + detail panel
    │   ├── radar_painter.dart       CustomPainter — the actual radar drawing
    │   └── map_radar_screen.dart    OpenStreetMap tile view (flutter_map)
    │
    ├── settings/
    │   └── settings_panel.dart      Full settings UI overlay
    │
    └── utils/
        ├── logger.dart              Centralised debug logger (off by default)
        └── log_viewer.dart          In-app scrollable log viewer screen
```

**Total: ~4,980 lines of Dart across 15 files.**

---

## 6. Data Models

### Aircraft (`models/aircraft.dart`)

The central data object. Every aircraft visible on the radar is represented by an immutable `Aircraft` instance:

```dart
class Aircraft {
  final String icao24;           // Globally unique 24-bit hex address
  final String? callsign;        // ATC callsign e.g. "BAW123"
  final String? tailNumber;      // Registration e.g. "G-EUPH"
  final String? originAirport;   // IATA code e.g. "EDI"
  final String? destinationAirport; // IATA code e.g. "LHR"

  // Radar disc coordinates: x ∈ [-1,1], y ∈ [-1,1]
  // (0,0) = centre, positive-y = North
  final double radarX;
  final double radarY;

  final double distanceNm;       // Distance from radar centre
  final double bearingDeg;       // Bearing from radar centre (0 = North)

  final double? altitudeFt;
  final double? headingDeg;
  final double? speedKts;
  final double? verticalRateFpm;
  final bool onGround;
  final List<(double, double)> trail;  // Historical radar positions
  final String? routeSource;     // Which API provided route data
}
```

Note that `radarX` and `radarY` serve double duty. The OpenSky parser initially stores raw longitude and latitude in these fields (as a convenient temporary holding place). The `RadarViewModel._projectAll()` method then replaces them with the true radar-disc coordinates before the aircraft reaches the UI.

#### ICAO → IATA conversion

The file also contains the `icaoToIata()` function and a map of ~170 airports from EGPH/Edinburgh to VHHH/Hong Kong. This is the single authoritative conversion point used everywhere in the application:

```dart
String? icaoToIata(String? icao) {
  if (icao == null) return null;
  return _icaoIataMap[icao.trim().toUpperCase()] ?? icao;
}
```

If an airport is not in the map, the ICAO code is returned unchanged rather than returning null — the display always shows *something* meaningful.

### RadarSettings (`models/radar_settings.dart`)

A `ChangeNotifier` that holds every configurable value. Key design decision: every call to `update()` triggers an immediate `_save()` to `SharedPreferences`. There is no "Save" button — settings are applied and persisted the moment you change them.

```dart
class RadarSettings extends ChangeNotifier {
  // Geographic
  double centerLat, centerLon, rangeNm;

  // Display
  RadarTheme theme;
  LabelMode labelMode;
  bool showTrails, showRangeRings;

  // Data source
  DataProvider dataProvider;     // openSky | airLabs | mock
  String? openSkyClientId;
  String? openSkyClientSecret;
  String? airLabsApiKey;
  int refreshIntervalSecs;

  // Filters, debug logging, etc.
  ...

  static Future<RadarSettings> load() async { ... }  // restore from prefs
  void update({ ... }) { ...; _save(); notifyListeners(); }
}
```

The static `load()` method is `async` and is called in `main()` before `runApp()` — this guarantees that credentials and preferences are available before the first API call is made.

### ThemeColours (`models/theme.dart`)

Six radar colour palettes, each defining eight named colours:

| Palette | Background | Sweep | Target | Character |
|---|---|---|---|---|
| Classic Green | `#001408` | `#00ff88` | `#00ff44` | Traditional military radar |
| Modern Blue | `#000818` | `#3080ff` | `#60c0ff` | Contemporary ATC style |
| Amber | `#100800` | `#ffaa00` | `#ffcc44` | Vintage phosphor |
| Red Alert | `#100000` | `#ff2020` | `#ff6060` | High drama |
| White Phosphor | `#080808` | `#e0e0e0` | `#ffffff` | Modern monochrome |
| Monochrome | `#000000` | `#888888` | `#ffffff` | Minimal |

---

## 7. Data Sources and APIs

### 7.1 OpenSky Network (primary position source)

[opensky-network.org](https://opensky-network.org) is a non-profit academic ADS-B network that provides free access to live aircraft position data.

**Authentication:** Since March 2026, OpenSky uses OAuth2 client credentials flow. Basic authentication (username/password) is no longer accepted.

**Token acquisition:**
```
POST https://auth.opensky-network.org/auth/realms/opensky-network
     /protocol/openid-connect/token

Body (form-encoded):
  grant_type=client_credentials
  client_id=your-client-id
  client_secret=your-client-secret

Response:
  { "access_token": "eyJ...", "expires_in": 1800 }
```

Tokens are valid for 30 minutes. The application caches the token and proactively refreshes it 60 seconds before expiry.

**Position data:**
```
GET https://opensky-network.org/api/states/all
    ?lamin=55.1&lamax=56.8&lomin=-4.2&lomax=-1.9

Response: {
  "time": 1716550000,
  "states": [
    ["4ca8b2", "EIN35U ", "Ireland", ..., 55.6, -3.2, 9144, false, 220, 180, ...]
    ...
  ]
}
```

Each state vector is an array of 17 positional fields. The application extracts:

| Index | Field | Unit | Processing |
|---|---|---|---|
| 0 | icao24 | hex string | Identity |
| 1 | callsign | string | Trimmed |
| 5 | longitude | decimal degrees | Stored in `radarX` temporarily |
| 6 | latitude | decimal degrees | Stored in `radarY` temporarily |
| 7 | baro_altitude | metres | × 3.28084 → feet |
| 8 | on_ground | boolean | Direct |
| 9 | velocity | m/s | × 1.94384 → knots |
| 10 | true_track | degrees | Heading |
| 11 | vertical_rate | m/s | × 196.85 → ft/min |

**Rate limits:**
- Anonymous: 400 requests/day
- Authenticated (registered): 4,000 requests/day

**Recommendation:** Register a free account at opensky-network.org. All that's required is an email address. This increases your daily limit tenfold and reduces data latency from ~15 seconds to ~5 seconds.

### 7.2 AirLabs (alternative position source with route data)

[airlabs.co](https://airlabs.co) provides a real-time flights API with a significant advantage over OpenSky: departure and arrival airport IATA codes are included directly in the position response, eliminating the need for separate route lookups.

```
GET https://airlabs.co/api/v9/flights
    ?api_key=YOUR_KEY
    &bbox=55.1,-4.2,56.8,-1.9

Response: {
  "response": [
    {
      "hex": "4ca8b2",
      "flight_iata": "EIN35U",
      "reg_number": "EI-DVK",
      "dep_iata": "DUB",
      "arr_iata": "EDI",
      "lat": 55.6, "lng": -3.2,
      "alt": 9144,
      "speed": 408,
      "dir": 180,
      "v_speed": -2.5,
      "status": "en-route"
    }
  ]
}
```

The bbox format for AirLabs is `lat_sw, lng_sw, lat_ne, lng_ne` — note the different ordering from OpenSky.

**Free tier:** 1,000 calls/month. At a 10-minute refresh interval this is approximately 4,320 calls/month — a paid plan is needed for frequent refreshes.

### 7.3 Route Enrichment Sources

Route data (origin/destination) is not transmitted by aircraft transponders. The `RouteEnrichmentService` attempts to resolve it from three sources in cascade order, trying progressively normalised callsign variants at each source.

#### Callsign normalisation

ADS-B transponders often append trailing characters to the base flight number. The normalisation generates candidates:

```
EZY351Q → [EZY351Q, EZY351]   (strip non-digit suffix)
TOM23V  → [TOM23V,  TOM23]    (strip trailing letter)
SRG226A → [SRG226A, SRG226]
```

Each candidate is tried at each source before moving to the next.

#### Source 1: adsbdb.com

[api.adsbdb.com](https://api.adsbdb.com) — no API key, no rate limit stated. Returns rich airport objects:

```
GET https://api.adsbdb.com/v0/callsign/BAW123

Response: {
  "response": {
    "flightroute": {
      "callsign": "BAW123",
      "origin": {
        "iata_code": "LHR",
        "icao_code": "EGLL",
        "name": "London Heathrow Airport",
        "municipality": "London",
        "country_name": "United Kingdom",
        "latitude": 51.477501,
        "longitude": -0.461389
      },
      "destination": {
        "iata_code": "JFK",
        "icao_code": "KJFK",
        "name": "John F Kennedy International Airport",
        ...
      },
      "airline": { "name": "British Airways", "icao": "BAW" }
    }
  }
}
```

This is the richest source and resolves the majority of scheduled commercial flights.

#### Source 2: hexdb.io

[hexdb.io](https://hexdb.io) — simpler, no key, returns plain text:

```
GET https://hexdb.io/callsign-route-iata?callsign=BAW123

Response: LHR-JFK
```

Serves as a fast fallback for callsigns adsbdb doesn't recognise.

#### Source 3: OpenSky routes

```
GET https://opensky-network.org/api/routes?callsign=BAW123

Response: {
  "callsign": "BAW123",
  "route": ["EGLL", "KJFK"]
}
```

Returns ICAO codes which are then converted via the `icaoToIata()` map. Used as a last resort.

#### Route confidence levels

The source of each route lookup is recorded in `Aircraft.routeSource` and surfaced in the UI as a confidence indicator beneath the route display:

| Source | `routeSource` | Label | Meaning |
|---|---|---|---|
| adsbdb, exact match | `adsbdb` | `scheduled` | Reliable for regular services |
| adsbdb, suffix stripped | `adsbdb~` | `approx` | May differ for LCC with rotating suffixes |
| hexdb | `hexdb` | `estimated` | Secondary source, treat with caution |
| OpenSky routes | `opensky` | `estimated` | Tertiary fallback |

---

## 8. The Provider Layer

### OpenSkyClient (`providers/opensky_provider.dart`)

Responsibilities:
- Manage the OAuth2 token lifecycle (acquire, cache, refresh)
- Build the bounding-box query from centre + radius
- Parse state vector arrays into `Aircraft` objects
- Apply a secondary circular distance filter (the AABB bounding box includes corners outside the actual circle)

```
Geographic flow:
  centerLat, centerLon, radiusNm
        │
        ▼
  _boundingBox() → minLat, maxLat, minLon, maxLon   (AABB)
        │
        ▼
  OpenSky API request with bbox parameters
        │
        ▼
  Parse state vectors → Aircraft objects (radarX = lon, radarY = lat)
        │
        ▼
  _haversineNm() filter → discard aircraft outside true radius
```

### AirLabsClient (`providers/airlabs_provider.dart`)

Similar structure to OpenSkyClient but simpler — no OAuth2, API key passed as a query parameter. The key difference is that `dep_iata` and `arr_iata` are available immediately in the response, so no route enrichment is needed when AirLabs is the selected provider.

Speed units from AirLabs are in km/h and must be converted:
```dart
final speedKts = speedKmh != null ? speedKmh * 0.539957 : null;
```

### RouteEnrichmentService (`providers/route_enrichment.dart`)

Runs entirely in the background via fire-and-forget async calls. The `enrichAll()` method accepts a list of callsigns and queues lookups for any that are not already cached or in-flight:

```
enrichAll([BAW123, EZY351Q, RYR789])
    │
    ├─ BAW123 → in cache → skip
    ├─ EZY351Q → not cached → _fetchOne(EZY351Q)
    │      │
    │      ├─ candidates: [EZY351Q, EZY351]
    │      ├─ _tryAdsbdb(EZY351Q) → 404
    │      ├─ _tryAdsbdb(EZY351) → 200 → EDI → LGW ✓
    │      └─ cache[EZY351Q] = RouteInfo(EDI, LGW, source: adsbdb~)
    │
    └─ RYR789 → not cached → _fetchOne(RYR789) [queued]
```

Results attach to aircraft via `_attachCachedRoutes()` which fires at 5, 10, 20, and 40 seconds after each main position fetch. This staggered approach accommodates the variable latency of three different external services.

### RadarViewModel (`providers/radar_view_model.dart`)

The central state hub. Implements `ChangeNotifier` and is the only object that both the radar screen and the map screen observe.

```
RadarViewModel responsibilities:
  ┌─ Timer management (scheduleRefresh)
  ├─ Provider selection (OpenSky / AirLabs / Mock)
  ├─ Geographic projection (_projectAll)
  ├─ Trail history management
  ├─ Route attachment (_attachCachedRoutes)
  ├─ Aircraft filtering (_applyFilters)
  └─ Aircraft selection state (selectedIcao)
```

**Geographic projection** is the mathematical heart of the view model. Raw lat/lon from the API must be converted to radar-disc coordinates:

```dart
// 1. Haversine distance between centre and aircraft
double dist = _haversineNm(centerLat, centerLon, lat, lon);

// 2. Great-circle bearing
double brg  = _bearingDeg(centerLat, centerLon, lat, lon);

// 3. Project onto unit disc
double r     = (dist / rangeNm).clamp(0.0, 1.0);
double theta = brg * math.pi / 180.0;
double radarX = r * math.sin(theta);  // East positive
double radarY = r * math.cos(theta);  // North positive
```

Aircraft outside `rangeNm` are filtered out at step 1 — they never enter the display list.

---

## 9. State Management

The application uses the `provider` package — specifically the combination of `ChangeNotifierProvider` and `ChangeNotifierProxyProvider`:

```dart
// main.dart
ChangeNotifierProvider.value(
  value: settings,                    // RadarSettings (loaded from prefs)
  child: ChangeNotifierProxyProvider<RadarSettings, RadarViewModel>(
    create: (ctx) => RadarViewModel(settings: ctx.read<RadarSettings>()),
    update: (ctx, settings, previous) => previous ?? RadarViewModel(...),
    child: const _App(),
  ),
);
```

The `ProxyProvider` ensures `RadarViewModel` has access to `RadarSettings` and rebuilds the dependency correctly. In practice `RadarViewModel` listens to settings changes internally via `settings.addListener(_onSettingsChanged)` — the proxy is there for the initial creation.

**Widget rebuild flow:**

```
User changes radar theme in SettingsPanel
        │
        ▼
settings.update(theme: RadarTheme.amber)
        │
        ├─ _save() → SharedPreferences (async, fire-and-forget)
        └─ notifyListeners()
                │
                ▼
        All context.watch<RadarSettings>() widgets rebuild:
          - _App (MaterialApp theme)
          - RadarScreen (colours)
          - RadarPainter (colours via settings)
          - SettingsPanel (all pickers)
```

---

## 10. The Radar Display

### RadarScreen (`radar/radar_screen.dart`)

The main screen hosts:
- The animated `CustomPaint` canvas (full screen)
- A translucent toolbar (top-right: refresh, map, settings)
- An aircraft detail panel (bottom-right, appears on tap)
- A settings overlay (full screen, slides over the radar)
- An error banner (bottom, shown when API calls fail)

Tap detection converts screen coordinates back to radar-disc coordinates and finds the nearest aircraft within a 16-pixel hit radius:

```dart
for (final a in vm.aircraft) {
  final pos = center + Offset(a.radarX * radius, -a.radarY * radius);
  final d = (tapPosition - pos).distance;
  if (d < nearestDist) { nearest = a; nearestDist = d; }
}
```

Note the Y-axis flip: `radarY` is positive-North, but screen Y increases downward, so the projection multiplies by `-radius`.

### RadarPainter (`radar/radar_painter.dart`)

A `CustomPainter` that renders the entire display on every animation frame. The sweep is driven by an `AnimationController` with a 4-second period:

```dart
_sweepController = AnimationController(
  vsync: this,
  duration: const Duration(seconds: 4),
)..repeat();

// In build():
final sweepAngle = _sweepController.value * 2 * math.pi;
```

**Rendering layers (back to front):**

```
1. Background disc          (solid fill, clipped to circle)
2. Range rings              (concentric circles with nm labels)
3. Bearing lines            (N/NE/E/SE/S/SW/W/NW spokes)
4. Sweep fade               (60-step gradient wedge, 300° arc)
5. Sweep beam               (bright leading edge, GPU gradient shader)
6. Aircraft trails          (fading polylines)
7. Aircraft blips           (filled circles + heading vectors)
8. Disc border              (drawn outside clip, appears over edge blips)
9. Aircraft labels          (drawn outside clip, can overflow)
10. Compass rose            (N/E/S/W markers outside disc)
11. Status bar              (aircraft count + range, bottom-left)
```

**The sweep fade** deserves explanation. Rather than a simple wedge, it uses 60 individual arc segments, each with an opacity proportional to `frac²` where `frac` ranges from 0 (oldest) to 1 (newest). The quadratic gives a more natural phosphor-decay appearance:

```dart
for (int i = 0; i < 60; i++) {
  final frac    = i / 60.0;
  final opacity = frac * frac * 0.35;  // quadratic fade
  final angle   = sweepAngle - trailArc * (1 - frac);
  // Draw arc segment with this opacity...
}
```

---

## 11. The Map View

`MapRadarScreen` uses the [flutter_map](https://pub.dev/packages/flutter_map) package with OpenStreetMap tile data — no API key required. The tile URL is the standard OSM endpoint:

```dart
TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'com.xchangeuk.flight_radar_widget',
  tileProvider: NetworkTileProvider(),
)
```

Aircraft positions are placed as `Marker` widgets anchored to geographic coordinates. Since `radarX`/`radarY` are disc coordinates at this point (not geographic), the map view reconstructs the actual lat/lon from `bearingDeg` and `distanceNm` using the inverse haversine formula:

```dart
LatLng _geoFromBearingDistance(
    double centerLat, double centerLon,
    double bearingDeg, double distanceNm) {

  const r = 6371000.0;              // Earth radius in metres
  final d = distanceNm * 1852.0;    // Convert nm to metres
  final brg = bearingDeg * math.pi / 180;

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
```

Range rings are drawn as `CircleLayer` with `useRadiusInMeter: true` — flutter_map projects them correctly onto the map regardless of zoom level.

---

## 12. Settings and Persistence

All settings are persisted via the [shared_preferences](https://pub.dev/packages/shared_preferences) package. On macOS settings are stored in `~/Library/Preferences/`, on Linux in `~/.local/share/`, and on Windows in `%APPDATA%\`.

**Credentials security note:** API keys and OAuth2 secrets are stored as plain strings in `SharedPreferences`. For a production application you would use [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage) which uses the platform keychain (macOS Keychain, Linux Secret Service, Windows Credential Manager). The current approach is sufficient for a personal desktop tool but should not be considered secure against another user with access to the same machine account.

**The settings panel** is structured as a scrollable overlay with collapsible sections:

- DISPLAY — theme, label mode, trails, range rings, always-on-top
- RANGE — slider + quick-select buttons (10, 25, 50, 100, 150, 200, 300 nm)
- LOCATION — lat/lon entry + "Use my location" (geolocator)
- DATA SOURCE — OpenSky / AirLabs / Mock selector
- OPENSKY CREDENTIALS — Client ID + secret (shown only when OpenSky selected)
- AIRLABS CREDENTIALS — API key (shown only when AirLabs selected)
- REFRESH INTERVAL — seven presets with rate-limit guidance
- DEBUG — logging toggle + log viewer
- FILTERS — per-category aircraft type toggles

---

## 13. Debug Logging

The `RadarLogger` class provides a runtime-toggleable logging system that is off by default in production:

```dart
class RadarLogger {
  static bool _enabled = false;

  static void log(String message) {
    if (!_enabled) return;  // Zero overhead when disabled
    // Timestamp, append to in-memory buffer, notify viewers
  }
}
```

All `print()` calls in the data provider files have been replaced with `RadarLogger.log()`. When disabled, the method returns on the first line — there is no string formatting overhead, no buffer allocation, and no output.

When enabled, log output is:
- Written to the in-memory buffer (capped at 500 lines)
- Printed to the Flutter/Xcode console in debug mode
- Viewable in-app via Settings → DEBUG → View log
- Copyable to clipboard from the log viewer

This allows diagnosis of API authentication issues, rate limiting, and route lookup results without needing a connected development terminal.

---

## 14. Cross-Platform Build Guide

The Flutter code is identical on all three platforms. The platform-specific work is generating the native runner project.

### macOS

```bash
flutter config --enable-macos-desktop
flutter create --platforms=macos .
flutter pub get
flutter build macos --release
```

**Required plist entries** (`macos/Runner/Info.plist`):
```xml
<key>NSLocationUsageDescription</key>
<string>Flight Radar Widget uses your location to centre the radar.</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>Flight Radar Widget uses your location to centre the radar.</string>
```

**Required entitlements** (both `DebugProfile.entitlements` and `Release.entitlements`):
```xml
<key>com.apple.security.network.client</key>
<true/>
<key>com.apple.security.personal-information.location</key>
<true/>
```

### Linux

```bash
sudo apt-get install -y cmake ninja-build libgtk-3-dev clang pkg-config
flutter config --enable-linux-desktop
flutter create --platforms=linux .
flutter pub get
flutter build linux --release
```

Output: `build/linux/x64/release/bundle/` — distribute the entire directory.

Location uses the GeoClue2 D-Bus service: `sudo apt-get install geoclue-2.0`

### Windows

```powershell
flutter config --enable-windows-desktop
flutter create --platforms=windows .
flutter pub get
flutter build windows --release
```

Requires Visual Studio 2022 with the "Desktop development with C++" workload.

Output: `build\windows\x64\runner\Release\` — distribute the entire directory.

---

## 15. Limitations and Known Issues

### Route data accuracy

This is the most significant limitation and deserves a plain-language explanation.

**Aircraft do not broadcast their origin or destination.** ADS-B transponders transmit only: position, altitude, speed, heading, and callsign. The route has to come from somewhere else.

All three route sources used by this application (adsbdb, hexdb, OpenSky routes) work by looking up the callsign in a historical database — effectively asking "what route did a flight with this callsign operate in the past?" For stable callsigns operated by full-service carriers (British Airways, KLM, Lufthansa, etc.) this works well because `BAW123` always operates the same route.

For low-cost carriers — EasyJet, Ryanair, TUI, easyJet Europe — it frequently gives wrong results. These airlines use a daily-rotating suffix system: `EZY351` might be shown as `EZY351Q` on Monday and `EZY351LP` on Saturday, where the suffix is generated by the aircraft's transponder and changes every day. The route database holds a record for `EZY351Q` from some previous date when it operated a different route. Hence the route shown may be completely different from where the aircraft is actually going.

The confidence indicator beneath the route display signals when a suffix was stripped and the result should be treated with caution.

Genuinely accurate real-time route data requires access to live flight plan feeds from aviation authorities, which are only available through commercial subscription APIs (FlightRadar24, FlightAware AeroAPI, AeroDataBox). This application uses every freely available source and is as accurate as those sources allow.

### OpenSky rate limits

The 400-call/day anonymous limit is consumed in roughly 33 minutes at a 5-minute refresh interval. Registering a free OpenSky account (email address only) increases this to 4,000 calls/day — approximately 5.5 hours at 5-minute intervals, or continuous operation at 22-minute intervals.

For continuous background operation, 5–10 minute refresh intervals with a registered account are recommended.

### Trail accuracy in map view

Aircraft trails are stored as radar-disc coordinates (fractions of the display radius). This means they cannot be accurately plotted on the geographic map view without knowing the exact centre and range at the time each trail point was recorded. The current implementation omits trails in the map view as a result. A future improvement would store raw lat/lon in the trail history.

---

## 16. Licence

This project is released under the **MIT Licence**.

```
MIT License

Copyright (c) 2026 Puffin Programs

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### Third-party acknowledgements

- **Tiny Desk Radar** by Tom Haczewski — the inspiration for this project
- **Net Ninja Flutter Masterclass** — the learning resource that made it possible
- **OpenSky Network** — real-time ADS-B data
- **AirLabs** — real-time flights with route data
- **adsbdb.com** — route lookup database
- **hexdb.io** — callsign route lookup
- **OpenStreetMap contributors** — map tile data (© OpenStreetMap contributors, ODbL)
- **flutter_map** — Flutter map widget
- **provider** — state management
- **window_manager** — desktop window control
- **geolocator** — location services
- **shared_preferences** — settings persistence

---

*Built with Flutter · Dart · OpenSky Network · adsbdb.com · OpenStreetMap*

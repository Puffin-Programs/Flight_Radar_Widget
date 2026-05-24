// settings/settings_panel.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/aircraft.dart';
import '../models/radar_settings.dart';
import '../models/theme.dart';
import '../providers/location_service.dart';
import '../utils/logger.dart';
import '../utils/log_viewer.dart';

class SettingsPanel extends StatelessWidget {
  final ThemeColours colours;
  final VoidCallback onClose;

  const SettingsPanel({
    super.key,
    required this.colours,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();

    return Container(
      color: settings.colours.background.withOpacity(0.97),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                    color: colours.grid.withOpacity(0.4), width: 0.5),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'RADAR SETTINGS',
                  style: TextStyle(
                    color: colours.sweep,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                    fontFamily: 'monospace',
                  ),
                ),
                GestureDetector(
                  onTap: onClose,
                  child: Icon(Icons.close, color: colours.label, size: 18),
                ),
              ],
            ),
          ),

          // Scrollable content
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _Section('DISPLAY', colours, [
                  _ThemePicker(colours: colours),
                  _LabelModePicker(colours: colours),
                  _SettingSwitch(
                    label: 'Show trails',
                    value: settings.showTrails,
                    colours: colours,
                    onChanged: (v) => settings.update(showTrails: v),
                  ),
                  _SettingSwitch(
                    label: 'Range rings',
                    value: settings.showRangeRings,
                    colours: colours,
                    onChanged: (v) => settings.update(showRangeRings: v),
                  ),
                  _SettingSwitch(
                    label: 'Always on top',
                    value: settings.alwaysOnTop,
                    colours: colours,
                    onChanged: (v) => settings.update(alwaysOnTop: v),
                  ),
                ]),

                _Section('RANGE', colours, [
                  _RangeSlider(colours: colours),
                ]),

                _Section('LOCATION', colours, [
                  _LocationInput(colours: colours),
                ]),

                _Section('DATA SOURCE', colours, [
                  _DataSourcePicker(colours: colours),
                ]),

                // OpenSky credentials + interval — shown for both providers
                // so credentials are ready when switching to OpenSky
                // Show only the credentials relevant to the selected provider
                if (settings.dataProvider == DataProvider.airLabs)
                  _Section('AIRLABS CREDENTIALS', colours, [
                    _AirLabsCredentials(colours: colours),
                  ]),
                if (settings.dataProvider == DataProvider.openSky)
                  _Section('OPENSKY CREDENTIALS', colours, [
                    _OpenSkyCredentials(colours: colours),
                  ]),

                _Section('REFRESH INTERVAL', colours, [
                  _RefreshIntervalPicker(colours: colours),
                ]),

                _Section('DEBUG', colours, [
                  _DebugSection(colours: colours),
                ]),

                _Section('FILTERS', colours, [
                  _SettingSwitch(
                    label: 'Commercial',
                    value: settings.showCommercial,
                    colours: colours,
                    onChanged: (v) => settings.update(showCommercial: v),
                  ),
                  _SettingSwitch(
                    label: 'Cargo',
                    value: settings.showCargo,
                    colours: colours,
                    onChanged: (v) => settings.update(showCargo: v),
                  ),
                  _SettingSwitch(
                    label: 'Military',
                    value: settings.showMilitary,
                    colours: colours,
                    onChanged: (v) => settings.update(showMilitary: v),
                  ),
                  _SettingSwitch(
                    label: 'Helicopters',
                    value: settings.showHelicopter,
                    colours: colours,
                    onChanged: (v) => settings.update(showHelicopter: v),
                  ),
                  _SettingSwitch(
                    label: 'Light aircraft',
                    value: settings.showLightAircraft,
                    colours: colours,
                    onChanged: (v) => settings.update(showLightAircraft: v),
                  ),
                  _SettingSwitch(
                    label: 'On-ground',
                    value: settings.showOnGround,
                    colours: colours,
                    onChanged: (v) => settings.update(showOnGround: v),
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================
// OpenSky credentials section
// =========================================================

// =========================================================
// AirLabs credentials section
// =========================================================

class _AirLabsCredentials extends StatefulWidget {
  final ThemeColours colours;
  const _AirLabsCredentials({required this.colours});

  @override
  State<_AirLabsCredentials> createState() => _AirLabsCredentialsState();
}

class _AirLabsCredentialsState extends State<_AirLabsCredentials> {
  late TextEditingController _keyCtrl;
  bool _obscureKey = true;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<RadarSettings>();
    _keyCtrl = TextEditingController(text: settings.airLabsApiKey ?? '');
  }

  void _save() {
    final key = _keyCtrl.text.trim();
    context.read<RadarSettings>().update(
      airLabsApiKey: key.isEmpty ? null : key,
    );
    setState(() => _saved = true);
    Future.delayed(const Duration(seconds: 2),
        () { if (mounted) setState(() => _saved = false); });
  }

  void _clear() {
    _keyCtrl.clear();
    context.read<RadarSettings>().update(clearAirLabsApiKey: true);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colours;
    final settings = context.watch<RadarSettings>();
    final hasKey = settings.airLabsApiKey != null &&
        settings.airLabsApiKey!.trim().isNotEmpty;

    final inputDecoration = InputDecoration(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: c.grid.withOpacity(0.4), width: 0.5),
        borderRadius: BorderRadius.circular(3),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: c.sweep, width: 1),
        borderRadius: BorderRadius.circular(3),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InfoBox(
          colour: c.grid,
          child: Text(
            'AirLabs provides departure/arrival IATA codes directly. '
            'Free tier: 1 000 calls/month. Register at airlabs.co.',
            style: TextStyle(
                color: c.label.withOpacity(0.8),
                fontSize: 10,
                fontFamily: 'monospace',
                height: 1.4),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: hasKey
                  ? c.sweep.withOpacity(0.15)
                  : c.grid.withOpacity(0.1),
              border: Border.all(
                color: hasKey ? c.sweep.withOpacity(0.5) : c.grid.withOpacity(0.3),
                width: 0.5,
              ),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(hasKey ? Icons.lock_open : Icons.lock_outline,
                  size: 10, color: hasKey ? c.sweep : c.grid),
              const SizedBox(width: 4),
              Text(
                hasKey ? 'API key set' : 'No API key',
                style: TextStyle(
                    color: hasKey ? c.sweep : c.grid,
                    fontSize: 9,
                    fontFamily: 'monospace'),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _keyCtrl,
          obscureText: _obscureKey,
          style: TextStyle(color: c.label, fontSize: 11, fontFamily: 'monospace'),
          decoration: inputDecoration.copyWith(
            labelText: 'AirLabs API key',
            labelStyle: TextStyle(color: c.grid, fontSize: 9),
            prefixIcon: Icon(Icons.key, size: 14, color: c.grid),
            suffixIcon: GestureDetector(
              onTap: () => setState(() => _obscureKey = !_obscureKey),
              child: Icon(
                _obscureKey
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 14,
                color: c.grid,
              ),
            ),
          ),
          autocorrect: false,
          enableSuggestions: false,
        ),
        const SizedBox(height: 8),
        Row(children: [
          _SmallButton(
            label: _saved ? '✓ Saved' : 'Save key',
            colours: c,
            onTap: _save,
            highlight: _saved,
          ),
          const SizedBox(width: 8),
          if (hasKey)
            _SmallButton(label: 'Clear', colours: c, onTap: _clear),
        ]),
      ],
    );
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }
}

class _OpenSkyCredentials extends StatefulWidget {
  final ThemeColours colours;
  const _OpenSkyCredentials({required this.colours});

  @override
  State<_OpenSkyCredentials> createState() => _OpenSkyCredentialsState();
}

class _OpenSkyCredentialsState extends State<_OpenSkyCredentials> {
  late TextEditingController _clientIdCtrl;
  late TextEditingController _clientSecretCtrl;
  bool _obscureSecret = true;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<RadarSettings>();
    _clientIdCtrl     = TextEditingController(text: settings.openSkyClientId ?? '');
    _clientSecretCtrl = TextEditingController(text: settings.openSkyClientSecret ?? '');
  }

  void _save() {
    final settings = context.read<RadarSettings>();
    final clientId     = _clientIdCtrl.text.trim();
    final clientSecret = _clientSecretCtrl.text.trim();

    if (clientId.isEmpty && clientSecret.isEmpty) {
      settings.update(
        clearOpenSkyClientId: true,
        clearOpenSkyClientSecret: true,
      );
    } else {
      settings.update(
        openSkyClientId:     clientId.isEmpty     ? null : clientId,
        openSkyClientSecret: clientSecret.isEmpty ? null : clientSecret,
      );
    }

    setState(() => _saved = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _saved = false);
    });
  }

  void _clear() {
    _clientIdCtrl.clear();
    _clientSecretCtrl.clear();
    context.read<RadarSettings>().update(
      clearOpenSkyClientId: true,
      clearOpenSkyClientSecret: true,
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colours;
    final settings = context.watch<RadarSettings>();

    final inputDecoration = InputDecoration(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: c.grid.withOpacity(0.4), width: 0.5),
        borderRadius: BorderRadius.circular(3),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: c.sweep, width: 1),
        borderRadius: BorderRadius.circular(3),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Explanatory note
        _InfoBox(
          colour: c.grid,
          child: Text(
            'OpenSky now uses OAuth2. Log in at opensky-network.org → '
            'Account → API Clients to create a Client ID and Secret.',
            style: TextStyle(
                color: c.label.withOpacity(0.8),
                fontSize: 10,
                fontFamily: 'monospace',
                height: 1.4),
          ),
        ),
        const SizedBox(height: 8),

        // Status badge
        Row(
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: settings.hasCredentials
                    ? c.sweep.withOpacity(0.15)
                    : c.grid.withOpacity(0.1),
                border: Border.all(
                  color: settings.hasCredentials
                      ? c.sweep.withOpacity(0.5)
                      : c.grid.withOpacity(0.3),
                  width: 0.5,
                ),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    settings.hasCredentials
                        ? Icons.lock_open
                        : Icons.lock_outline,
                    size: 10,
                    color: settings.hasCredentials ? c.sweep : c.grid,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    settings.hasCredentials
                        ? 'Authenticated  (4 000 calls/day)'
                        : 'Anonymous  (400 calls/day)',
                    style: TextStyle(
                      color:
                          settings.hasCredentials ? c.sweep : c.grid,
                      fontSize: 9,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Client ID
        TextField(
          controller: _clientIdCtrl,
          style: TextStyle(color: c.label, fontSize: 11, fontFamily: 'monospace'),
          decoration: inputDecoration.copyWith(
            labelText: 'Client ID',
            labelStyle: TextStyle(color: c.grid, fontSize: 9),
            prefixIcon: Icon(Icons.person_outline, size: 14, color: c.grid),
          ),
          autocorrect: false,
          enableSuggestions: false,
        ),
        const SizedBox(height: 6),

        // Client Secret
        TextField(
          controller: _clientSecretCtrl,
          obscureText: _obscureSecret,
          style: TextStyle(color: c.label, fontSize: 11, fontFamily: 'monospace'),
          decoration: inputDecoration.copyWith(
            labelText: 'Client Secret',
            labelStyle: TextStyle(color: c.grid, fontSize: 9),
            prefixIcon: Icon(Icons.key, size: 14, color: c.grid),
            suffixIcon: GestureDetector(
              onTap: () => setState(() => _obscureSecret = !_obscureSecret),
              child: Icon(
                _obscureSecret
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 14,
                color: c.grid,
              ),
            ),
          ),
          autocorrect: false,
          enableSuggestions: false,
        ),
        const SizedBox(height: 8),

        // Buttons
        Row(
          children: [
            _SmallButton(
              label: _saved ? '✓ Saved' : 'Save credentials',
              colours: c,
              onTap: _save,
              highlight: _saved,
            ),
            const SizedBox(width: 8),
            if (settings.hasCredentials)
              _SmallButton(
                label: 'Clear',
                colours: c,
                onTap: _clear,
              ),
          ],
        ),
      ],
    );
  }

  @override
  void dispose() {
    _clientIdCtrl.dispose();
    _clientSecretCtrl.dispose();
    super.dispose();
  }
}

// =========================================================
// Refresh interval picker
// =========================================================

class _RefreshIntervalPicker extends StatelessWidget {
  final ThemeColours colours;
  const _RefreshIntervalPicker({required this.colours});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    final c = colours;
    final current = settings.refreshIntervalSecs;
    final warning = settings.rateLimitWarning;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Preset buttons
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: kRefreshPresets.map((preset) {
            final selected = current == preset.seconds;
            // Highlight presets that are safe given current credentials
            final safe = settings.hasCredentials
                ? preset.seconds >= 20
                : preset.seconds >= 300;

            return Tooltip(
              message: preset.note,
              waitDuration: const Duration(milliseconds: 400),
              child: GestureDetector(
                onTap: () =>
                    settings.update(refreshIntervalSecs: preset.seconds),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: selected
                        ? c.sweep.withOpacity(0.25)
                        : Colors.transparent,
                    border: Border.all(
                      color: selected
                          ? c.sweep
                          : safe
                              ? c.grid.withOpacity(0.5)
                              : Colors.orange.withOpacity(0.5),
                      width: selected ? 1.0 : 0.5,
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!safe)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(Icons.warning_amber_rounded,
                              size: 10, color: Colors.orange),
                        ),
                      Text(
                        preset.label,
                        style: TextStyle(
                          color: selected ? c.sweep : c.label,
                          fontSize: 11,
                          fontFamily: 'monospace',
                          fontWeight: selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),

        // Current selection summary
        _InfoBox(
          colour: warning != null ? Colors.orange : c.grid,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current: ${_formatInterval(current)}  '
                '(~${settings.estimatedDailyCallCount} calls/day)',
                style: TextStyle(
                  color: c.label,
                  fontSize: 10,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (warning != null) ...[
                const SizedBox(height: 4),
                Text(
                  warning,
                  style: TextStyle(
                    color: Colors.orange,
                    fontSize: 10,
                    fontFamily: 'monospace',
                    height: 1.4,
                  ),
                ),
              ],
              if (warning == null) ...[
                const SizedBox(height: 2),
                Text(
                  settings.hasCredentials
                      ? '✓ Within authenticated limit (4 000/day)'
                      : '✓ Within anonymous limit (400/day)',
                  style: TextStyle(
                    color: c.sweep.withOpacity(0.8),
                    fontSize: 10,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 6),

        // Hover hint
        Text(
          'Hover over an interval to see the daily call estimate.',
          style: TextStyle(
            color: c.grid.withOpacity(0.7),
            fontSize: 9,
            fontFamily: 'monospace',
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }

  String _formatInterval(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final mins = seconds ~/ 60;
    return mins == 1 ? '1 minute' : '$mins minutes';
  }
}

// =========================================================
// Location section
// =========================================================

class _LocationInput extends StatefulWidget {
  final ThemeColours colours;
  const _LocationInput({required this.colours});

  @override
  State<_LocationInput> createState() => _LocationInputState();
}

class _LocationInputState extends State<_LocationInput> {
  late TextEditingController _latCtrl;
  late TextEditingController _lonCtrl;
  bool _locating = false;
  String? _locationStatus;
  bool _locationError = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<RadarSettings>();
    _latCtrl =
        TextEditingController(text: settings.centerLat.toStringAsFixed(4));
    _lonCtrl =
        TextEditingController(text: settings.centerLon.toStringAsFixed(4));
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _locationStatus = 'Requesting location…';
      _locationError = false;
    });

    final result = await LocationService.getCurrentLocation();
    if (!mounted) return;

    if (result.isSuccess) {
      context.read<RadarSettings>().update(
            centerLat: result.latitude,
            centerLon: result.longitude,
          );
      _latCtrl.text = result.latitude.toStringAsFixed(4);
      _lonCtrl.text = result.longitude.toStringAsFixed(4);
      setState(() {
        _locating = false;
        _locationError = false;
        _locationStatus = result.accuracyMetres != null
            ? 'Location set  ${result.accuracyLabel}'
            : 'Location set';
      });
      Future.delayed(const Duration(seconds: 4),
          () { if (mounted) setState(() => _locationStatus = null); });
    } else {
      setState(() {
        _locating = false;
        _locationError = true;
        _locationStatus = result.errorMessage;
      });
    }
  }

  void _applyManual() {
    final lat = double.tryParse(_latCtrl.text);
    final lon = double.tryParse(_lonCtrl.text);
    if (lat == null || lon == null ||
        lat < -90 || lat > 90 ||
        lon < -180 || lon > 180) {
      setState(() {
        _locationError = true;
        _locationStatus = 'Invalid coordinates.';
      });
      return;
    }
    context.read<RadarSettings>().update(centerLat: lat, centerLon: lon);
    setState(() {
      _locationError = false;
      _locationStatus = 'Location updated';
    });
    Future.delayed(const Duration(seconds: 3),
        () { if (mounted) setState(() => _locationStatus = null); });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colours;

    final inputDecoration = InputDecoration(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: c.grid.withOpacity(0.4), width: 0.5),
        borderRadius: BorderRadius.circular(3),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: c.sweep, width: 1),
        borderRadius: BorderRadius.circular(3),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _latCtrl,
                style: TextStyle(
                    color: c.label, fontSize: 11, fontFamily: 'monospace'),
                decoration: inputDecoration.copyWith(
                  labelText: 'Latitude',
                  labelStyle: TextStyle(color: c.grid, fontSize: 9),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _lonCtrl,
                style: TextStyle(
                    color: c.label, fontSize: 11, fontFamily: 'monospace'),
                decoration: inputDecoration.copyWith(
                  labelText: 'Longitude',
                  labelStyle: TextStyle(color: c.grid, fontSize: 9),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _SmallButton(label: 'Apply', colours: c, onTap: _applyManual),
            const SizedBox(width: 8),
            _SmallButton(
              label: _locating ? 'Locating…' : 'Use my location',
              colours: c,
              onTap: _locating ? null : _useMyLocation,
              loading: _locating,
            ),
          ],
        ),
        if (_locationStatus != null) ...[
          const SizedBox(height: 8),
          _InfoBox(
            colour: _locationError ? Colors.red : c.sweep,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _locationError
                      ? Icons.warning_amber
                      : Icons.check_circle_outline,
                  size: 12,
                  color: _locationError ? Colors.red : c.sweep,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _locationStatus!,
                    style: TextStyle(
                      color: _locationError ? Colors.red : c.label,
                      fontSize: 10,
                      fontFamily: 'monospace',
                      height: 1.4,
                    ),
                  ),
                ),
                if (_locationStatus!.contains('System Settings'))
                  GestureDetector(
                    onTap: () => LocationService.openSettings(),
                    child: Text('Open →',
                        style: TextStyle(
                            color: c.sweep,
                            fontSize: 10,
                            fontFamily: 'monospace',
                            decoration: TextDecoration.underline)),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    _latCtrl.dispose();
    _lonCtrl.dispose();
    super.dispose();
  }
}

// =========================================================
// Reusable building blocks
// =========================================================

// =========================================================
// Debug section
// =========================================================

class _DebugSection extends StatelessWidget {
  final ThemeColours colours;
  const _DebugSection({required this.colours});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    final c = colours;
    final enabled = settings.debugLogging;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InfoBox(
          colour: c.grid,
          child: Text(
            'Debug logging captures API requests and route lookups. '
            'Off by default — enable to diagnose data issues. '
            'Logs are viewable in-app and can be copied to clipboard.',
            style: TextStyle(
                color: c.label.withOpacity(0.8),
                fontSize: 10,
                fontFamily: 'monospace',
                height: 1.4),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Enable debug logging',
                style: TextStyle(
                    color: c.label, fontSize: 11, fontFamily: 'monospace')),
            Switch(
              value: enabled,
              onChanged: (v) => settings.update(debugLogging: v),
              activeColor: c.sweep,
              inactiveTrackColor: c.grid.withOpacity(0.3),
            ),
          ],
        ),
        if (enabled) ...[
          const SizedBox(height: 6),
          Row(children: [
            _SmallButton(
              label: 'View log  (${RadarLogger.buffer.length} lines)',
              colours: c,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => LogViewerScreen(colours: c),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _SmallButton(
              label: 'Clear',
              colours: c,
              onTap: RadarLogger.clear,
            ),
          ]),
        ],
      ],
    );
  }
}

class _InfoBox extends StatelessWidget {
  final Color colour;
  final Widget child;
  const _InfoBox({required this.colour, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: colour.withOpacity(0.07),
        border: Border.all(color: colour.withOpacity(0.3), width: 0.5),
        borderRadius: BorderRadius.circular(3),
      ),
      child: child,
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final ThemeColours colours;
  final List<Widget> children;

  const _Section(this.title, this.colours, this.children);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        Text(
          title,
          style: TextStyle(
            color: colours.grid,
            fontSize: 9,
            letterSpacing: 2,
            fontFamily: 'monospace',
          ),
        ),
        const SizedBox(height: 6),
        ...children,
      ],
    );
  }
}

class _SettingSwitch extends StatelessWidget {
  final String label;
  final bool value;
  final ThemeColours colours;
  final ValueChanged<bool> onChanged;

  const _SettingSwitch({
    required this.label,
    required this.value,
    required this.colours,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: TextStyle(
                color: colours.label,
                fontSize: 11,
                fontFamily: 'monospace')),
        Switch(
          value: value,
          onChanged: onChanged,
          activeColor: colours.sweep,
          inactiveTrackColor: colours.grid.withOpacity(0.3),
        ),
      ],
    );
  }
}

class _ThemePicker extends StatelessWidget {
  final ThemeColours colours;
  const _ThemePicker({required this.colours});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    final themes = [
      (RadarTheme.classicGreen, 'Classic Green'),
      (RadarTheme.modernBlue, 'Modern Blue'),
      (RadarTheme.amber, 'Amber'),
      (RadarTheme.redAlert, 'Red Alert'),
      (RadarTheme.whitePhosphor, 'White Phosphor'),
      (RadarTheme.monochrome, 'Monochrome'),
    ];
    return DropdownButton<RadarTheme>(
      value: settings.theme,
      dropdownColor: settings.colours.background,
      style: TextStyle(
          color: colours.label, fontSize: 11, fontFamily: 'monospace'),
      underline: Container(height: 0.5, color: colours.grid),
      isExpanded: true,
      items: themes
          .map((t) => DropdownMenuItem(value: t.$1, child: Text(t.$2)))
          .toList(),
      onChanged: (v) => settings.update(theme: v),
    );
  }
}

class _LabelModePicker extends StatelessWidget {
  final ThemeColours colours;
  const _LabelModePicker({required this.colours});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    final modes = [
      (LabelMode.none, 'No labels'),
      (LabelMode.callsign, 'Callsign'),
      (LabelMode.tailNumber, 'Tail number'),
      (LabelMode.altitude, 'Altitude'),
      (LabelMode.route, 'Route'),
      (LabelMode.callsignAndAltitude, 'Callsign + altitude'),
    ];
    return DropdownButton<LabelMode>(
      value: settings.labelMode,
      dropdownColor: settings.colours.background,
      style: TextStyle(
          color: colours.label, fontSize: 11, fontFamily: 'monospace'),
      underline: Container(height: 0.5, color: colours.grid),
      isExpanded: true,
      items: modes
          .map((m) => DropdownMenuItem(value: m.$1, child: Text(m.$2)))
          .toList(),
      onChanged: (v) => settings.update(labelMode: v),
    );
  }
}

class _DataSourcePicker extends StatelessWidget {
  final ThemeColours colours;
  const _DataSourcePicker({required this.colours});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    return DropdownButton<DataProvider>(
      value: settings.dataProvider,
      dropdownColor: settings.colours.background,
      style: TextStyle(
          color: colours.label, fontSize: 11, fontFamily: 'monospace'),
      underline: Container(height: 0.5, color: colours.grid),
      isExpanded: true,
      items: const [
        DropdownMenuItem(
            value: DataProvider.openSky, child: Text('OpenSky Network')),
        DropdownMenuItem(
            value: DataProvider.airLabs, child: Text('AirLabs (route data included)')),
        DropdownMenuItem(
            value: DataProvider.mock, child: Text('Mock data (offline)')),
      ],
      onChanged: (v) => settings.update(dataProvider: v),
    );
  }
}

class _RangeSlider extends StatelessWidget {
  final ThemeColours colours;
  const _RangeSlider({required this.colours});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<RadarSettings>();
    final quickRanges = [10.0, 25.0, 50.0, 100.0, 150.0, 200.0, 300.0];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Range: ${settings.rangeNm.toStringAsFixed(0)} nm',
          style: TextStyle(
              color: colours.label, fontSize: 11, fontFamily: 'monospace'),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: colours.sweep,
            thumbColor: colours.sweep,
            inactiveTrackColor: colours.grid.withOpacity(0.3),
            overlayColor: colours.sweep.withOpacity(0.2),
          ),
          child: Slider(
            value: settings.rangeNm,
            min: 10,
            max: 500,
            divisions: 49,
            onChanged: (v) => settings.update(rangeNm: v.roundToDouble()),
          ),
        ),
        Wrap(
          spacing: 5,
          runSpacing: 4,
          children: quickRanges
              .map((nm) => GestureDetector(
                    onTap: () => settings.update(rangeNm: nm),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: settings.rangeNm == nm
                            ? colours.sweep.withOpacity(0.25)
                            : Colors.transparent,
                        border: Border.all(
                            color: colours.grid.withOpacity(0.5),
                            width: 0.5),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        '${nm.toInt()} nm',
                        style: TextStyle(
                            color: colours.label,
                            fontSize: 9,
                            fontFamily: 'monospace'),
                      ),
                    ),
                  ))
              .toList(),
        ),
      ],
    );
  }
}

class _SmallButton extends StatelessWidget {
  final String label;
  final ThemeColours colours;
  final VoidCallback? onTap;
  final bool loading;
  final bool highlight;

  const _SmallButton({
    required this.label,
    required this.colours,
    required this.onTap,
    this.loading = false,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final active = onTap != null;
    final c = colours;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: highlight ? c.sweep.withOpacity(0.2) : Colors.transparent,
          border: Border.all(
            color: active
                ? (highlight ? c.sweep : c.sweep.withOpacity(0.7))
                : c.grid.withOpacity(0.3),
            width: 0.8,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) ...[
              SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                    strokeWidth: 1.5, color: c.sweep),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: active ? c.sweep : c.grid,
                fontSize: 10,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

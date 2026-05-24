// utils/log_viewer.dart
// Full-screen scrollable debug log viewer.
// Opened from Settings → DEBUG → View log.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/theme.dart';
import 'logger.dart';

class LogViewerScreen extends StatefulWidget {
  final ThemeColours colours;
  const LogViewerScreen({super.key, required this.colours});

  @override
  State<LogViewerScreen> createState() => _LogViewerScreenState();
}

class _LogViewerScreenState extends State<LogViewerScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    RadarLogger.addListener(_onNewLine);
  }

  void _onNewLine() {
    setState(() {});
    // Auto-scroll to bottom
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    RadarLogger.removeListener(_onNewLine);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colours;
    final lines = RadarLogger.buffer;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        foregroundColor: c.sweep,
        title: Text(
          'DEBUG LOG',
          style: TextStyle(
            color: c.sweep,
            fontSize: 12,
            fontFamily: 'monospace',
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          // Copy all
          IconButton(
            icon: Icon(Icons.copy, color: c.label, size: 18),
            tooltip: 'Copy all',
            onPressed: () {
              Clipboard.setData(ClipboardData(
                text: lines.join('\n'),
              ));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('${lines.length} lines copied',
                      style: TextStyle(fontFamily: 'monospace')),
                  duration: const Duration(seconds: 2),
                  backgroundColor: c.background,
                ),
              );
            },
          ),
          // Clear
          IconButton(
            icon: Icon(Icons.delete_outline, color: c.label, size: 18),
            tooltip: 'Clear log',
            onPressed: () {
              RadarLogger.clear();
              setState(() {});
            },
          ),
        ],
      ),
      body: lines.isEmpty
          ? Center(
              child: Text(
                'No log entries yet.\nEnable debug logging and wait for a data refresh.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.grid,
                  fontSize: 11,
                  fontFamily: 'monospace',
                  height: 1.6,
                ),
              ),
            )
          : ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(8),
              itemCount: lines.length,
              itemBuilder: (context, i) {
                final line = lines[i];
                final colour = _lineColour(line, c);
                return SelectableText(
                  line,
                  style: TextStyle(
                    color: colour,
                    fontSize: 10,
                    fontFamily: 'monospace',
                    height: 1.5,
                  ),
                );
              },
            ),
    );
  }

  Color _lineColour(String line, ThemeColours c) {
    if (line.contains('[OpenSky]'))  return c.sweep;
    if (line.contains('[AirLabs]'))  return c.target;
    if (line.contains('[Route]'))    return c.label;
    if (line.contains('error') || line.contains('Error')) return Colors.red.shade300;
    if (line.contains('✓') || line.contains('acquired')) return Colors.green.shade300;
    return c.grid;
  }
}

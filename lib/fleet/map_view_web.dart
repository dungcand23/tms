import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'fleet_config.dart';

class MapView extends StatefulWidget {
  final Map<String, dynamic>? payload;
  const MapView({super.key, this.payload});

  @override
  State<MapView> createState() => _MapViewWebState();
}

class _MapViewWebState extends State<MapView> {
  static const String _viewType = 'here-map-iframe';
  static bool _registered = false;
  static web.HTMLIFrameElement? _iframe;

  Timer? _pump;
  String? _lastSent;

  @override
  void initState() {
    super.initState();
    if (!_registered) {
      _registered = true;
      ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
        final iframe = web.HTMLIFrameElement()
          ..src = 'assets/lib/fleet/assets/map_here.html'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.border = 'none'
          ..allow = 'geolocation';
        _iframe = iframe;
        return iframe;
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startPump();
    });
  }

  @override
  void dispose() {
    _pump?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.payload != oldWidget.payload) {
      _sendPayload();
    }
  }

  void _startPump() {
    int tick = 0;
    _pump = Timer.periodic(const Duration(milliseconds: 200), (t) {
      tick++;
      _sendPayload();
      if (tick > 30) t.cancel();
    });
  }

  void _sendPayload() {
    if (_iframe == null || widget.payload == null) return;
    final json = jsonEncode({
      ...widget.payload!,
      'hereApiKey': FleetConfig.hereApiKey,
    });
    if (json == _lastSent) return;
    _lastSent = json;

    if (kDebugMode) {
      final markers = widget.payload?['markers'];
      debugPrint('[Fleet] Send to iframe: ${markers is List ? markers.length : 0} markers');
    }

    _iframe!.contentWindow?.postMessage(json.toJS, '*'.toJS);
  }

  @override
  Widget build(BuildContext context) {
    return const HtmlElementView(viewType: _viewType);
  }
}

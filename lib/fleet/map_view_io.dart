import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart';

import 'fleet_config.dart';

class MapView extends StatelessWidget {
  final Map<String, dynamic>? payload;

  const MapView({
    super.key,
    this.payload,
  });

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      return _MapViewWindows(payload: payload);
    }

    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return _MapViewNative(payload: payload);
    }

    return Container(
      color: Colors.grey.shade300,
      alignment: Alignment.center,
      child: const Text(
        'Map hiện chưa hỗ trợ nền tảng này.\n'
        'Hãy dùng Windows desktop, Chrome hoặc Android/iOS.',
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _MapViewNative extends StatefulWidget {
  final Map<String, dynamic>? payload;

  const _MapViewNative({this.payload});

  @override
  State<_MapViewNative> createState() => _MapViewNativeState();
}

class _MapViewNativeState extends State<_MapViewNative> {
  late final WebViewController _controller;
  bool _pageLoaded = false;
  String? _lastPayloadJson;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageLoaded = true;
            if (FleetConfig.hereApiKey.isNotEmpty) {
              _controller.runJavaScript(
                'try { window.setHereApiKey(${jsonEncode(FleetConfig.hereApiKey)}); } catch(e) {}',
              );
            }
            _sendUpdate(force: true);
          },
        ),
      )
      ..loadFlutterAsset('lib/fleet/assets/map_here.html');
  }

  void _sendUpdate({required bool force}) {
    if (!_pageLoaded) return;
    if (widget.payload == null) return;

    final payloadJson = jsonEncode(widget.payload);
    if (!force && payloadJson == _lastPayloadJson) return;
    _lastPayloadJson = payloadJson;

    _controller.runJavaScript(
      'try { window.updateMap(${jsonEncode(payloadJson)}); } catch(e) {}',
    );
  }

  @override
  void didUpdateWidget(covariant _MapViewNative oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.payload != oldWidget.payload) {
      _sendUpdate(force: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return WebViewWidget(controller: _controller);
  }
}

class _MapViewWindows extends StatefulWidget {
  final Map<String, dynamic>? payload;

  const _MapViewWindows({this.payload});

  @override
  State<_MapViewWindows> createState() => _MapViewWindowsState();
}

class _MapViewWindowsState extends State<_MapViewWindows> {
  final WebviewController _controller = WebviewController();

  StreamSubscription<LoadingState>? _loadingSub;
  StreamSubscription<WebErrorStatus>? _errorSub;

  bool _isInitializing = true;
  bool _controllerInitialized = false;
  bool _pageReady = false;
  String? _errorText;
  String? _lastPayloadJson;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant _MapViewWindows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.payload != oldWidget.payload) {
      unawaited(_sendPayload(force: false));
    }
  }

  Future<void> _init() async {
    setState(() {
      _isInitializing = true;
      _controllerInitialized = false;
      _errorText = null;
    });

    try {
      final version = await WebviewController.getWebViewVersion();
      if (version == null || version.trim().isEmpty) {
        if (!mounted) return;
        setState(() {
          _isInitializing = false;
          _controllerInitialized = false;
          _errorText =
              'Máy Windows đang thiếu Microsoft Edge WebView2 Runtime. Cần cài WebView2 rồi chạy lại app.';
        });
        return;
      }

      await _controller.initialize();
      await _controller.ready;
      await _controller.setBackgroundColor(Colors.white);
      await _controller.addScriptToExecuteOnDocumentCreated(
        'window.HERE_API_KEY = ${jsonEncode(FleetConfig.hereApiKey)};'
        'window.HERE_DEBUG = false;',
      );

      _loadingSub = _controller.loadingState.listen((state) {
        if (state == LoadingState.navigationCompleted) {
          _pageReady = true;
          if (mounted) {
            setState(() {
              _isInitializing = false;
            });
          }
          unawaited(_sendPayload(force: true));
        }
      });

      _errorSub = _controller.onLoadError.listen((_) {
        if (!mounted) return;
        setState(() {
          _errorText = 'Không tải được WebView2/HERE map. Kiểm tra mạng hoặc WebView2 Runtime.';
          _isInitializing = false;
        });
      });

      final html = await rootBundle.loadString('lib/fleet/assets/map_here.html');
      await _controller.loadStringContent(html);

      if (!mounted) return;
      setState(() {
        _controllerInitialized = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _controllerInitialized = false;
        _errorText = 'Không khởi tạo được bản đồ Windows. $e';
      });
    }
  }

  Future<void> _sendPayload({required bool force}) async {
    if (!_pageReady) return;
    if (widget.payload == null) return;

    final payloadJson = jsonEncode(widget.payload);
    if (!force && payloadJson == _lastPayloadJson) return;
    _lastPayloadJson = payloadJson;

    try {
      await _controller.executeScript(
        'window.updateMap(${jsonEncode(payloadJson)});',
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _loadingSub?.cancel();
    _errorSub?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_errorText != null) {
      return _WindowsMapErrorView(
        message: _errorText!,
        hasApiKey: FleetConfig.hasHereApiKey,
      );
    }

    if (!_controllerInitialized) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      children: [
        Positioned.fill(child: Webview(_controller)),
        if (_isInitializing)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x11FFFFFF),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }
}

class _WindowsMapErrorView extends StatelessWidget {
  final String message;
  final bool hasApiKey;

  const _WindowsMapErrorView({
    required this.message,
    required this.hasApiKey,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      color: const Color(0xFFF7F8FA),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE0E3E7)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x12000000),
                blurRadius: 20,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: DefaultTextStyle(
              style: theme.textTheme.bodyMedium ?? const TextStyle(fontSize: 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.map_outlined),
                      const SizedBox(width: 10),
                      Text(
                        'Bản đồ Windows chưa sẵn sàng',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(message),
                  const SizedBox(height: 12),
                  Text(
                    hasApiKey
                        ? 'HERE API key đã có trong app. Nếu vẫn lỗi, ưu tiên kiểm tra WebView2 Runtime.'
                        : 'App đang thiếu HERE API key.',
                  ),
                  const SizedBox(height: 12),
                  const Text('Sau khi cài xong, chạy lại bằng: flutter run -d windows'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

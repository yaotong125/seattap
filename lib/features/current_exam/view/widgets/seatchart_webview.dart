import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/theme/app_colors.dart';
import '../../model/seatchart_bridge_payload.dart';
import '../../model/sprint2_models.dart';

/// Default production Vercel deployment hosting SeatTap's TypeScript `seatchart` seat map.
const String kDefaultSeatMapWebUrl = 'https://seattap-seatmap-web.vercel.app';

/// Builds the live Vercel seat-map URL with initial venue geometry hints.
Uri buildSeatMapWebUri({
  required String baseUrl,
  required Venue venue,
  String? examId,
}) {
  final base = Uri.parse(baseUrl);
  final aisles = venue.effectiveAisles;
  return base.replace(
    queryParameters: {
      ...base.queryParameters,
      'mode': 'webview',
      if (examId != null && examId.isNotEmpty) 'examId': examId,
      'type': venue.type.wireValue,
      'rows': '${venue.row}',
      'cols': '${venue.column}',
      'aisle': '${aisles.isNotEmpty ? aisles.first : venue.aisle}',
      if (aisles.isNotEmpty) 'aisles': aisles.join(','),
      if (venue.building.isNotEmpty) 'building': venue.building,
      if (venue.hall.isNotEmpty) 'hall': venue.hall,
    },
  );
}

/// Formats the JavaScript invocation that pushes a serialized [SeatMapBridgeState]
/// snapshot into `window.SeatTapBridge.updateState(...)`.
String buildSeatMapBridgeUpdateScript(SeatMapBridgeState state) {
  // Double-encode as a JSON string literal so arbitrary characters in student names
  // can never break JavaScript syntax.
  final jsStringLiteral = jsonEncode(state.toJsonString());
  return 'if (window.SeatTapBridge && typeof window.SeatTapBridge.updateState === "function") { '
      'window.SeatTapBridge.updateState($jsStringLiteral); '
      '}';
}

/// Formats the JavaScript invocation that resets the WebView seat-map zoom & pan
/// back to its fitted default transform (`window.SeatTapBridge.resetView()`).
String buildSeatMapBridgeResetViewScript() {
  return 'if (window.SeatTapBridge && typeof window.SeatTapBridge.resetView === "function") { '
      'window.SeatTapBridge.resetView(); '
      '}';
}

/// Live `webview_flutter` wrapper viewing the Vercel-deployed TypeScript `seatchart`
/// seat map and synchronizing seat selections bidirectionally with Flutter's MVVM layer.
class SeatchartWebView extends StatefulWidget {
  const SeatchartWebView({
    super.key,
    required this.venue,
    required this.bySeat,
    required this.selectedSeats,
    required this.searchQuery,
    required this.onSeatTap,
    this.onSelectionChanged,
    this.onLoadFailed,
    this.baseUrl = kDefaultSeatMapWebUrl,
    this.examId,
  });

  final Venue venue;
  final Map<String, ExamAttendance> bySeat;
  final List<String> selectedSeats;
  final String searchQuery;
  final ValueChanged<String> onSeatTap;
  final ValueChanged<List<String>>? onSelectionChanged;
  final VoidCallback? onLoadFailed;
  final String baseUrl;
  final String? examId;

  /// True when the active Flutter runtime provides a native [WebViewPlatform]
  /// (Android / iOS). False in headless `flutter test` runs without a mock platform.
  static bool get isPlatformSupported => WebViewPlatform.instance != null;

  @override
  State<SeatchartWebView> createState() => _SeatchartWebViewState();
}

class _SeatchartWebViewState extends State<SeatchartWebView> {
  WebViewController? _controller;
  bool _pageReady = false;
  String _lastSentPayload = '';

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  @override
  void didUpdateWidget(covariant SeatchartWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.baseUrl != widget.baseUrl) {
      _pageReady = false;
      _lastSentPayload = '';
      _loadUrl();
      return;
    }
    _pushStateToWebView();
  }

  void _initWebView() {
    if (!SeatchartWebView.isPlatformSupported) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onLoadFailed?.call();
      });
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.white)
      ..addJavaScriptChannel(
        'SeatTapChannel',
        onMessageReceived: (JavaScriptMessage msg) => _handleJsMessage(msg.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            final allowedHost = Uri.tryParse(widget.baseUrl)?.host ?? '';
            final targetUri = Uri.tryParse(request.url);
            if (request.url == 'about:blank' ||
                (targetUri != null &&
                    targetUri.scheme == 'https' &&
                    targetUri.host == allowedHost)) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _pageReady = true);
            _pushStateToWebView(force: true);
          },
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame ?? true) {
              if (mounted) widget.onLoadFailed?.call();
            }
          },
        ),
      );

    _controller = controller;
    _loadUrl();
  }

  void _loadUrl() {
    final ctrl = _controller;
    if (ctrl == null) return;
    final uri = buildSeatMapWebUri(
      baseUrl: widget.baseUrl,
      venue: widget.venue,
      examId: widget.examId,
    );
    ctrl.loadRequest(uri);
  }

  void _handleJsMessage(String raw) {
    final event = SeatMapBridgeEvent.tryParse(raw);
    if (event == null || !mounted) return;
    switch (event) {
      case SeatMapBridgeReadyEvent():
        if (!_pageReady) setState(() => _pageReady = true);
        _pushStateToWebView(force: true);
      case SeatMapBridgeSeatTapEvent(:final seatCode):
        if (widget.onSelectionChanged == null) {
          widget.onSeatTap(seatCode);
        }
      case SeatMapBridgeSelectionChangedEvent(:final selectedSeats):
        if (widget.onSelectionChanged != null) {
          widget.onSelectionChanged!(selectedSeats);
        }
      case SeatMapBridgeViewportChangedEvent():
        // Handled natively by the WebView's Option A Smart Reveal Reset View button.
        break;
    }
  }

  void _pushStateToWebView({bool force = false}) {
    final ctrl = _controller;
    if (ctrl == null || !_pageReady) return;
    final state = SeatMapBridgeState.fromDomain(
      venue: widget.venue,
      bySeat: widget.bySeat,
      selectedSeats: widget.selectedSeats,
      searchQuery: widget.searchQuery,
    );
    final serialized = state.toJsonString();
    if (!force && serialized == _lastSentPayload) return;
    _lastSentPayload = serialized;
    ctrl.runJavaScript(buildSeatMapBridgeUpdateScript(state));
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    if (ctrl == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: ctrl),
        if (!_pageReady)
          const ColoredBox(
            color: AppColors.white,
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}

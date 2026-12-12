import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/ebook_download.dart';

/// Serves the official eBook open path locally: pdf.js in a WebView, after the
/// PDF has already been downloaded in full. One page is rasterized at a time
/// (see assets/ebook/pdfjs/viewer.html).
class EbookPdfJsView extends StatefulWidget {
  const EbookPdfJsView({
    super.key,
    required this.pdfPath,
    required this.onReady,
    required this.onPage,
    required this.onError,
  });

  final String pdfPath;
  final void Function(int pageCount) onReady;
  final void Function(int page) onPage;
  final void Function(String message) onError;

  @override
  State<EbookPdfJsView> createState() => EbookPdfJsViewState();
}

class EbookPdfJsViewState extends State<EbookPdfJsView> {
  HttpServer? _server;
  WebViewController? _ctl;
  bool _ready = false;
  int? _pendingPage;
  final Map<String, Uint8List> _assets = {};

  static const _files = {
    '/': 'assets/ebook/pdfjs/viewer.html',
    '/viewer.html': 'assets/ebook/pdfjs/viewer.html',
    '/pdf.min.js': 'assets/ebook/pdfjs/pdf.min.js',
    '/pdf.worker.min.js': 'assets/ebook/pdfjs/pdf.worker.min.js',
  };

  Future<void> goToPage(int page1) async {
    if (_ctl == null) return;
    if (!_ready) {
      _pendingPage = page1;
      return;
    }
    await _ctl!.runJavaScript('goToPage($page1)');
  }

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.autoCompress = false;
      _server = server;
      server.listen(_handle, onError: (Object _) {});
      final ctl = WebViewController();
      await ctl.setJavaScriptMode(JavaScriptMode.unrestricted);
      await ctl.setBackgroundColor(const Color(0xFFFFFDF8));
      await ctl.addJavaScriptChannel('Host', onMessageReceived: (m) => _onMsg(m.message));
      await ctl.setNavigationDelegate(NavigationDelegate(
        onWebResourceError: (e) {
          if (!_ready) widget.onError(e.description);
        },
      ));
      await ctl.loadRequest(Uri.parse('http://127.0.0.1:${server.port}/viewer.html'));
      if (!mounted) {
        await server.close(force: true);
        return;
      }
      setState(() => _ctl = ctl);
    } catch (e) {
      if (mounted) widget.onError(e.toString());
    }
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      final path = req.uri.path;
      if (path == '/book.pdf') {
        final f = File(widget.pdfPath);
        if (!f.existsSync()) {
          req.response.statusCode = 404;
          return;
        }
        final len = f.lengthSync();
        if (len > kEbookMaxBytes) {
          req.response.statusCode = 413;
          return;
        }
        req.response.headers.contentType = ContentType('application', 'pdf');
        req.response.headers.contentLength = len;
        req.response.headers.set('Cache-Control', 'no-store');
        await req.response.addStream(f.openRead());
        return;
      }
      final asset = _files[path];
      if (asset == null) {
        req.response.statusCode = 404;
        return;
      }
      var bytes = _assets[asset];
      if (bytes == null) {
        final data = await rootBundle.load(asset);
        bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        _assets[asset] = bytes;
      }
      req.response.headers.contentType = path.endsWith('.js')
          ? ContentType('application', 'javascript', charset: 'utf-8')
          : ContentType('text', 'html', charset: 'utf-8');
      req.response.headers.contentLength = bytes.length;
      req.response.headers.set('Cache-Control', 'public, max-age=86400');
      req.response.add(bytes);
    } catch (_) {
      try {
        req.response.statusCode = 500;
      } catch (_) {}
    } finally {
      try {
        await req.response.close();
      } catch (_) {}
    }
  }

  void _onMsg(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final type = m['type'];
      if (type == 'ready') {
        _ready = true;
        widget.onReady((m['pageCount'] as num).toInt());
        final pending = _pendingPage;
        if (pending != null) {
          _pendingPage = null;
          goToPage(pending);
        }
      } else if (type == 'page') {
        widget.onPage((m['page'] as num).toInt());
      } else if (type == 'error') {
        widget.onError(m['message']?.toString() ?? 'error');
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    final s = _server;
    _server = null;
    s?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctl = _ctl;
    if (ctl == null) return const ColoredBox(color: Color(0xFFFFFDF8));
    // Every finger belongs to the page: pdf.js zooms / pans it, no Flutter recogniser may steal a pinch.
    return WebViewWidget(
      controller: ctl,
      gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
    );
  }
}

import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

final Set<String> _registered = {};

/// An `<iframe>` showing [url] (a PDF, a YouTube embed). Nothing is stored or reported.
class WebFrame extends StatelessWidget {
  const WebFrame({super.key, required this.url, required this.viewType});
  final String url;
  final String viewType;

  @override
  Widget build(BuildContext context) {
    final type = 'granth-frame-$viewType';
    if (_registered.add(type)) {
      ui_web.platformViewRegistry.registerViewFactory(type, (int id) {
        final f = web.HTMLIFrameElement()
          ..src = url
          ..allowFullscreen = true
          // YouTube error 153: the embed needs the page's origin as referrer (no-referrer broke it).
          ..referrerPolicy = 'strict-origin-when-cross-origin'
          ..allow = 'accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share; fullscreen';
        f.style
          ..border = '0'
          ..width = '100%'
          ..height = '100%';
        return f;
      });
    }
    return HtmlElementView(viewType: type);
  }
}

/// Phone / tablet browser (they do not show PDFs inside an iframe).
bool isMobileBrowser() {
  try {
    return RegExp('Android|iPhone|iPad|iPod|Mobile', caseSensitive: false).hasMatch(web.window.navigator.userAgent);
  } catch (_) {
    return false;
  }
}

import 'package:flutter/widgets.dart';

/// Non-web stand-in for the web build's `<iframe>` view.
class WebFrame extends StatelessWidget {
  const WebFrame({super.key, required this.url, required this.viewType});
  final String url;
  final String viewType;

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// Native builds: never a browser.
bool isMobileBrowser() => false;

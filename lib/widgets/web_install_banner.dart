/// Dec 13 (Goutam): web build only — a slim, dismissible top banner "Install from Play Store".
/// Never shown on Android or Windows. Dismissal is remembered in this browser (Store).
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../services/api.dart' show kPlayStoreUrl;
import '../services/file_actions.dart';
import '../services/storage.dart';
import '../theme/colors.dart';

class WebInstallBanner extends StatefulWidget {
  const WebInstallBanner({super.key, this.force = false});

  /// Tests: show it outside the web build.
  final bool force;
  static const kDismissed = 'granth-web-install-dismissed';
  @override
  State<WebInstallBanner> createState() => _WebInstallBannerState();
}

class _WebInstallBannerState extends State<WebInstallBanner> {
  late bool _hidden = Store.I.getString(WebInstallBanner.kDismissed) == '1';

  @override
  Widget build(BuildContext context) {
    if ((!kIsWeb && !widget.force) || _hidden) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('web-install-banner'),
      color: const Color(0xFF2B0F12),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: SafeArea(
        bottom: false,
        child: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/brand/app_icon.png', width: 30, height: 30, errorBuilder: (_, _, _) => const Icon(Icons.android_rounded, color: GColors.goldLight, size: 26))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('ग्रंथ प्रबंधन ऐप Play Store से इंस्टॉल करें', maxLines: 1, overflow: TextOverflow.ellipsis, style: GText.sans(size: 13, weight: FontWeight.w700, color: GColors.goldLight)),
              Text('Install Granth Prabandhan from Play Store', maxLines: 1, overflow: TextOverflow.ellipsis, style: GText.sans(size: 11, color: const Color(0xCCF6E2B3))),
            ]),
          ),
          const SizedBox(width: 6),
          TextButton(
            key: const ValueKey('web-install-open'),
            onPressed: () => FileActions.openUrl(kPlayStoreUrl),
            style: TextButton.styleFrom(backgroundColor: GColors.saffron, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12), minimumSize: const Size(0, 32), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: const Text('Install', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          IconButton(
            key: const ValueKey('web-install-close'),
            tooltip: 'बंद करें',
            onPressed: () {
              Store.I.setString(WebInstallBanner.kDismissed, '1');
              setState(() => _hidden = true);
            },
            icon: const Icon(Icons.close_rounded, color: GColors.goldLight, size: 20),
          ),
        ]),
      ),
    );
  }
}

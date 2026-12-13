/// Settings top card: the only way to download files for offline use.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../services/storage.dart';

import '../services/catalog_store.dart';
import '../theme/colors.dart';
import 'common.dart';

/// "App offline करें" — sits at the very top of Settings. Tapping starts a
/// cancellable download of every page needed offline. After that the card shows
/// status and the size on disk. Sync never starts this on its own.
class OfflineSettingsCard extends StatelessWidget {
  const OfflineSettingsCard({super.key});

  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const WebOfflineCard();
    final s = CatalogStore.I;
    return ListenableBuilder(
      listenable: Listenable.merge([s, s.progress]),
      builder: (context, _) {
        final on = CatalogStore.offlineModeOn();
        final u = s.progress.value;
        final running = on && (u.running || u.checking);
        final total = u.total > 0 ? u.total : s.allPages;
        final done = u.done;
        final size = CatalogStore.offlineBytes();
        final ready = on && !running && total > 0 && done >= total && !u.lowSpace;
        final String status;
        if (!on) {
          status = 'ऑनलाइन देखने के लिए कुछ डाउनलोड नहीं होता। ऑफ़लाइन पढ़ने के लिए एक बार यहाँ टैप करें।';
        } else if (running) {
          status = u.checking ? 'सेव हुए पेज जाँचे जा रहे हैं…' : 'डाउनलोड हो रहा है… $done${total > 0 ? ' / $total' : ''} पेज';
        } else if (u.lowSpace) {
          status = 'फ़ोन में जगह कम है। कुछ पेज सेव नहीं हुए।';
        } else if (ready) {
          status = 'ऑफ़लाइन तैयार · ${formatSize(size)}';
        } else if (on && total > 0) {
          status = 'आंशिक ऑफ़लाइन · $done / $total पेज · ${formatSize(size)}';
        } else {
          status = 'ऑफ़लाइन चालू · ${formatSize(size)}';
        }
        return Container(
          key: const ValueKey('set-offline-card'),
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: themedSurface(BoxDecoration(
            color: GColors.paper,
            border: Border.all(color: GColors.gold.withValues(alpha: 0.45)),
            borderRadius: BorderRadius.circular(14),
          )),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              IconBox(tone: Tone.saffron, icon: 'folder-down', size: 40, radius: 12, iconSize: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text('App offline करें', style: GText.sans(size: 16, weight: FontWeight.w800, color: GColors.maroon, height: 1.25)),
              ),
            ]),
            const SizedBox(height: 8),
            Text(status, key: const ValueKey('set-offline-status'), style: GText.sans(size: 13, color: GColors.text, height: 1.4)),
            if (running && total > 0) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  key: const ValueKey('set-offline-progress'),
                  value: (done / total).clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: GColors.creamDark,
                  valueColor: const AlwaysStoppedAnimation(GColors.saffron),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (running)
                Pill(key: const ValueKey('set-offline-cancel'), direct: true, icon: 'x', label: 'रद्द करें', tone: PillTone.maroon, onTap: () => CatalogStore.I.stopSave())
              else
                Pill(
                  key: const ValueKey('set-offline-start'),
                  direct: true,
                  icon: 'folder-down',
                  label: on ? (ready ? 'फिर से जाँचें' : 'जारी रखें') : 'App offline करें',
                  tone: PillTone.maroon,
                  onTap: () => CatalogStore.I.startOfflineDownload(),
                ),
            ]),
          ]),
        );
      },
    );
  }
}

/// Web build (Dec 13): "App offline करें" keeps the whole catalog (विषय, ग्रंथ, प्रमाण) and the
/// settings in the browser (localStorage), so the web app opens and lists everything without
/// internet after one sync. Pictures load from the network when online.
class WebOfflineCard extends StatefulWidget {
  const WebOfflineCard({super.key});
  @override
  State<WebOfflineCard> createState() => _WebOfflineCardState();
}

class _WebOfflineCardState extends State<WebOfflineCard> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: CatalogStore.I,
        builder: (context, _) {
          final s = CatalogStore.I;
          final on = CatalogStore.offlineModeOn();
          final chars = Store.I.webSavedChars();
          final at = s.syncedAt;
          final when = at == null ? '' : _ago(DateTime.fromMillisecondsSinceEpoch(at));
          final counts = '${s.topics.length} विषय · ${s.granths.length} ग्रंथ · ${s.pramans.length} प्रमाण';
          final status = !on
              ? 'एक बार टैप करें: पूरा डेटा इस ब्राउज़र में सेव होगा और बिना इंटरनेट भी ऐप खुलेगा।'
              : chars > 0
                  ? 'ऑफ़लाइन तैयार · $counts · ${OfflineSettingsCard.formatSize(chars * 2)}${when.isEmpty ? '' : ' · आख़िरी सिंक $when'}'
                  : 'ऑफ़लाइन चालू · सिंक हो रहा है…';
          return Container(
            key: const ValueKey('set-offline-card'),
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: themedSurface(BoxDecoration(
              color: GColors.paper,
              border: Border.all(color: GColors.gold.withValues(alpha: 0.45)),
              borderRadius: BorderRadius.circular(14),
            )),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                IconBox(tone: Tone.saffron, icon: 'folder-down', size: 40, radius: 12, iconSize: 20),
                const SizedBox(width: 12),
                Expanded(child: Text('App offline करें', style: GText.sans(size: 16, weight: FontWeight.w800, color: GColors.maroon, height: 1.25))),
              ]),
              const SizedBox(height: 8),
              Text(status, key: const ValueKey('set-offline-status'), style: GText.sans(size: 13, color: GColors.text, height: 1.4)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Pill(
                  key: const ValueKey('set-offline-start'),
                  direct: true,
                  icon: on ? 'refresh-cw' : 'folder-down',
                  label: on ? 'फिर से सिंक करें' : 'App offline करें',
                  tone: PillTone.maroon,
                  onTap: () async {
                    await Store.I.setString(Store.kOfflineMode, '1');
                    await CatalogStore.I.manualSync();
                  },
                ),
                if (on)
                  Pill(
                    key: const ValueKey('set-offline-off'),
                    direct: true,
                    icon: 'x',
                    label: 'ऑफ़लाइन बंद करें',
                    onTap: () async {
                      await Store.I.setString(Store.kOfflineMode, '0');
                      if (mounted) setState(() {});
                    },
                  ),
              ]),
            ]),
          );
        },
      );

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'अभी';
    if (d.inHours < 1) return '${d.inMinutes} मिनट पहले';
    if (d.inDays < 1) return '${d.inHours} घंटे पहले';
    return '${d.inDays} दिन पहले';
  }
}

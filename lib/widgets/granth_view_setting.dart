import '../util/io.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/firebase_bridge.dart';
import '../services/remote_config.dart';
import '../services/storage.dart';
import '../theme/colors.dart';
import 'common.dart';
import 'overlays.dart';
import 'remote_media.dart';
import '../services/media_manifest.dart';

/// Legacy / signed-out store key (t368). Signed-in users use [granthViewStoreKey].
const granthViewKey = Store.kGranthView;

/// Account id for the once-only view choice: Firebase uid, else the signed-in email.
String? granthViewAccountId() {
  final uid = FirebaseBridge.I.uid;
  if (uid != null && uid.isNotEmpty) return uid;
  final email = FirebaseBridge.I.account?.email.trim() ?? '';
  if (email.isNotEmpty) return 'email:${email.toLowerCase()}';
  return null;
}

/// Per-account key, or [granthViewKey] when nobody is signed in (tests / pre-login).
String granthViewStoreKey([String? accountId]) {
  final id = accountId ?? granthViewAccountId();
  return id == null ? granthViewKey : '$granthViewKey:$id';
}

/// The saved folders/list choice for the current account, or null if they have never chosen.
/// A one-time migrate copies a pre-account device choice onto the first signed-in account.
String? storedGranthView() {
  final id = granthViewAccountId();
  if (id != null) {
    final v = Store.I.getString('$granthViewKey:$id');
    if (v != null) return v;
    final legacy = Store.I.getString(granthViewKey);
    if (legacy != null) {
      Store.I.setString('$granthViewKey:$id', legacy);
      Store.I.remove(granthViewKey);
      return legacy;
    }
    return null;
  }
  return Store.I.getString(granthViewKey);
}

/// Effective root Granth view: the account's saved choice wins, else the admin's default
/// (folders/list), else folders. The admin can no longer lock it.
String granthViewMode() {
  final s = storedGranthView();
  if (s == 'list' || s == 'folders') return s!;
  return RemoteConfig.I.uiGranthViewMode == 'list' ? 'list' : 'folders';
}

/// Bumped whenever the user changes the view in Settings / the filter sheet (the root rebuilds).
final ValueNotifier<int> granthViewChanged = ValueNotifier(0);

/// Saves the user's view (`folders` / `list`).
Future<void> setGranthView(String mode) async {
  await Store.I.setString(granthViewStoreKey(), mode == 'list' ? 'list' : 'folders');
  granthViewChanged.value++;
}

/// The view is never locked any more (the admin value is only the default).
bool granthViewForced() => false;

/// The two pills "फ़ोल्डर" / "एक सूची" (Settings → ग्रंथ दृश्य, and the search bar's filter sheet).
List<Widget> granthViewPills({VoidCallback? after}) {
  final mode = granthViewMode();
  final locked = granthViewForced();
  return [
    for (final (id, label, icon) in const [('folders', 'फ़ोल्डर (श्रेणियाँ)', 'folder-open'), ('list', 'एक सूची (सभी ग्रंथ)', 'library')])
      Pill(
        key: ValueKey('set-granth-view-$id'),
        direct: true,
        icon: icon,
        label: label,
        enabled: !locked,
        tone: mode == id ? PillTone.maroon : PillTone.plain,
        onTap: locked
            ? null
            : () async {
                await setGranthView(id);
                after?.call();
              },
      ),
  ];
}

/// t430: the chooser / Settings loops are real scrolling previews of the two views — the
/// religion folders (फ़ोल्डर — श्रेणियों में) and the single list (सभी ग्रंथ — एक सूची में),
/// recorded from the app itself (CP6: real religion folders and the real सभी ग्रंथ list with
/// their covers, eased down-and-back scroll so the 8 s loop has no seam; 1.3:1 like the tile,
/// H.264 30 fps, muted, < 420 KB each). The admin may replace them with media-manifest videos of placement
/// `chooser_folders` / `chooser_list` (a failing URL falls back to the bundled clip). Placement
/// `settings` is a general Settings background and is NOT used here.
const Map<String, String> kGranthViewVideoAsset = {
  'folders': 'assets/brand/video/chooser_folders.mp4',
  'list': 'assets/brand/video/chooser_list.mp4',
};

/// First frame of each clip, shown immediately so the tile is never black while the
/// player starts (and if the decoder is dropped for a moment).
const Map<String, String> kGranthViewPosterAsset = {
  'folders': 'assets/brand/video/chooser_folders_poster.jpg',
  'list': 'assets/brand/video/chooser_list_poster.jpg',
};

ManifestVideo? granthViewVideoOverride(String mode) => MediaManifest.I.videoFor(mode == 'list' ? 'chooser_list' : 'chooser_folders');

bool get _chooserInTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

Widget _posterOr(String mode, Widget fallback) {
  final p = kGranthViewPosterAsset[mode == 'list' ? 'list' : 'folders'];
  if (p == null || _chooserInTest) return fallback;
  return Stack(fit: StackFit.expand, children: [
    Image.asset(p, key: ValueKey('granth-view-poster-$mode'), fit: BoxFit.contain, alignment: Alignment.center, filterQuality: FilterQuality.medium, gaplessPlayback: true, errorBuilder: (_, _, _) => fallback),
  ]);
}

/// The looping video of a view option, with [fallback] (live miniature / icon) while it loads
/// or if the phone cannot play it.
class GranthViewVideo extends StatelessWidget {
  const GranthViewVideo({super.key, required this.mode, required this.fallback, this.radius = 10});
  final String mode;
  final Widget fallback;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final o = granthViewVideoOverride(mode);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: GColors.cream,
        child: LoopVideo(
          key: ValueKey('granth-view-video-$mode'),
          asset: kGranthViewVideoAsset[mode == 'list' ? 'list' : 'folders'],
          url: o?.url,
          fit: BoxFit.contain,
          // bundled previews loop; an admin clip follows its own `loop` (default: once + hold)
          loop: o?.loop ?? true,
          preview: true, // CP7: the scroll preview moves even with the app's animations off
          fallback: _posterOr(mode, fallback),
        ),
      ),
    );
  }
}

/// Settings → ग्रंथ दृश्य (t421: "setting me bhi video chale"): the two options as the same
/// looping videos as the chooser, each tappable, with its pill under it. Locked (greyed, no tap)
/// while the admin forces the view.
Widget granthViewVideoChoices({VoidCallback? after}) {
  final mode = granthViewMode();
  final locked = granthViewForced();
  final pills = granthViewPills(after: after);
  const ids = ['folders', 'list'];
  const icons = ['folder-open', 'library'];
  return SizedBox(
    key: const ValueKey('set-granth-view-videos'),
    width: double.infinity,
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < 2; i++) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Opacity(
              opacity: locked ? 0.6 : 1,
              child: Pressable(
                key: ValueKey('set-granth-view-video-${ids[i]}'),
                scale: kGrowScale,
                glow: BorderRadius.circular(14),
                onTap: locked
                    ? null
                    : () async {
                        await setGranthView(ids[i]);
                        after?.call();
                      },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: mode == ids[i] ? GColors.maroon : GColors.creamDark, width: mode == ids[i] ? 3 : 1),
                    boxShadow: mode == ids[i] ? [BoxShadow(color: GColors.maroon.withValues(alpha: 0.32), blurRadius: 8, offset: const Offset(0, 1))] : null,
                  ),
                  child: AspectRatio(
                    aspectRatio: 1.3,
                    child: GranthViewVideo(
                      mode: ids[i],
                      radius: 11,
                      fallback: Center(child: IconBox(tone: Tone.maroon, icon: icons[i], size: 52, radius: 14, iconSize: 26)),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(alignment: Alignment.center, child: pills[i]),
          ]),
        ),
      ],
    ]),
  );
}

/// Settings heading of the block.
String granthViewTitle() => granthViewForced() ? 'ग्रंथ दृश्य · एडमिन द्वारा नियंत्रित (Managed by admin)' : 'ग्रंथ दृश्य (Granth टैब)';

/// The search bar's filter button: change the view right there.
Future<void> showGranthViewSheet(BuildContext context) => showPop<void>(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => SheetCard(key: const ValueKey('granth-view-sheet'), children: [
          Text(granthViewTitle(), style: GText.sans(size: 17, weight: FontWeight.w700, color: GColors.maroon)),
          const SizedBox(height: 10),
          // t478: the same real सभी ग्रंथ / फ़ोल्डर videos as Settings and the first-time question.
          granthViewVideoChoices(after: () {
            set(() {});
            Navigator.of(ctx).pop();
          }),
          const SizedBox(height: 10),
          Text('यह सेटिंग्स में भी बदल सकते हैं।', style: GText.sans(size: 12.5, color: GColors.muted)),
        ]),
      ),
    );


/// Always-available folder / list switch next to the Granth search bar.
/// Persists the choice (same per-account key as the first-run chooser). Disabled
/// only when the admin forces `ui.granth_view_mode`.
class GranthViewToggle extends StatelessWidget {
  const GranthViewToggle({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: granthViewChanged,
      builder: (context, _, _) {
        final forced = granthViewForced();
        final mode = granthViewMode();
        final list = mode == 'list';
        return Semantics(
          button: true,
          enabled: !forced,
          label: list ? 'सूची दृश्य — फ़ोल्डर पर जाएँ' : 'फ़ोल्डर दृश्य — सूची पर जाएँ',
          child: Pressable(
            key: const ValueKey('granth-view-toggle'),
            onTap: forced
                ? null
                : () {
                    setGranthView(list ? 'folders' : 'list');
                  },
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: GColors.paper,
                border: Border.all(color: GColors.maroon.withValues(alpha: 0.45)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: GIcon(list ? 'library' : 'folder-open', size: 20, color: GColors.maroon),
            ),
          ),
        );
      },
    );
  }
}

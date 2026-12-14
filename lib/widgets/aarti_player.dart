import 'dart:async';
import '../util/io.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../services/content_manifest.dart';
import '../services/media_manifest.dart';
import '../theme/ios_transitions.dart';

/// Official Bhakti Bodh MP3s from https://www.jagatgururampalji.org/hi/audio-satsang/bhaktibodh-mp3/
class Aarti {
  const Aarti(this.id, this.title, this.time, {this.asset, this.streamUrl, this.youtubeUrl});
  final String id;
  final String title;
  final String time;
  final String? asset;
  final String? streamUrl;
  final String? youtubeUrl;
}

const kManglacharanAsset = 'assets/brand/aarti/manglacharan.m4a';
const kGurujiName = 'संत रामपाल जी महाराज';

const kAartiStreamUrl = {
  'nitya_niyam': 'https://www.jagatgururampalji.org/bhakti%20bodh/Nitayniyam.mp3',
  'asur_nikandan': 'https://www.jagatgururampalji.org/bhakti%20bodh/Asurnikandanrameni.mp3',
  'sandhya_aarti': 'https://www.jagatgururampalji.org/bhakti%20bodh/Sandhyaaarti.mp3',
  // aliases for older slot ids
  'morning': 'https://www.jagatgururampalji.org/bhakti%20bodh/Nitayniyam.mp3',
  'noon': 'https://www.jagatgururampalji.org/bhakti%20bodh/Asurnikandanrameni.mp3',
  'evening': 'https://www.jagatgururampalji.org/bhakti%20bodh/Sandhyaaarti.mp3',
};

const kAartiYoutubeUrl = {
  'manglacharan': 'https://youtu.be/wqlb4C68xOI?si=lsSs-DJPEOBFPbVt',
  'nitya_niyam': 'https://www.youtube.com/watch?v=PioAYDK880A',
  'asur_nikandan': 'https://www.youtube.com/watch?v=_gm-NcYHCls',
  'sandhya_aarti': 'https://www.youtube.com/watch?v=F0VPL-SWHUE',
  'morning': 'https://www.youtube.com/watch?v=PioAYDK880A',
  'noon': 'https://www.youtube.com/watch?v=_gm-NcYHCls',
  'evening': 'https://www.youtube.com/watch?v=F0VPL-SWHUE',
};

const kAartis = [
  Aarti('manglacharan', 'मंगलाचरण', 'प्रातः', asset: kManglacharanAsset, youtubeUrl: 'https://youtu.be/wqlb4C68xOI?si=lsSs-DJPEOBFPbVt'),
  Aarti('nitya_niyam', 'नित्य नियम', 'प्रातः', streamUrl: 'https://www.jagatgururampalji.org/bhakti%20bodh/Nitayniyam.mp3', youtubeUrl: 'https://www.youtube.com/watch?v=PioAYDK880A'),
  Aarti('asur_nikandan', 'असुर निकंदन रमैणी', 'दोपहर', streamUrl: 'https://www.jagatgururampalji.org/bhakti%20bodh/Asurnikandanrameni.mp3', youtubeUrl: 'https://www.youtube.com/watch?v=_gm-NcYHCls'),
  Aarti('sandhya_aarti', 'संध्या आरती', 'सायं', streamUrl: 'https://www.jagatgururampalji.org/bhakti%20bodh/Sandhyaaarti.mp3', youtubeUrl: 'https://www.youtube.com/watch?v=F0VPL-SWHUE'),
];

ManifestVideo? aartiVideo(String id) => MediaManifest.I.videoFor('aarti', target: id) ?? MediaManifest.I.videoFor('aarti', target: canonAartiId(id));

/// Admin `bhakti_bodh.aarti` when present, else the bundled मंगलाचरण + official streams.
List<Aarti> configuredAartis() {
  final byId = {for (final a in kAartis) a.id: a};
  for (final it in ContentManifest.I.aartiSlots()) {
    final id = canonAartiId(it.id);
    final prev = byId[id];
    final bundledFile = it.file == 'bundled:manglacharan' ? kManglacharanAsset : it.file;
    final asset = (bundledFile != null && bundledFile.startsWith('assets/'))
        ? bundledFile
        : (it.streamUrl == null && id == 'manglacharan' ? kManglacharanAsset : prev?.asset);
    byId[id] = Aarti(
      id,
      it.title.isNotEmpty ? it.title : (prev?.title ?? id),
      it.text.isNotEmpty ? it.text : (prev?.time ?? ''),
      asset: asset,
      streamUrl: it.streamUrl ?? prev?.streamUrl,
      youtubeUrl: it.youtubeUrl ?? prev?.youtubeUrl,
    );
  }
  final out = [for (final id in kAartiSlotIds) byId[id] ?? kAartis.firstWhere((a) => a.id == id)];
  for (final it in ContentManifest.I.bhaktiAudioItems()) {
    final id = canonAartiId(it.id);
    if (out.any((a) => a.id == id)) continue;
    out.add(Aarti(id, it.title, it.text, streamUrl: it.streamUrl ?? it.audio?.url, youtubeUrl: it.youtubeUrl));
  }
  return out;
}

/// Admin-set player image; null / empty means no photograph.
String? aartiPlayerArtwork() => ContentManifest.I.playerImageUrl;

Widget aartiArtImage({Key? key, BoxFit fit = BoxFit.contain}) {
  final url = aartiPlayerArtwork();
  if (url == null || url.isEmpty) {
    return DecoratedBox(
      key: key,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A2420), Color(0xFF1A1010)]),
      ),
    );
  }
  return Image.network(url, key: key, fit: fit, gaplessPlayback: true, errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF2A1816)));
}


Future<void> playAarti(BuildContext context, Aarti a) async {
  final v = aartiVideo(a.id);
  await AartiPlayback.I.load(a, overrideUrl: v?.url);
  if (!context.mounted) return;
  await Navigator.of(context).push(granthRoute(
    builder: (_) => AartiPlayerPage(key: ValueKey('aarti-player-${a.id}')),
  ));
}

// SRJM 2.0.6 Play Store audio-player card (light list + circular art + blue play).
const _white = Color(0xFFFFFFFF);
const _primary = Color(0xFF1E5BB8); // Play-listing player accent
const _maxTrack = Color(0x331E1E1E);
const _bgLight = Color(0xFFFFFFFF);
const _bg = Color(0xFFF7F8FA);
const _text = Color(0xFF1A1A1A);
const _subtitle = Color(0xFF7A7A7A);
const _miniBorder = Color(0xFFE8E8E8);

bool get _inTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

String formatSeconds(double s) {
  final n = s.isFinite ? s.round().clamp(0, 99 * 3600) : 0;
  final m = n ~/ 60;
  final r = (n % 60).toString().padLeft(2, '0');
  return '$m:$r';
}

enum AartiSourceKind { asset, network, none }

/// What the player opens for [a]: an admin video override (MediaManifest 'aarti' placement)
/// first, then the bundled file (मंगलाचरण is always bundled), then a stream. A stream URL never
/// replaces a bundled file; only an explicit admin override does.
({AartiSourceKind kind, String value}) aartiSource(Aarti a, {String? overrideUrl}) {
  if (overrideUrl != null && overrideUrl.isNotEmpty) return (kind: AartiSourceKind.network, value: overrideUrl);
  final asset = a.asset;
  if (asset != null && asset.isNotEmpty) return (kind: AartiSourceKind.asset, value: asset);
  final stream = a.streamUrl;
  if (stream != null && stream.isNotEmpty) return (kind: AartiSourceKind.network, value: stream);
  return (kind: AartiSourceKind.none, value: '');
}

/// Lives across the full player and the mini-player (same as SRJM's TrackPlayer session).
class AartiPlayback extends ChangeNotifier {
  AartiPlayback._();
  static final I = AartiPlayback._();

  VideoPlayerController? c;
  Aarti? current;
  String? overrideUrl;
  String? error;
  bool ready = false;
  bool failed = false;
  bool offline = false;
  bool repeat = false;
  bool shuffle = false;
  bool liked = false;
  bool fullOpen = false;
  bool _advancing = false;
  StreamSubscription<List<ConnectivityResult>>? _net;

  bool get playing => c?.value.isPlaying ?? false;
  bool get buffering => c != null && (c!.value.isBuffering || (!ready && !failed && !_inTest));
  Duration get pos => c != null && c!.value.isInitialized ? c!.value.position : Duration.zero;
  Duration get dur => c != null && c!.value.isInitialized && c!.value.duration > Duration.zero ? c!.value.duration : Duration.zero;
  bool get isStream => overrideUrl != null || (current?.asset == null && current?.streamUrl != null);
  bool get downloaded => current?.asset != null;

  Future<void> load(Aarti a, {String? overrideUrl}) async {
    if (current?.id == a.id && c != null && ready && this.overrideUrl == overrideUrl) {
      notifyListeners();
      return;
    }
    await _drop();
    current = a;
    this.overrideUrl = overrideUrl;
    error = null;
    failed = false;
    ready = false;
    notifyListeners();
    if (_inTest) return;
    final VideoPlayerController next;
    final src = aartiSource(a, overrideUrl: overrideUrl);
    if (src.kind == AartiSourceKind.network) {
      next = VideoPlayerController.networkUrl(Uri.parse(src.value));
    } else if (src.kind == AartiSourceKind.asset) {
      // Android: from the APK. Web: assets/<asset> from the site, kept by web/sw.js, so the
      // bundled मंगलाचरण plays with no internet on both.
      next = VideoPlayerController.asset(src.value);
    } else {
      failed = true;
      error = 'आरती नहीं मिली';
      notifyListeners();
      return;
    }
    c = next;
    if (isStream) {
      _net ??= Connectivity().onConnectivityChanged.listen((r) {
        final off = r.contains(ConnectivityResult.none);
        if (off) {
          c?.pause();
          offline = true;
          error = 'नेटवर्क नहीं है — जुड़े तो फिर चलाएँ';
          notifyListeners();
        } else if (offline) {
          offline = false;
          error = null;
          notifyListeners();
        }
      });
    }
    try {
      await next.initialize();
      if (!identical(c, next)) {
        await next.dispose();
        return;
      }
      await next.setLooping(repeat);
      next.addListener(_tick);
      await next.play();
      ready = true;
      notifyListeners();
    } catch (_) {
      await next.dispose();
      if (!identical(c, next)) return;
      c = null;
      failed = true;
      ready = false;
      error = offline || isStream ? 'आरती नहीं चल पाई — इंटरनेट देखें' : 'आरती नहीं चल पाई';
      notifyListeners();
    }
  }

  void _tick() {
    final v = c?.value;
    if (!_advancing && v != null && v.isInitialized && !repeat && v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 80) && !v.isPlaying) {
      _advancing = true;
      skip(1).whenComplete(() => _advancing = false);
      return;
    }
    notifyListeners();
  }

  Future<void> toggle() async {
    if (c == null || !ready) return;
    if (playing) {
      await c!.pause();
    } else {
      await c!.play();
    }
    notifyListeners();
  }

  Future<void> seek(Duration d) async {
    if (c == null || !ready) return;
    final end = dur;
    var t = d;
    if (end > Duration.zero) {
      if (t < Duration.zero) t = Duration.zero;
      if (t > end) t = end;
    }
    await c!.seekTo(t);
    notifyListeners();
  }

  Future<void> skipSeconds(int s) => seek(pos + Duration(seconds: s));

  Future<void> skip(int dir) async {
    if (configuredAartis().isEmpty) return;
    final i = configuredAartis().indexWhere((a) => a.id == current?.id);
    int n;
    if (shuffle) {
      n = (i + 1 + DateTime.now().millisecond) % configuredAartis().length;
      if (n == i && configuredAartis().length > 1) n = (i + 1) % configuredAartis().length;
    } else {
      n = (i + dir) % configuredAartis().length;
      if (n < 0) n += configuredAartis().length;
    }
    final a = configuredAartis()[n];
    await load(a, overrideUrl: aartiVideo(a.id)?.url);
  }

  void setRepeat(bool v) {
    repeat = v;
    c?.setLooping(v);
    notifyListeners();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    notifyListeners();
  }

  void toggleLiked() {
    liked = !liked;
    notifyListeners();
  }

  void setFullOpen(bool v) {
    if (fullOpen == v) return;
    fullOpen = v;
    notifyListeners();
  }

  Future<void> stop() async {
    await _drop();
    current = null;
    notifyListeners();
  }

  @visibleForTesting
  Future<void> resetForTest() async {
    shuffle = false;
    repeat = false;
    liked = false;
    fullOpen = false;
    await stop();
  }

  Future<void> _drop() async {
    _net?.cancel();
    _net = null;
    final old = c;
    c = null;
    ready = false;
    failed = false;
    error = null;
    offline = false;
    if (old != null) {
      old.removeListener(_tick);
      await old.dispose();
    }
  }
}

/// Full-screen SRJM AudioPlayer (blurred artwork, overlay, chrome, seek, controls).
class AartiPlayerPage extends StatefulWidget {
  const AartiPlayerPage({super.key, this.aarti, this.overrideUrl});
  /// Kept so older call sites / tests still compile; playback is owned by [AartiPlayback].
  final Aarti? aarti;
  final String? overrideUrl;
  @override
  State<AartiPlayerPage> createState() => _AartiPlayerPageState();
}

class _AartiPlayerPageState extends State<AartiPlayerPage> {
  @override
  void initState() {
    super.initState();
    final a = widget.aarti;
    if (a != null && AartiPlayback.I.current?.id != a.id) {
      AartiPlayback.I.load(a, overrideUrl: widget.overrideUrl);
    }
    AartiPlayback.I.addListener(_on);
  }

  void _on() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AartiPlayback.I.removeListener(_on);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AartiPlayback.I;
    final a = p.current ?? widget.aarti;
    final list = configuredAartis();
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _primary,
        foregroundColor: _white,
        elevation: 0,
        leading: IconButton(
          key: const ValueKey('aarti-back'),
          tooltip: 'वापस',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back, color: _white),
        ),
        title: Text(a?.title ?? 'आरती', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _white, fontWeight: FontWeight.w600)),
      ),
      body: Column(children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 2))],
          ),
          child: Column(children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Icon(p.downloaded ? Icons.download_done : Icons.download_outlined, color: _subtitle, size: 22),
            ),
            Container(
              key: const ValueKey('aarti-art'),
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x11000000)),
                boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 8, offset: Offset(0, 2))],
              ),
              clipBehavior: Clip.antiAlias,
              child: aartiArtImage(fit: BoxFit.cover),
            ),
            const SizedBox(height: 10),
            const Text('Now Playing', style: TextStyle(color: _subtitle, fontSize: 11, fontWeight: FontWeight.w500, decoration: TextDecoration.none)),
            const SizedBox(height: 4),
            Text(a?.title ?? '', key: const ValueKey('aarti-title'), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _text, fontSize: 16, fontWeight: FontWeight.w700, decoration: TextDecoration.none)),
            const SizedBox(height: 2),
            const Text(kGurujiName, textAlign: TextAlign.center, maxLines: 1, style: TextStyle(color: _subtitle, fontSize: 12, decoration: TextDecoration.none)),
            const SizedBox(height: 8),
            _ProgressBar(player: p),
            const SizedBox(height: 4),
            _PlayerControl(player: p),
            if (p.error != null) ...[
              const SizedBox(height: 8),
              Text(p.error!, key: const ValueKey('aarti-error'), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFC62828), fontSize: 13)),
              TextButton(key: const ValueKey('aarti-retry'), onPressed: _inTest || p.current == null ? null : () => p.load(p.current!, overrideUrl: p.overrideUrl), child: const Text('फिर कोशिश करें')),
            ],
          ]),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFFE6E6E6)),
            itemBuilder: (context, i) {
              final item = list[i];
              final on = p.current?.id == item.id;
              return ListTile(
                key: ValueKey('aarti-track-${item.id}'),
                onTap: () => p.load(item, overrideUrl: aartiVideo(item.id)?.url),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _text, fontSize: 15, fontWeight: FontWeight.w700)),
                subtitle: const Text(kGurujiName, maxLines: 1, style: TextStyle(color: _subtitle, fontSize: 12)),
                trailing: on ? const Icon(Icons.play_arrow, color: _primary, size: 22) : null,
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// SRJM ProgressBar (Play listing): times on both ends, thin track, blue thumb.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.player});
  final AartiPlayback player;
  @override
  Widget build(BuildContext context) {
    final dur = player.dur;
    final pos = player.pos;
    final t = dur > Duration.zero ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0) : 0.0;
    return Column(children: [
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: _primary,
          inactiveTrackColor: _maxTrack,
          thumbColor: _primary,
          overlayColor: _primary.withValues(alpha: 0.16),
          trackHeight: 3,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          overlayShape: SliderComponentShape.noOverlay,
        ),
        child: Slider(
          key: const ValueKey('aarti-seek'),
          value: t,
          onChanged: !player.ready || _inTest
              ? null
              : (v) {
                  if (dur <= Duration.zero) return;
                  player.seek(Duration(milliseconds: (v * dur.inMilliseconds).round()));
                },
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(formatSeconds(pos.inMilliseconds / 1000), key: const ValueKey('aarti-time'), style: const TextStyle(color: _subtitle, fontSize: 12)),
          Text(formatSeconds(dur.inMilliseconds / 1000), key: const ValueKey('aarti-duration'), style: const TextStyle(color: _subtitle, fontSize: 12)),
        ]),
      ),
    ]);
  }
}

/// SRJM PlayerControl from the Play listing: previous, large blue play, next.
class _PlayerControl extends StatelessWidget {
  const _PlayerControl({required this.player});
  final AartiPlayback player;
  @override
  Widget build(BuildContext context) {
    final playing = player.playing;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(tooltip: 'Previous', onPressed: () => player.skip(-1), icon: const Icon(Icons.skip_previous_rounded, color: _text, size: 36)),
      const SizedBox(width: 16),
      Material(
        color: _primary,
        shape: const CircleBorder(),
        elevation: 2,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('aarti-play'),
          onTap: !player.ready || _inTest ? null : player.toggle,
          child: SizedBox(width: 58, height: 58, child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: _white, size: 36)),
        ),
      ),
      const SizedBox(width: 16),
      IconButton(tooltip: 'Next', onPressed: () => player.skip(1), icon: const Icon(Icons.skip_next_rounded, color: _text, size: 36)),
    ]);
  }
}

/// SRJM MiniPlayer: light bar at the bottom, close, 40×40 art, title, guruji name, prev / play / next.
class AartiMiniPlayer extends StatelessWidget {
  const AartiMiniPlayer({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AartiPlayback.I,
      builder: (context, _) {
        final p = AartiPlayback.I;
        if (p.current == null) return const SizedBox.shrink();
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return const SizedBox.shrink();
        return Material(
          key: const ValueKey('aarti-mini'),
          type: MaterialType.transparency,
          child: Stack(clipBehavior: Clip.none, children: [
            PressableMini(
              onOpen: () {
                Navigator.of(context).push(granthRoute(builder: (_) => const AartiPlayerPage()));
              },
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(color: _bgLight, border: Border(top: BorderSide(color: _miniBorder, width: 0.5))),
                child: Row(children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: _white, width: 0.5)),
                    clipBehavior: Clip.antiAlias,
                    child: aartiArtImage(fit: BoxFit.contain),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(p.current!.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _text, fontWeight: FontWeight.bold, fontSize: 14)),
                      const Text(kGurujiName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _subtitle, fontSize: 12)),
                    ]),
                  ),
                  IconButton(onPressed: () => p.skip(-1), icon: const Icon(Icons.skip_previous, color: _text), visualDensity: VisualDensity.compact),
                  IconButton(onPressed: p.ready && !_inTest ? p.toggle : null, icon: Icon(p.playing ? Icons.pause : Icons.play_arrow, color: _text, size: 24), visualDensity: VisualDensity.compact),
                  IconButton(onPressed: () => p.skip(1), icon: const Icon(Icons.skip_next, color: _text), visualDensity: VisualDensity.compact),
                ]),
              ),
            ),
            Positioned(
              top: -6, right: 10,
              child: Material(
                color: _bg,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  key: const ValueKey('aarti-mini-close'),
                  onTap: p.stop,
                  borderRadius: BorderRadius.circular(10),
                  child: const Padding(padding: EdgeInsets.all(2), child: Icon(Icons.close, color: Colors.red, size: 20)),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

class PressableMini extends StatelessWidget {
  const PressableMini({super.key, required this.onOpen, required this.child});
  final VoidCallback onOpen;
  final Widget child;
  @override
  Widget build(BuildContext context) => GestureDetector(onTap: onOpen, child: child);
}

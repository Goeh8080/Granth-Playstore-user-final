import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../services/file_actions.dart';
import '../services/content_manifest.dart';
import '../services/media_manifest.dart';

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
  'manglacharan': 'https://www.youtube.com/watch?v=of1JUoU3Ud8',
  'nitya_niyam': 'https://www.youtube.com/watch?v=PioAYDK880A',
  'asur_nikandan': 'https://www.youtube.com/watch?v=_gm-NcYHCls',
  'sandhya_aarti': 'https://www.youtube.com/watch?v=F0VPL-SWHUE',
  'morning': 'https://www.youtube.com/watch?v=PioAYDK880A',
  'noon': 'https://www.youtube.com/watch?v=_gm-NcYHCls',
  'evening': 'https://www.youtube.com/watch?v=F0VPL-SWHUE',
};

const kAartis = [
  Aarti('manglacharan', 'मंगलाचरण', 'प्रातः', asset: kManglacharanAsset, youtubeUrl: 'https://www.youtube.com/watch?v=of1JUoU3Ud8'),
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
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => AartiPlayerPage(key: ValueKey('aarti-player-${a.id}')),
  ));
}

// SRJM theme tokens used by AudioPlayer / MiniPlayer / ProgressBar.
const _white = Color(0xFFFFFFFF);
const _primary = Color(0xFFE8821A);
const _overlay = Color(0xA3100C0C); // rgba(16, 12, 12, 0.64)
const _backBtn = Color(0x60FFFFFF);
const _maxTrack = Color(0x70FFFFFF);
const _bgLight = Color(0xFFFFFFFF);
const _bg = Color(0xFFF0EDE8);
const _text = Color(0xFF1F1E1D);
const _subtitle = Color(0xFF6B645C);
const _miniBorder = Color(0xFFFAFAFA);

bool get _inTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

String formatSeconds(double s) {
  final n = s.isFinite ? s.round().clamp(0, 99 * 3600) : 0;
  final m = n ~/ 60;
  final r = (n % 60).toString().padLeft(2, '0');
  return '$m:$r';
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
    if (overrideUrl != null && overrideUrl.isNotEmpty) {
      next = VideoPlayerController.networkUrl(Uri.parse(overrideUrl));
    } else if (a.asset != null) {
      next = VideoPlayerController.asset(a.asset!);
    } else if (a.streamUrl != null) {
      next = VideoPlayerController.networkUrl(Uri.parse(a.streamUrl!));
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
    final w = MediaQuery.sizeOf(context).width;
    final art = w * 0.7;
    return Scaffold(
      backgroundColor: const Color(0xFF100C0C),
      body: Stack(fit: StackFit.expand, children: [
        // ImageBackground + blur 25, then rgba(16,12,12,0.64) fill (SRJM AudioPlayer).
        Positioned.fill(
          child: aartiArtImage(fit: BoxFit.cover, key: const ValueKey('aarti-art-bg')),
        ),
        Positioned.fill(
          child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 25, sigmaY: 25), child: const ColoredBox(color: _overlay)),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 10, 15, 0),
            child: Stack(children: [
              Column(children: [
                const SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('Playing from playlist', style: TextStyle(color: _white, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 2, decoration: TextDecoration.none)),
                    SizedBox(height: 2),
                    Text('आरती', style: TextStyle(color: _white, fontSize: 20, fontWeight: FontWeight.bold)),
                  ]),
                ),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    final side = art < c.maxHeight - 150 ? art : (c.maxHeight - 150).clamp(120.0, art);
                    return Column(children: [
                      const SizedBox(height: 8),
                      Center(
                        child: Container(
                          key: const ValueKey('aarti-art'),
                          width: side,
                          height: side,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: _white, width: 1)),
                          clipBehavior: Clip.antiAlias,
                          child: aartiArtImage(fit: BoxFit.contain),
                        ),
                      ),
                      SizedBox(
                        width: art,
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(children: [
                            Text(a?.title ?? '', key: const ValueKey('aarti-title'), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _white, fontSize: 16, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            const Text(kGurujiName, textAlign: TextAlign.center, maxLines: 1, style: TextStyle(color: _white, fontSize: 12)),
                          ]),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          _iconBtn(Icons.shuffle, 24, p.shuffle ? _primary : _white, p.toggleShuffle),
                          const SizedBox(width: 40),
                          _downloadBtn(p),
                          const SizedBox(width: 40),
                          _iconBtn(p.liked ? Icons.favorite : Icons.favorite_border, 30, p.liked ? const Color(0xFFE53935) : _white, p.toggleLiked),
                          const SizedBox(width: 40),
                          _iconBtn(Icons.share, 24, _white, () {
                            final a2 = p.current;
                            if (a2 != null) FileActions.shareText(a2.title, a2.youtubeUrl ?? a2.streamUrl);
                          }),
                          const SizedBox(width: 40),
                          _iconBtn(p.repeat ? Icons.repeat_one : Icons.repeat, 35, p.repeat ? _primary : _white, () => p.setRepeat(!p.repeat)),
                        ]),
                      ),
                    ]);
                  }),
                ),
                _ProgressBar(player: p),
                const SizedBox(height: 24),
                _PlayerControl(player: p),
                const SizedBox(height: 36),
              ]),
              Positioned(
                top: 10,
                left: 5,
                child: Material(
                  color: _backBtn,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    key: const ValueKey('aarti-back'),
                    onTap: () => Navigator.of(context).maybePop(),
                    borderRadius: BorderRadius.circular(10),
                    child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.chevron_left, size: 28, color: _white)),
                  ),
                ),
              ),
            ]),
          ),
        ),
        if (p.error != null)
          Positioned(
            left: 24, right: 24, bottom: 160,
            child: Column(children: [
              Text(p.error!, key: const ValueKey('aarti-error'), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFCDD2), fontSize: 14)),
              TextButton(key: const ValueKey('aarti-retry'), onPressed: _inTest || p.current == null ? null : () => p.load(p.current!, overrideUrl: p.overrideUrl), child: const Text('फिर कोशिश करें', style: TextStyle(color: _white, fontWeight: FontWeight.w700))),
            ]),
          ),
        if (p.buffering)
          const Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6, color: _white))),
      ]),
    );
  }

  Widget _iconBtn(IconData i, double size, Color c, VoidCallback onTap) => InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(padding: const EdgeInsets.all(4), child: Icon(i, size: size, color: c)),
      );

  Widget _downloadBtn(AartiPlayback p) {
    if (p.downloaded) {
      return Container(
        width: 24, height: 24,
        decoration: const BoxDecoration(color: Color(0xFF2E7D32), shape: BoxShape.circle),
        child: const Icon(Icons.check, color: _white, size: 17),
      );
    }
    return const Icon(Icons.download, color: _white, size: 24);
  }
}

/// SRJM ProgressBar: awesome-slider look, white fill, #FFFFFF70 rest, primary bubble, time and remaining "-m:ss".
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.player});
  final AartiPlayback player;
  @override
  Widget build(BuildContext context) {
    final dur = player.dur;
    final pos = player.pos;
    final t = dur > Duration.zero ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0) : 0.0;
    final remain = dur > Duration.zero ? dur - pos : Duration.zero;
    return Column(children: [
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: _white,
          inactiveTrackColor: _maxTrack,
          thumbColor: _white,
          overlayColor: _primary.withValues(alpha: 0.2),
          trackHeight: 4,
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
          Text(formatSeconds(pos.inMilliseconds / 1000), key: const ValueKey('aarti-time'), style: const TextStyle(color: _white, fontSize: 12)),
          Text('-${formatSeconds(remain.inMilliseconds / 1000)}', key: const ValueKey('aarti-duration'), style: const TextStyle(color: _white, fontSize: 12)),
        ]),
      ),
    ]);
  }
}

/// SRJM PlayerControl: Rewind 30, Previous 38, PlayPause 60, Next 38, Forward 30, gap 20.
class _PlayerControl extends StatelessWidget {
  const _PlayerControl({required this.player});
  final AartiPlayback player;
  @override
  Widget build(BuildContext context) {
    final playing = player.playing;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(tooltip: 'Rewind', onPressed: () => player.skipSeconds(-10), icon: const Icon(Icons.replay_10, color: _white, size: 30)),
      const SizedBox(width: 20),
      IconButton(tooltip: 'Previous', onPressed: () => player.skip(-1), icon: const Icon(Icons.skip_previous, color: _white, size: 38)),
      const SizedBox(width: 20),
      Material(
        color: _white,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('aarti-play'),
          onTap: !player.ready || _inTest ? null : player.toggle,
          child: SizedBox(width: 60, height: 60, child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: const Color(0xFF100C0C), size: 40)),
        ),
      ),
      const SizedBox(width: 20),
      IconButton(tooltip: 'Next', onPressed: () => player.skip(1), icon: const Icon(Icons.skip_next, color: _white, size: 38)),
      const SizedBox(width: 20),
      IconButton(tooltip: 'Forward', onPressed: () => player.skipSeconds(10), icon: const Icon(Icons.forward_10, color: _white, size: 30)),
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
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AartiPlayerPage()));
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

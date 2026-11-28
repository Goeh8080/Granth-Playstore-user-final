import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme/colors.dart';

import '../services/media_manifest.dart';

class Aarti {
  const Aarti(this.id, this.title, this.time, {this.asset, this.streamUrl, this.youtubeUrl});
  final String id;
  final String title;
  final String time;
  /// Bundled audio (मंगलाचरण). Played offline.
  final String? asset;
  /// Official site MP3, streamed (the three daily aartis).
  final String? streamUrl;
  /// Official YouTube page; only a last-resort pointer if the MP3 cannot be used.
  final String? youtubeUrl;
}

const kManglacharanAsset = 'assets/brand/aarti/manglacharan.m4a';

/// Official Bhakti Bodh MP3s from https://www.jagatgururampalji.org/hi/audio-satsang/bhaktibodh-mp3/
const kAartiStreamUrl = {
  'morning': 'https://www.jagatgururampalji.org/bhakti%20bodh/Nitayniyam.mp3',
  'noon': 'https://www.jagatgururampalji.org/bhakti%20bodh/Asurnikandanrameni.mp3',
  'evening': 'https://www.jagatgururampalji.org/bhakti%20bodh/Sandhyaaarti.mp3',
};

const kAartiYoutubeUrl = {
  'manglacharan': 'https://www.youtube.com/watch?v=of1JUoU3Ud8',
  'morning': 'https://www.youtube.com/watch?v=PioAYDK880A',
  'noon': 'https://www.youtube.com/watch?v=_gm-NcYHCls',
  'evening': 'https://www.youtube.com/watch?v=F0VPL-SWHUE',
};

/// मंगलाचरण (bundled) plus the three daily aartis (streamed).
const kAartis = [
  Aarti('manglacharan', 'मंगलाचरण', 'प्रातः', asset: kManglacharanAsset, youtubeUrl: 'https://www.youtube.com/watch?v=of1JUoU3Ud8'),
  Aarti('morning', 'नित्य नियम', 'प्रातः', streamUrl: 'https://www.jagatgururampalji.org/bhakti%20bodh/Nitayniyam.mp3', youtubeUrl: 'https://www.youtube.com/watch?v=PioAYDK880A'),
  Aarti('noon', 'असुर निकंदन रमैणी', 'दोपहर', streamUrl: 'https://www.jagatgururampalji.org/bhakti%20bodh/Asurnikandanrameni.mp3', youtubeUrl: 'https://www.youtube.com/watch?v=_gm-NcYHCls'),
  Aarti('evening', 'संध्या आरती', 'सायं', streamUrl: 'https://www.jagatgururampalji.org/bhakti%20bodh/Sandhyaaarti.mp3', youtubeUrl: 'https://www.youtube.com/watch?v=F0VPL-SWHUE'),
];

/// Admin-uploaded media (placement `aarti`, target = the id) still overrides the bundled / streamed audio.
ManifestVideo? aartiVideo(String id) => MediaManifest.I.videoFor('aarti', target: id);

Future<void> playAarti(BuildContext context, Aarti a) async {
  final v = aartiVideo(a.id);
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => AartiPlayerPage(key: ValueKey('aarti-player-${a.id}'), aarti: a, overrideUrl: v?.url),
  ));
}


/// In-app aarti player (audio only): Guruji artwork, title, play/pause, seek, time,
/// loading and error, and a clear state when the stream loses the network.
class AartiPlayerPage extends StatefulWidget {
  const AartiPlayerPage({super.key, required this.aarti, this.overrideUrl});
  final Aarti aarti;
  final String? overrideUrl;
  @override
  State<AartiPlayerPage> createState() => _AartiPlayerPageState();
}

class _AartiPlayerPageState extends State<AartiPlayerPage> {
  static final bool _inTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
  VideoPlayerController? _c;
  bool _ready = false;
  bool _failed = false;
  bool _offline = false;
  String? _error;
  StreamSubscription<List<ConnectivityResult>>? _net;

  Aarti get a => widget.aarti;
  bool get _isStream => widget.overrideUrl != null || (a.asset == null && a.streamUrl != null);

  @override
  void initState() {
    super.initState();
    if (!_inTest) {
      _boot();
      if (_isStream) {
        _net = Connectivity().onConnectivityChanged.listen((r) {
          final off = r.contains(ConnectivityResult.none);
          if (!mounted) return;
          if (off) {
            _c?.pause();
            setState(() {
              _offline = true;
              _error = 'नेटवर्क नहीं है — जुड़े तो फिर चलाएँ';
            });
          } else if (_offline) {
            setState(() {
              _offline = false;
              _error = null;
            });
          }
        });
      }
    }
  }

  Future<void> _boot() async {
    setState(() {
      _failed = false;
      _ready = false;
      _error = null;
    });
    _c?.dispose();
    _c = null;
    final override = widget.overrideUrl;
    final asset = a.asset;
    final stream = a.streamUrl;
    final VideoPlayerController c;
    if (override != null && override.isNotEmpty) {
      c = VideoPlayerController.networkUrl(Uri.parse(override));
    } else if (asset != null) {
      c = VideoPlayerController.asset(asset);
    } else if (stream != null) {
      c = VideoPlayerController.networkUrl(Uri.parse(stream));
    } else {
      if (mounted) setState(() { _failed = true; _error = 'आरती नहीं मिली'; });
      return;
    }
    _c = c;
    try {
      await c.initialize();
      if (!mounted || !identical(_c, c)) {
        await c.dispose();
        return;
      }
      await c.setLooping(false);
      c.addListener(() {
        if (mounted) setState(() {});
      });
      await c.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      await c.dispose();
      if (!identical(_c, c)) return;
      _c = null;
      if (mounted) {
        setState(() {
          _failed = true;
          _ready = false;
          _error = _offline || _isStream ? 'आरती नहीं चल पाई — इंटरनेट देखें' : 'आरती नहीं चल पाई';
        });
      }
    }
  }

  @override
  void dispose() {
    _net?.cancel();
    _c?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final s = d.inSeconds.clamp(0, 99 * 3600);
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final r = (s % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }

  @override
  Widget build(BuildContext context) {
    final v = _c?.value;
    final dur = v != null && v.isInitialized && v.duration > Duration.zero ? v.duration : Duration.zero;
    final pos = v != null && v.isInitialized ? v.position : Duration.zero;
    final playing = v != null && v.isPlaying;
    final buffering = v != null && (v.isBuffering || (!_ready && !_failed && !_inTest));
    return Scaffold(
      backgroundColor: const Color(0xFFFFF8EC),
      appBar: AppBar(
        backgroundColor: GColors.maroon,
        foregroundColor: GColors.goldLight,
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('आरती', style: GText.display(size: 21, color: GColors.goldLight)),
          Text(a.time, style: GText.sans(size: 12, color: GColors.cream.withValues(alpha: 0.8))),
        ]),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(children: [
            const Spacer(flex: 2),
            Container(
              key: const ValueKey('aarti-art'),
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: GColors.gold, width: 3),
                boxShadow: [BoxShadow(color: GColors.maroon.withValues(alpha: 0.22), blurRadius: 24, offset: const Offset(0, 8))],
                image: const DecorationImage(image: AssetImage('assets/brand/guruji_face.png'), fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 28),
            Text(a.title, key: const ValueKey('aarti-title'), textAlign: TextAlign.center, style: GText.display(size: 26, color: GColors.maroon, height: 1.25)),
            const SizedBox(height: 8),
            Text(a.time, style: GText.sans(size: 14, color: GColors.muted)),
            const Spacer(),
            if (buffering && !_failed)
              const Padding(padding: EdgeInsets.only(bottom: 16), child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6, color: GColors.saffron))),
            if (_error != null) ...[
              Text(_error!, key: const ValueKey('aarti-error'), textAlign: TextAlign.center, style: GText.sans(size: 14, color: const Color(0xFFB3261E), height: 1.4)),
              const SizedBox(height: 10),
              TextButton(key: const ValueKey('aarti-retry'), onPressed: _inTest ? null : _boot, child: Text('फिर कोशिश करें', style: GText.sans(size: 15, weight: FontWeight.w700, color: GColors.maroon))),
              const SizedBox(height: 12),
            ],
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: GColors.maroon,
                inactiveTrackColor: GColors.creamDark,
                thumbColor: GColors.saffron,
                overlayColor: GColors.saffron.withValues(alpha: 0.16),
                trackHeight: 3.5,
              ),
              child: Slider(
                key: const ValueKey('aarti-seek'),
                value: dur > Duration.zero ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0) : 0,
                onChanged: !_ready || _inTest
                    ? null
                    : (t) {
                        final d = _c?.value.duration;
                        if (d == null || d <= Duration.zero) return;
                        _c?.seekTo(Duration(milliseconds: (t * d.inMilliseconds).round()));
                      },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(_fmt(pos), key: const ValueKey('aarti-time'), style: GText.sans(size: 12.5, color: GColors.brown)),
                Text(_fmt(dur), key: const ValueKey('aarti-duration'), style: GText.sans(size: 12.5, color: GColors.brown)),
              ]),
            ),
            const SizedBox(height: 8),
            Material(
              color: GColors.maroon,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('aarti-play'),
                onTap: !_ready || _inTest
                    ? null
                    : () {
                        if (playing) {
                          _c?.pause();
                        } else {
                          _c?.play();
                        }
                      },
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: GColors.goldLight, size: 42),
                ),
              ),
            ),
            const SizedBox(height: 18),
          ]),
        ),
      ),
    );
  }
}

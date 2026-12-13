import 'dart:async';
import '../util/io.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:youtube_player/youtube_player.dart';

import '../services/api.dart';
import 'web_frame.dart';
import '../services/file_actions.dart';
import '../theme/colors.dart';
import 'common.dart';

final bool _inTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// In-app YouTube player (official IFrame API via `youtube_player`).
///
/// Fullscreen is the platform's own button. If the owner blocks embedding, or
/// the player cannot load, a "YouTube में खोलें" fallback is shown.
class YoutubePlayerBox extends StatefulWidget {
  const YoutubePlayerBox({super.key, required this.videoId, this.start = 0, this.autoPlay = true, this.watchUrl});
  final String videoId;
  final int start;
  final bool autoPlay;
  final String? watchUrl;
  @override
  State<YoutubePlayerBox> createState() => _YoutubePlayerBoxState();
}

class _YoutubePlayerBoxState extends State<YoutubePlayerBox> {
  YoutubePlayerController? _c;
  StreamSubscription<YoutubePlayerValue>? _sub;
  bool _blocked = false;

  String get _watch =>
      widget.watchUrl ??
      'https://www.youtube.com/watch?v=${widget.videoId}${widget.start > 0 ? '&t=${widget.start}s' : ''}';

  @override
  void initState() {
    super.initState();
    if (_inTest || kIsWeb) return; // web build: privacy-enhanced iframe embed instead
    _open();
  }

  void _open() {
    _sub?.cancel();
    _c?.close();
    final c = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: widget.autoPlay,
      startSeconds: widget.start > 0 ? widget.start.toDouble() : null,
      params: const YoutubePlayerParams(
        showFullscreenButton: true,
        playsInline: true,
        privacyEnhancedMode: true,
        interfaceLanguage: 'hi',
        appId: kPackageId,
        origin: 'https://granthprabandhan.pages.dev',
      ),
      onLoadError: (_) {
        if (mounted) setState(() => _blocked = true);
      },
    );
    _sub = c.stream.listen((v) {
      if (!mounted) return;
      if (v.hasError || v.loadError != null) setState(() => _blocked = true);
    });
    _c = c;
  }

  @override
  void didUpdateWidget(YoutubePlayerBox old) {
    super.didUpdateWidget(old);
    if (_inTest || kIsWeb) return;
    if (old.videoId != widget.videoId || old.start != widget.start) {
      _blocked = false;
      _open();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _c?.close();
    super.dispose();
  }

  Future<void> _openExternal() => FileActions.openUrl(_watch);

  /// Web build: youtube-nocookie.com embed in an iframe, plus an "open on YouTube" link.
  Widget _webEmbed() {
    final v = widget.videoId, st = widget.start;
    final embed = youtubeWebEmbedUrl(v, start: st, autoPlay: widget.autoPlay, origin: Uri.base);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(aspectRatio: 16 / 9, child: WebFrame(url: embed, viewType: 'yt-$v-$st')),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          key: ValueKey('yt-open-$v'),
          onPressed: _openExternal,
          child: Text('YouTube में खोलें', style: GText.sans(size: 12, color: GColors.muted)),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return _webEmbed();
    final player = _inTest || _c == null
        ? ColoredBox(
            color: const Color(0xFF111111),
            child: Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white.withValues(alpha: 0.9), size: 56)),
          )
        : YoutubePlayer(controller: _c!, aspectRatio: 16 / 9);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(fit: StackFit.expand, children: [
            player,
            if (_blocked)
              ColoredBox(
                color: const Color(0xCC111111),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('यह वीडियो ऐप में नहीं चल सका', textAlign: TextAlign.center, style: GText.sans(size: 14, weight: FontWeight.w600, color: Colors.white)),
                      const SizedBox(height: 10),
                      Pill(label: 'YouTube में खोलें', tone: PillTone.maroon, onTap: _openExternal),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
      if (!_blocked)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: ValueKey('yt-open-${widget.videoId}'),
            onPressed: _openExternal,
            child: Text('YouTube में खोलें', style: GText.sans(size: 12, color: GColors.muted)),
          ),
        ),
    ]);
  }
}

/// Web embed URL (Dec 13 fix for YouTube "error 153"): the regular youtube.com/embed player with
/// enablejsapi and the page's own origin, loaded with a strict-origin-when-cross-origin referrer.
String youtubeWebEmbedUrl(String videoId, {int start = 0, bool autoPlay = true, Uri? origin}) {
  final id = youtubeId(videoId) ?? videoId;
  final o = origin != null && (origin.scheme == 'https' || origin.scheme == 'http') && origin.host.isNotEmpty ? '&origin=${Uri.encodeComponent(origin.origin)}' : '';
  return 'https://www.youtube.com/embed/$id?enablejsapi=1&rel=0&modestbranding=1&playsinline=1&hl=hi${start > 0 ? '&start=$start' : ''}${autoPlay ? '&autoplay=1' : ''}$o';
}

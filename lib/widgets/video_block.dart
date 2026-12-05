import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import 'common.dart';
import 'youtube_player_box.dart';

/// `.video-block` — "वीडियो चलाएँ" then an embedded YouTube player (needs internet).
class VideoBlock extends StatefulWidget {
  const VideoBlock({super.key, required this.videoId, required this.start, required this.desc, required this.title});
  final String videoId;
  final int start;
  final String desc;
  final String title;
  @override
  State<VideoBlock> createState() => _VideoBlockState();
}

class _VideoBlockState extends State<VideoBlock> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SizeTransition(sizeFactor: a, alignment: Alignment.topCenter, child: c)),
            child: !_on
                ? Padding(
                    key: const ValueKey('btn'),
                    padding: const EdgeInsets.only(top: 12),
                    child: Pill(label: 'वीडियो चलाएँ ${widget.start > 0 ? '(${widget.start}s)' : ''}', tone: PillTone.maroon, onTap: () => setState(() => _on = true)),
                  )
                : Padding(
                    key: const ValueKey('player'),
                    padding: const EdgeInsets.only(top: 8),
                    child: YoutubePlayerBox(videoId: widget.videoId, start: widget.start, autoPlay: true),
                  ),
          ),
          if (widget.desc.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(widget.desc, style: GText.sans(size: 14, color: GColors.muted, height: 1.55))),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('वीडियो चलाने के लिए इंटरनेट चाहिए। पेज की तस्वीर ऑफलाइन रहती है।', style: GText.sans(size: 12, color: GColors.muted)),
          ),
        ]),
      );
}

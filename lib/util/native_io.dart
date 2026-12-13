/// Native side of [io.dart]: the real `dart:io`, plus [WebImage] (which is just `Image.file`
/// here; the web build shows the in-memory file's bytes instead).
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:video_player/video_player.dart';

export 'dart:io';

class WebImage {
  static Widget file(
    File f, {
    Key? key,
    double? width,
    double? height,
    BoxFit? fit,
    AlignmentGeometry alignment = Alignment.center,
    int? cacheWidth,
    int? cacheHeight,
    FilterQuality filterQuality = FilterQuality.medium,
    bool gaplessPlayback = false,
    ImageErrorWidgetBuilder? errorBuilder,
    Widget Function(BuildContext, Widget, int?, bool)? frameBuilder,
    String? semanticLabel,
    bool excludeFromSemantics = false,
    Color? color,
    BlendMode? colorBlendMode,
    bool isAntiAlias = false,
  }) =>
      Image.file(f,
          key: key, width: width, height: height, fit: fit, alignment: alignment, cacheWidth: cacheWidth, cacheHeight: cacheHeight, filterQuality: filterQuality, gaplessPlayback: gaplessPlayback, errorBuilder: errorBuilder, frameBuilder: frameBuilder, semanticLabel: semanticLabel, excludeFromSemantics: excludeFromSemantics, color: color, colorBlendMode: colorBlendMode, isAntiAlias: isAntiAlias);
/// `SvgPicture.file` (the web build draws the in-memory bytes instead).
  static Widget svg(File f, {double? width, double? height, BoxFit fit = BoxFit.contain, WidgetBuilder? placeholderBuilder}) =>
      SvgPicture.file(f, width: width, height: height, fit: fit, placeholderBuilder: placeholderBuilder);
}

/// A player for a downloaded video file (the web build streams from the network instead: null).
VideoPlayerController? fileVideo(File f, VideoPlayerOptions? options) => VideoPlayerController.file(f, videoPlayerOptions: options);


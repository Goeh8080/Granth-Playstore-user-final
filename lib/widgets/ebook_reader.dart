import '../util/io.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../screens/bhakti_bodh.dart';
import '../services/analytics.dart';
import '../services/device_profile.dart';
import '../services/pdf_builder.dart' show pdfPageLabel;
import '../services/pdf_pages.dart';
import 'ebook_pdfjs_view.dart';
import 'ebook_reader_web.dart';
import 'in_app_doc.dart' show kReaderBottomGap;
import 'zoom.dart' show AppZoom;
import '../theme/ios_transitions.dart';
/// Official eBook (com.satlokashram.ebook 1.0.3) open path: full download, then
/// pdf.js in a WebView rendering one page at a time. Tests keep a fake 4-page
/// chrome so widget tests do not construct a WebView.
class EbookReaderPage extends StatefulWidget {
  const EbookReaderPage({super.key, required this.book, required this.pdfPath, this.playOpen = true, this.downloadLabel});
  final GurujiBook book;
  final String pdfPath;
  final bool playOpen;
  final String? downloadLabel;
  @override
  State<EbookReaderPage> createState() => _EbookReaderPageState();
}

class _Turn {
  const _Turn({required this.size, required this.corner, required this.touch, required this.radius, required this.seam, required this.t});
  final Size size;
  final Offset corner, touch;
  final double radius, seam, t;

  static _Turn of({required double W, required double H, required bool spread, required double grip, required double x, required double y, required double rise, required double lean, required double slant, required bool turning}) {
    // turnOf (core/turn.ts) — exact math from the eBook bundle.
    final k = spread ? 0.5 : 1.0;
    final w = W * k;
    final cx = grip * k;
    if (!turning) {
      return _Turn(size: Size(w, H), corner: Offset(cx, y), touch: Offset(cx, y), radius: w * 0.03, seam: spread ? W / 2 : 0, t: 0);
    }
    final end = spread ? -cx : -cx - W * 0.1 * k;
    final tx = math.max(end, math.min(cx, x * k));
    final t = ((cx - tx) / (cx - end)).clamp(0.0, 1.0);
    final run = cx - tx;
    final mid = math.max(0.0, (cx + tx) / 2);
    final d = math.max(y, H - y);
    final bound = math.sqrt(d * d + 2 * mid * run) - d;
    final most = math.min(run * slant * lean, bound);
    final rs = math.max(-most, math.min(most, rise));
    final radius = w * (0.03 + 0.025 * math.sin(math.pi * t));
    return _Turn(size: Size(w, H), corner: Offset(cx, y), touch: Offset(tx, y + rs), radius: radius, seam: spread ? W / 2 : 0, t: t);
  }
}

class _EbookReaderPageState extends State<EbookReaderPage> with TickerProviderStateMixin {
  static final bool _inTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
  static const _ink = Color(0xFF1F1E1D);
  static const _paper = Color(0xFFFFFDF8);
  static const _board = Color(0xFF3A2A1C);
  static const _accent = Color(0xFFA92E22);

  int _count = 0;
  int _page = 0; // 0-based, left page of a spread
  final Map<int, File> _rasters = {};
  final Map<int, ui.Image> _bitmaps = {};
  String? _error;
  bool _loading = true;
  ui.FragmentProgram? _curl;
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  late final AnimationController _zoom = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  bool _landed = false;
  // turn gesture
  int _dir = 0; // -1 back, 1 forward, 0 still
  double _gx = 0, _tx = 0, _cy = 0, _ty = 0, _lean = 1;
  static const _tiltMax = 0.9;
  final _goto = TextEditingController();

  final _pdfJs = GlobalKey<EbookPdfJsViewState>();

  bool get _spread {
    if (!_inTest) return false;
    final s = MediaQuery.sizeOf(context);
    return s.width > s.height * 1.05;
  }

  @override
  void initState() {
    super.initState();
    if (kIsWeb) return; // web build: iframe reader (WebPdfReader), no pdf.js WebView, no analytics
    final id = widget.book.file.trim();
    if (id.isNotEmpty) Analytics.I.fb('pdf_open', {'granth_id': id});
    // The page zooms inside the reader itself (pdf.js re-renders at the zoom scale): the app-wide
    // pinch must stay out of the way while the reader is open.
    _suspendAppZoom = true;
    Future.microtask(() {
      if (_suspendAppZoom) AppZoom.suspended.value++;
    });
    _boot();
  }

  bool _suspendAppZoom = false;

  Future<void> _boot() async {
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    if (!_inTest) {
      // Production uses pdf.js; skip native PdfRenderer, cover-open, and curl.
      _open.value = 1;
      _zoom.value = 1;
      if (mounted) setState(() {});
      return;
    }
    setState(() { _count = 4; _loading = false; });
    _open.value = 1;
    _zoom.value = 1;
    _landed = true;
    if (mounted) setState(() {});
  }

  String _pdfJsError(String m) {
    final s = m.toLowerCase();
    if (s.contains('limit') || s.contains('exceeds')) return 'पुस्तक आकार सीमा से बड़ी है';
    return 'पुस्तक नहीं खुल सकी — बाद में फिर कोशिश करें';
  }

  Future<void> _prefetch(int p) async {
    // Lazy: only the current page and its immediate neighbours. Never decode the
    // whole document, and never on the UI isolate beyond codec completion.
    final radius = DeviceProfile.I.ebookPrefetch;
    final want = <int>{for (var i = p - radius; i <= p + radius; i++) i};
    if (_spread) {
      want.add(p + 1);
      want.add(p + 2);
    }
    want.removeWhere((i) => i < 0 || i >= _count);
    final cap = DeviceProfile.I.ebookBitmapCap;
    for (final k in _bitmaps.keys.toList()) {
      if (!want.contains(k) || _bitmaps.length > cap) {
        if (want.contains(k) && _bitmaps.length <= cap) continue;
        if (want.contains(k)) continue;
        _bitmaps.remove(k)?.dispose();
      }
    }
    if (_inTest) return;
    for (final i in want) {
      if (_bitmaps.containsKey(i)) continue;
      File? f = _rasters[i];
      f ??= await PdfPages.render(widget.pdfPath, widget.book.file, i, maxSide: DeviceProfile.I.ebookMaxSide);
      if (f == null || !mounted) continue;
      _rasters[i] = f;
      ui.Image? bmp;
      try {
        final bytes = await f.readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        bmp = (await codec.getNextFrame()).image;
      } catch (_) {}
      if (!mounted) {
        bmp?.dispose();
        continue;
      }
      setState(() {
        if (bmp != null) {
          _bitmaps.remove(i)?.dispose();
          _bitmaps[i] = bmp;
        }
      });
      if (i == 0) {
        final c = PdfPages.coverFile(widget.book.file);
        if (!c.existsSync()) {
          try {
            c.parent.createSync(recursive: true);
            f.copySync(c.path);
          } catch (_) {}
        }
      }
    }
  }

  @override
  void dispose() {
    _open.dispose();
    _zoom.dispose();
    _goto.dispose();
    if (_suspendAppZoom) {
      _suspendAppZoom = false;
      Future.microtask(() {
        if (AppZoom.suspended.value > 0) AppZoom.suspended.value--;
      });
    }
    for (final im in _bitmaps.values) {
      im.dispose();
    }
    super.dispose();
  }

  void _go(int p) {
    final n = p.clamp(0, math.max(0, _count - 1)).toInt();
    setState(() { _page = _spread ? (n ~/ 2) * 2 : n; _dir = 0; });
    if (_inTest) {
      _prefetch(_page);
    } else {
      _pdfJs.currentState?.goToPage(_page + 1);
    }
  }

  void _onDragStart(DragStartDetails d, Size box) {
    final spread = _spread;
    final local = d.localPosition;
    _gx = spread ? (local.dx - box.width / 2).abs() * 2 /* rewritten in turnOf */ : local.dx;
    // gripOf: spread ? (x-W/2)*2 : x  — we pass W-space x as local.dx
    _gx = local.dx;
    _cy = local.dy;
    _tx = local.dx;
    _ty = 0;
    _lean = _tiltMax;
    final mid = box.width / 2;
    _dir = local.dx < mid ? -1 : 1;
    if (_dir < 0 && _page <= 0) _dir = 0;
    if (_dir > 0 && _page >= _count - (_spread ? 2 : 1)) _dir = 0;
    setState(() {});
  }

  void _onDragUpdate(DragUpdateDetails d, Size box) {
    if (_dir == 0) return;
    setState(() {
      _tx = d.localPosition.dx;
      _ty += d.delta.dy * 0.4;
      _cy = d.localPosition.dy;
    });
  }

  void _onDragEnd(Size box) {
    if (_dir == 0) return;
    final spread = _spread;
    final k = spread ? 0.5 : 1.0;
    final W = box.width;
    final grip = spread ? (_gx - W / 2) * 2 : _gx;
    final cx = grip * k;
    final end = spread ? -cx : -cx - W * 0.1 * k;
    final tx = math.max(end, math.min(cx, _tx * k));
    final t = ((cx - tx) / (cx - end)).clamp(0.0, 1.0);
    final dir = _dir;
    if (t > 0.28) {
      final step = spread ? 2 : 1;
      _go(_page + (dir > 0 ? step : -step));
    } else {
      setState(() => _dir = 0);
    }
  }

  Future<void> _askPage() async {
    _goto.text = '${_page + 1}';
    final ok = await showAppDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: _paper,
        title: const Text('Go to page', style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
        content: TextField(controller: _goto, keyboardType: TextInputType.number, autofocus: true, decoration: const InputDecoration(hintText: 'Page number')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
          TextButton(onPressed: () => Navigator.pop(c, int.tryParse(_goto.text.trim())), child: const Text('Open page')),
        ],
      ),
    );
    if (ok != null) _go(ok - 1);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return WebPdfReader(book: widget.book);
    final spread = _spread;
    final shown = _count == 0 ? '—' : (spread && _page + 1 < _count ? '${_page + 1}–${_page + 2}' : '${_page + 1}');
    return Scaffold(
      backgroundColor: _board,
      body: Stack(fit: StackFit.expand, children: [
        const _WeaveBackdrop(),
        if (widget.downloadLabel != null)
          Align(
            alignment: Alignment.topCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(widget.downloadLabel!, key: const ValueKey('ebook-download'), style: const TextStyle(color: Color(0xFFFFF8EC), fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        if (!_inTest && _error == null) _pdfJsStage(),
        if (!_loading && _error == null && _count > 0)
          Positioned(
            top: 48 + MediaQuery.paddingOf(context).top + 8,
            left: 24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(color: const Color(0xF2FFFBF3), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0x55A92E22))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  child: Text(pdfPageLabel(_page + 1), key: const ValueKey('ebook-page-label'), style: const TextStyle(color: Color(0xFFA92E22), fontSize: 14, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ),
        if (_loading)
          const Center(child: Text('Loading book content', style: TextStyle(color: Color(0xFFFFF8EC), fontSize: 15))),
        if (_error != null)
          Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFF8EC), fontSize: 15)))),
        if (_inTest && !_loading && _error == null)
          AnimatedBuilder(
            animation: Listenable.merge([_open, _zoom]),
            builder: (_, _) {
              final z = _zoom.value;
              final showReader = _landed || z >= 0.92;
              return Stack(fit: StackFit.expand, children: [
                if (!_landed) _opener(),
                Opacity(opacity: showReader ? 1 : 0, child: _stage()),
              ]);
            },
          ),
        // chrome
        if (_landed || _inTest)
          SafeArea(
            minimum: EdgeInsets.only(bottom: defaultTargetPlatform == TargetPlatform.android ? kReaderBottomGap : 0.0),
            child: Column(children: [
              SizedBox(
                height: 48,
                child: Row(children: [
                  IconButton(key: const ValueKey('ebook-close'), tooltip: 'Close book', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.close, color: Color(0xFFFFF8EC))),
                  Expanded(child: Text(widget.book.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFF8EC), fontSize: 15, fontWeight: FontWeight.w700))),
                  IconButton(tooltip: 'Go to page', onPressed: _count == 0 ? null : _askPage, icon: const Icon(Icons.filter_none, color: Color(0xFFFFF8EC), size: 20)),
                ]),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                child: Column(children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(activeTrackColor: const Color(0xFFE2C97E), inactiveTrackColor: const Color(0x55FFF8EC), thumbColor: const Color(0xFFE2C97E), trackHeight: 3, overlayShape: SliderComponentShape.noOverlay),
                    child: Slider(
                      key: const ValueKey('ebook-slider'),
                      value: _count <= 1 ? 0 : (_page / (_count - 1)).clamp(0.0, 1.0),
                      onChanged: _count <= 1 ? null : (t) => _go(((t * (_count - 1)).round())),
                    ),
                  ),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(tooltip: 'Previous page', onPressed: _page <= 0 ? null : () => _go(_page - (spread ? 2 : 1)), icon: const Icon(Icons.chevron_left, color: Color(0xFFFFF8EC))),
                    Text('Page $shown of $_count', key: const ValueKey('ebook-page'), style: const TextStyle(color: Color(0xFFFFF8EC), fontSize: 13, fontWeight: FontWeight.w600)),
                    IconButton(tooltip: 'Next page', onPressed: _page >= _count - (spread ? 2 : 1) ? null : () => _go(_page + (spread ? 2 : 1)), icon: const Icon(Icons.chevron_right, color: Color(0xFFFFF8EC))),
                  ]),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _pdfJsStage() {
    return LayoutBuilder(builder: (context, c) {
      final box = Size(c.maxWidth, c.maxHeight);
      final padV = 64.0 + MediaQuery.viewPaddingOf(context).bottom + (defaultTargetPlatform == TargetPlatform.android ? kReaderBottomGap : 0.0);
      final area = Rect.fromLTWH(16, 48 + MediaQuery.paddingOf(context).top, box.width - 32, box.height - 48 - padV);
      return Stack(children: [
        Positioned.fromRect(
          rect: area,
          child: _framed(EbookPdfJsView(
            key: _pdfJs,
            pdfPath: widget.pdfPath,
            onReady: (n) {
              if (!mounted) return;
              setState(() {
                _count = n;
                _loading = false;
                _landed = true;
                _error = n <= 0 ? 'This book did not open (empty).' : null;
              });
            },
            onPage: (n) {
              if (!mounted) return;
              final i = (n - 1).clamp(0, math.max(0, _count - 1)).toInt();
              if (i != _page) setState(() => _page = i);
            },
            onError: (m) {
              if (!mounted) return;
              setState(() {
                _loading = false;
                _error = _pdfJsError(m);
              });
            },
          )),
        ),
      ]);
    });
  }

  Widget _opener() {
    // Cover swings 0→-180° over coverShare, then pages riffle and zoom to the reader.
    const coverShare = 0.42;
    final o = _open.value;
    final coverT = (o / coverShare).clamp(0.0, 1.0);
    final deg = coverT * -180;
    final zoom = _zoom.value;
    return Center(
      child: Opacity(
        opacity: 1 - zoom,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()..setEntry(3, 2, 0.0012)..scaleByDouble(1 + 0.15 * zoom, 1 + 0.15 * zoom, 1, 1),
          child: SizedBox(
            width: 240,
            height: 340,
            child: Stack(alignment: Alignment.centerLeft, children: [
              Image.asset('assets/brand/ebook/reader/openshadow.png', width: 240, fit: BoxFit.fitWidth, opacity: AlwaysStoppedAnimation(0.35 * math.sin(coverT * math.pi) * (1 - zoom))),
              Transform(
                alignment: Alignment.centerLeft,
                transform: Matrix4.identity()..setEntry(3, 2, 0.0016)..rotateY(deg * math.pi / 180),
                child: _coverFace(),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _coverFace() {
    final a = kGurujiCoverAsset[widget.book.file];
    final cached = PdfPages.coverFile(widget.book.file);
    final img = a != null
        ? Image.asset(a, fit: BoxFit.cover)
        : (cached.existsSync() ? WebImage.file(cached, fit: BoxFit.cover) : Container(color: const Color(0xFFF5E6C8), child: const Icon(Icons.menu_book, color: _accent, size: 64)));
    return ClipRRect(borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)), child: SizedBox(width: 220, height: 320, child: img));
  }

  Widget _stage() {
    return LayoutBuilder(builder: (context, c) {
      final spread = _spread;
      final box = Size(c.maxWidth, c.maxHeight);
      final padV = 64.0 + MediaQuery.viewPaddingOf(context).bottom + (defaultTargetPlatform == TargetPlatform.android ? kReaderBottomGap : 0.0);
      final area = Rect.fromLTWH(16, 48 + MediaQuery.paddingOf(context).top, box.width - 32, box.height - 48 - padV);
      Widget pageImg(int i, {Key? key}) {
        final f = _rasters[i];
        if (f != null) return WebImage.file(f, key: key, fit: BoxFit.contain, gaplessPlayback: true);
        return ColoredBox(key: key, color: _paper, child: Center(child: Text(_inTest ? '${i + 1}' : '…', style: const TextStyle(color: _ink, fontSize: 18))));
      }

      final left = spread ? pageImg(_page, key: ValueKey('ebook-page-$_page')) : const SizedBox.shrink();
      final rightIdx = spread ? _page + 1 : _page;
      final right = rightIdx < _count ? pageImg(rightIdx, key: ValueKey('ebook-page-$rightIdx')) : const ColoredBox(color: _paper);

      final turning = _dir != 0;
      final frontIdx = _dir < 0 ? (spread ? _page : _page) : rightIdx;
      final underIdx = _dir < 0 ? frontIdx - (spread ? 2 : 1) : frontIdx + (spread ? 2 : 1);
      final turn = turning
          ? _Turn.of(W: area.width, H: area.height, spread: spread, grip: _gx, x: _tx, y: _cy, rise: _ty, lean: _lean, slant: 1, turning: true)
          : null;
      return Stack(children: [
        Positioned.fromRect(
          rect: area,
          child: GestureDetector(
            onHorizontalDragStart: (d) => _onDragStart(d, area.size),
            onHorizontalDragUpdate: (d) => _onDragUpdate(d, area.size),
            onHorizontalDragEnd: (_) => _onDragEnd(area.size),
            child: Stack(fit: StackFit.expand, children: [
              Row(children: [
                if (spread) Expanded(child: Padding(padding: const EdgeInsets.only(right: 1), child: _framed(left))),
                Expanded(child: _framed(right)),
              ]),
              if (turn != null && _curl != null)
                IgnorePointer(child: CustomPaint(painter: _CurlPainter(program: _curl!, turn: turn, front: _bitmaps[frontIdx], back: _bitmaps[underIdx], paper: _paper), size: area.size)),
            ]),
          ),
        ),
        // spine highlight in a spread, like spinefinish.png
        if (spread)
          Positioned(
            top: area.top, bottom: box.height - area.bottom, left: area.left + area.width / 2 - 6,
            child: IgnorePointer(child: Image.asset('assets/brand/ebook/reader/spinefinish.png', width: 12, fit: BoxFit.fill)),
          ),
      ]);
    });
  }

  Widget _framed(Widget child) => Container(
        decoration: BoxDecoration(color: _paper, boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4))]),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
}

class _WeaveBackdrop extends StatelessWidget {
  const _WeaveBackdrop();
  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: Color(0xFF3A2A1C),
        child: DecoratedBox(
          decoration: BoxDecoration(
            image: DecorationImage(image: AssetImage('assets/brand/ebook/reader/weave.png'), repeat: ImageRepeat.repeat, opacity: 0.18, scale: 1, colorFilter: ColorFilter.mode(Color(0x33FFFFFF), BlendMode.overlay)),
          ),
          child: SizedBox.expand(),
        ),
      );
}


class _CurlPainter extends CustomPainter {
  const _CurlPainter({required this.program, required this.turn, required this.front, required this.back, required this.paper});
  final ui.FragmentProgram program;
  final _Turn turn;
  final ui.Image? front, back;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    if (front == null) return;
    final s = program.fragmentShader();
    var i = 0;
    void f(double v) => s.setFloat(i++, v);
    f(turn.size.width);
    f(turn.size.height);
    f(turn.corner.dx);
    f(turn.corner.dy);
    f(turn.touch.dx);
    f(turn.touch.dy);
    f(turn.radius);
    f(paper.r);
    f(paper.g);
    f(paper.b);
    f(1);
    f(24);
    f(0.35);
    f(turn.seam);
    f(turn.size.width);
    f(turn.size.height);
    s.setImageSampler(0, front!);
    s.setImageSampler(1, back ?? front!);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
    s.dispose();
  }

  @override
  bool shouldRepaint(covariant _CurlPainter o) => o.turn != turn || o.front != front || o.back != back || o.program != program;
}

/// Bundled first-page covers taken from the official eBook app (light JPEGs).
const kGurujiCoverAsset = {
  'gyan_ganga_hindi.pdf': 'assets/brand/ebook/covers/gyanganga.jpg',
  'jeene-ki-rah.pdf': 'assets/brand/ebook/covers/jeenekirah.jpg',
  'andh_shradha_khatra_e_jaan.pdf': 'assets/brand/ebook/covers/andhshradha.jpg',
  'gita_tera_gyan_amrit_full.pdf': 'assets/brand/ebook/covers/gitateragyanamritfull.jpg',
  'garima-gita-ki.pdf': 'assets/brand/ebook/covers/garimagitaki.jpg',
  'bhaktibodh_hindi_lts-1.pdf': 'assets/brand/ebook/covers/bhaktibodhhindilts1.jpg',
  'bhakti_se_bhagwan_tak.pdf': 'assets/brand/ebook/covers/bhaktisebhagwantak.jpg',
  'muktibodh.pdf': 'assets/brand/ebook/covers/muktibodh.jpg',
  'adhyatm-gyan-roopi-tob-ka-gola.pdf': 'assets/brand/ebook/covers/adhyatmgyanroopitobkagola.jpg',
  'kabir-bada-ya-krishna.pdf': 'assets/brand/ebook/covers/kabirbadayakrishna.jpg',
  'kabir-sagar-ka-sarlarth.pdf': 'assets/brand/ebook/covers/kabirsagarkasarlarth.jpg',
  'Dharti_Par_Avtar.pdf': 'assets/brand/ebook/covers/dhartiparavtar.jpg',
  'Dharti-Upar-Swarg.pdf': 'assets/brand/ebook/covers/dhartiuparswarg.jpg',
  'aag.pdf': 'assets/brand/ebook/covers/aag.jpg',
  'kkkr.pdf': 'assets/brand/ebook/covers/kkkr.jpg',
};

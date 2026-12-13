import '../util/io.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/pdf_pages.dart';
import '../theme/colors.dart';

/// Cover thumbnail for a gallery PDF: provided [coverUrl] or [previewPath] first,
/// otherwise page 1 of an already-downloaded local PDF, cached. Never starts a
/// network download of the PDF itself.
class PdfCoverThumb extends StatefulWidget {
  const PdfCoverThumb({super.key, required this.pdfPath, this.previewPath, this.coverUrl, this.height = 180, this.cacheName});

  final String pdfPath;
  final String? previewPath;
  final String? coverUrl;
  final double height;
  final String? cacheName;

  @override
  State<PdfCoverThumb> createState() => _PdfCoverThumbState();
}

class _PdfCoverThumbState extends State<PdfCoverThumb> {
  static final bool _inTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
  File? _pageOne;
  bool _tried = false;

  String? get _existingPreview {
    final p = widget.previewPath;
    if (p != null && p.isNotEmpty && File(p).existsSync()) return p;
    return null;
  }

  String? get _coverUrl {
    final u = widget.coverUrl?.trim() ?? '';
    if (u.startsWith('http://') || u.startsWith('https://')) return u;
    return null;
  }

  @override
  void initState() {
    super.initState();
    _maybeRender();
  }

  @override
  void didUpdateWidget(covariant PdfCoverThumb old) {
    super.didUpdateWidget(old);
    if (old.pdfPath != widget.pdfPath || old.previewPath != widget.previewPath) {
      _tried = false;
      _pageOne = null;
      _maybeRender();
    }
  }

  Future<void> _maybeRender() async {
    if (_existingPreview != null || _coverUrl != null || _tried || _inTest) return;
    final pdf = File(widget.pdfPath);
    if (!pdf.existsSync()) return;
    _tried = true;
    final name = widget.cacheName ?? pdf.uri.pathSegments.last;
    try {
      final f = await PdfPages.render(pdf.path, name, 0, asCover: true, maxSide: 400);
      if (mounted && f != null) setState(() => _pageOne = f);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    final preview = _existingPreview;
    final url = _coverUrl;
    if (preview != null) {
      child = WebImage.file(File(preview), fit: BoxFit.contain, alignment: Alignment.center, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => _fallback());
    } else if (url != null) {
      child = Image.network(url, fit: BoxFit.contain, alignment: Alignment.center, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => _localOrFallback());
    } else {
      child = _localOrFallback();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: const Color(0xFFF5E6C8),
        child: SizedBox(height: widget.height, width: double.infinity, child: child),
      ),
    );
  }

  Widget _localOrFallback() {
    final f = _pageOne;
    if (f != null && f.existsSync()) {
      return WebImage.file(f, fit: BoxFit.contain, alignment: Alignment.center, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => _fallback());
    }
    return _fallback();
  }

  Widget _fallback() => Container(
        alignment: Alignment.center,
        color: GColors.maroon,
        child: Text('PDF', style: GText.display(size: 28, color: GColors.goldLight)),
      );
}

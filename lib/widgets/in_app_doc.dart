/// In-app document page: archive.org books, Original PDFs and Guruji's books open INSIDE the app
/// (Android WebView / web iframe), never in an external browser (Dec 13, Goutam).
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../screens/bhakti_bodh.dart' show GurujiBook;
import '../services/device_profile.dart';
import '../services/ebook_download.dart';
import '../services/file_actions.dart';
import '../services/original_pdf.dart';
import '../services/storage.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import '../theme/ios_transitions.dart';
import '../util/io.dart';
import 'ebook_reader.dart';
import 'web_frame.dart';

bool get _inTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

class InAppDocPage extends StatefulWidget {
  const InAppDocPage({super.key, required this.title, required this.url, this.shareUrl});
  final String title;

  /// What is shown (archive.org embed, a PDF, the Docs viewer …).
  final String url;

  /// The link offered by "ब्राउज़र में खोलें" (defaults to [url]).
  final String? shareUrl;
  @override
  State<InAppDocPage> createState() => _InAppDocPageState();
}

class _InAppDocPageState extends State<InAppDocPage> {
  WebViewController? _ctl;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    if (kIsWeb || _inTest) return;
    try {
      _ctl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFFFBF3E4))
        ..setNavigationDelegate(NavigationDelegate(onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        }))
        ..loadRequest(Uri.parse(widget.url));
    } catch (_) {
      _ctl = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (kIsWeb) {
      body = WebFrame(url: widget.url, viewType: 'doc-${widget.url.hashCode}');
    } else if (_ctl != null) {
      body = Stack(children: [
        WebViewWidget(controller: _ctl!),
        if (_progress < 100) LinearProgressIndicator(value: _progress == 0 ? null : _progress / 100, minHeight: 3, color: GColors.saffron, backgroundColor: Colors.transparent),
      ]);
    } else {
      body = Center(child: Text(widget.title, key: const ValueKey('in-app-doc-placeholder')));
    }
    return Scaffold(
      key: const ValueKey('in-app-doc'),
      backgroundColor: GColors.cream,
      appBar: AppBar(
        backgroundColor: GColors.maroon,
        foregroundColor: GColors.goldLight,
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: GText.sans(size: 16, weight: FontWeight.w700, color: GColors.goldLight)),
        actions: [
          IconButton(
            key: const ValueKey('in-app-doc-browser'),
            tooltip: 'ब्राउज़र में खोलें',
            onPressed: () => FileActions.openUrl(widget.shareUrl ?? widget.url),
            icon: const Icon(Icons.open_in_new_rounded),
          ),
        ],
      ),
      // Dec 19 (t731u): on Android the archive.org / document viewer ran under the system gesture
      // bar. Keep it above the bar with 16 px extra clearance.
      body: defaultTargetPlatform == TargetPlatform.android
          ? Padding(
              key: const ValueKey('in-app-doc-bottom-inset'),
              padding: EdgeInsets.only(bottom: readerBottomInset(context)),
              child: body,
            )
          : body,
    );
  }
}

/// Extra clearance kept between a reader and the bottom of the screen on Android.
const double kReaderBottomGap = 16;

/// Android system navigation / gesture bar inset plus [kReaderBottomGap].
double readerBottomInset(BuildContext context) => MediaQuery.viewPaddingOf(context).bottom + kReaderBottomGap;

String _fileNameOf(String url, String id) {
  final segs = Uri.tryParse(url)?.pathSegments.where((s) => s.isNotEmpty).toList() ?? const <String>[];
  final last = segs.isEmpty ? '$id.pdf' : segs.last;
  return last.toLowerCase().endsWith('.pdf') ? last : '$id.pdf';
}

/// Opens an Original PDF / book link IN the app on Android and web:
///  * archive.org items → archive.org book reader in [InAppDocPage];
///  * direct PDFs → Android: download once + pdf.js reader; web: in-page reader;
///  * anything else (an HTML page) → [InAppDocPage].
Future<void> openOriginalPdf(BuildContext context, {required String title, required String url, String id = '', String? cover, String folder = 'granth-pdfs'}) async {
  final u = url.trim();
  if (!(u.startsWith('https://') || u.startsWith('http://'))) {
    Toast.show('PDF का लिंक नहीं मिला');
    return;
  }
  final nav = Navigator.of(context);
  if (archiveOrgId(u) != null || !isDirectPdfUrl(u)) {
    await nav.push(granthRoute(builder: (_) => InAppDocPage(key: ValueKey('doc-$u'), title: title, url: originalPdfViewUrl(u), shareUrl: u)));
    return;
  }
  final fileName = _fileNameOf(u, id.isEmpty ? '${u.hashCode.abs()}' : id);
  final book = GurujiBook(title, fileName, remoteUrl: u, coverUrl: cover);
  if (kIsWeb) {
    await nav.push(granthRoute(builder: (_) => EbookReaderPage(key: ValueKey('ebook-reader-$fileName'), book: book, pdfPath: '', playOpen: false)));
    return;
  }
  final f = File('${Store.I.root.path}/ebooks/$folder/$fileName');
  if (!f.existsSync()) {
    final progress = ValueNotifier<double>(0);
    var shown = true;
    final dialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('original-pdf-download'),
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, p, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: p <= 0 ? null : p, color: GColors.saffron),
            const SizedBox(height: 8),
            Text(p <= 0 ? 'PDF खुल रही है…' : 'PDF खुल रही है… ${(p * 100).round()}%'),
          ]),
        ),
      ),
    ).whenComplete(() => shown = false);
    final err = await downloadEbookPdf(url: u, dest: f, onProgress: (p) => progress.value = p);
    if (shown && nav.canPop()) nav.pop();
    await dialog.catchError((Object _) {});
    if (err != null) {
      // Not a PDF after all (an HTML landing page): show the page itself, still in the app.
      if (err.contains('PDF नहीं')) {
        await nav.push(granthRoute(builder: (_) => InAppDocPage(title: title, url: u)));
      } else if (err != kEbookDownloadCancelled) {
        Toast.show(err);
      }
      return;
    }
  }
  await nav.push(granthRoute(builder: (_) => EbookReaderPage(key: ValueKey('ebook-reader-$fileName'), book: book, pdfPath: f.path, playOpen: !DeviceProfile.I.small)));
}

/// Dec 13: the buttons of an in-chat answer (AI-1 / AI-2 / AI-5): open a Granth / Topic / Pramaan
/// or section, make the Highlight PDF (then "PDF खोलें" right here), open the Original PDF in-app.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../ai/chat_actions.dart';
import '../services/catalog_store.dart';
import '../services/pdf_queue.dart';
import '../state/router.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import 'common.dart';
import 'in_app_doc.dart' show openOriginalPdf;
import 'pdf_sheets.dart' show askPdf, GranthPdfRequest, openDone;

Future<void> runChatAction(BuildContext context, ChatAction a) async {
  switch (a.kind) {
    case 'open':
      final r = a.route;
      if (r != null) AppNav.I.openLink(r);
    case 'pdf_original':
      if (a.url.isEmpty) {
        Toast.show('Original PDF अभी उपलब्ध नहीं है');
        return;
      }
      await openOriginalPdf(context, title: a.title, url: a.url, id: a.granthId);
    case 'pdf_highlight':
      final g = CatalogStore.I.granths.where((g) => g.id == a.granthId).firstOrNull;
      if (g == null) {
        Toast.show('ग्रंथ नहीं मिला — एक बार सिंक करें');
        return;
      }
      if (kIsWeb) {
        // Web: PDFs are not generated in the browser — the Original PDF or the Granth's pramans open.
        Toast.show('वेब पर Highlight PDF नहीं बनती — ग्रंथ खोला जा रहा है');
        if (g.granthUrl.startsWith('http')) {
          await openOriginalPdf(context, title: g.title, url: g.granthUrl, id: g.id);
        } else {
          AppNav.I.openLink('#/pramans?granth=${Uri.encodeQueryComponent(g.id)}');
        }
        return;
      }
      await askPdf(context, GranthPdfRequest(g));
  }
}

class ChatActionBar extends StatefulWidget {
  const ChatActionBar({super.key, required this.actions, required this.runKey});
  final List<ChatAction> actions;
  final String runKey;
  @override
  State<ChatActionBar> createState() => _ChatActionBarState();
}

class _ChatActionBarState extends State<ChatActionBar> {
  static final Set<String> _ran = {};

  @override
  void initState() {
    super.initState();
    for (final a in widget.actions) {
      if (a.auto && _ran.add('${widget.runKey}-${a.kind}')) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) runChatAction(context, a);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hiIds = {for (final a in widget.actions) if (a.kind == 'pdf_highlight') a.granthId};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in widget.actions)
          Pill(
            key: ValueKey('chat-action-${a.kind}-${a.granthId}${a.route ?? ''}'),
            label: a.label,
            icon: switch (a.kind) { 'open' => 'arrow-right', 'pdf_original' => 'book-open', _ => 'file-text' },
            tone: PillTone.maroon,
            onTap: () => runChatAction(context, a),
          ),
      ]),
      if (hiIds.isNotEmpty && !kIsWeb)
        ListenableBuilder(
          listenable: PdfQueue.I,
          builder: (context, _) {
            final job = PdfQueue.I.jobs.where((j) => hiIds.contains(j.granthId)).lastOrNull;
            if (job == null) return const SizedBox.shrink();
            final path = job.filePath;
            return Padding(
              padding: const EdgeInsets.only(top: 10),
              child: path == null
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: GColors.saffron)),
                      const SizedBox(width: 8),
                      Text('PDF बन रही है…', style: GText.sans(size: 13, color: GColors.brown)),
                    ])
                  : Pill(key: const ValueKey('chat-pdf-open'), label: 'PDF खोलें', icon: 'file-text', tone: PillTone.maroon, onTap: () => openDone(context, job, Future<bool>.value(true))),
            );
          },
        ),
    ]);
  }
}

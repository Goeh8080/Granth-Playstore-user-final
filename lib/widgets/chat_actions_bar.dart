/// Dec 13: the buttons of an in-chat answer (AI-1 / AI-2 / AI-5): open a Granth / Topic / Pramaan
/// or section, make the Highlight PDF (then "PDF खोलें" right here), open the Original PDF in-app.
library;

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
          if (a.kind == 'open')
            AiOpenButton(
              key: ValueKey('chat-action-${a.kind}-${a.granthId}${a.route ?? ''}'),
              label: a.label,
              onTap: () => runChatAction(context, a),
            )
          else
            Pill(
              key: ValueKey('chat-action-${a.kind}-${a.granthId}${a.route ?? ''}'),
              label: a.label,
              icon: switch (a.kind) { 'pdf_original' => 'book-open', _ => 'file-text' },
              tone: PillTone.maroon,
              onTap: () => runChatAction(context, a),
            ),
      ]),
      if (hiIds.isNotEmpty)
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

/// Tactile warm maroon/saffron pill button for AI "खोलें" actions (light + dark mode contrast).
class AiOpenButton extends StatelessWidget {
  const AiOpenButton({super.key, required this.label, required this.onTap, this.compact = false});
  final String label;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF3A1D12) : const Color(0xFFFFF4E6);
    final border = dark ? const Color(0xFFE89A48) : const Color(0xFFD97A22);
    final fg = dark ? const Color(0xFFFFE4C4) : GColors.maroon;
    final iconBg = dark ? const Color(0xFF5A2B18) : const Color(0xFFFDE2C2);
    return Pressable(
      scale: 0.96,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 5 : 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: (dark ? Colors.black : GColors.saffronDark).withValues(alpha: dark ? 0.28 : 0.14),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(Icons.open_in_new_rounded, size: compact ? 12 : 14, color: dark ? const Color(0xFFFFB86B) : GColors.saffronDark),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GText.sans(size: compact ? 12 : 13, weight: FontWeight.w700, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

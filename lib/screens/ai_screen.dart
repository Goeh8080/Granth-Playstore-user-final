import 'dart:math' as math;
import '../widgets/chat_actions_bar.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/remote_config.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import '../ai/ai_suggestions.dart';
export '../ai/ai_suggestions.dart' show kAiSuggestions, pickAiSuggestions, pickAiSuggestionItems, AiSuggestion;
import '../ai/quiz_v2_flow.dart';
import '../widgets/quiz_v2_view.dart';
import '../ai/ai_client.dart';
import '../ai/chat_controller.dart';
import '../ai/chat_store.dart';
import '../ai/sanitize.dart';
import '../models/models.dart';
import '../services/analytics.dart';
import '../services/ai_feedback.dart';
import '../services/api.dart';
import '../services/card_pdf.dart';
import '../services/catalog_store.dart';
import '../services/vip_catalog.dart';
import '../services/file_actions.dart';
import '../state/places.dart';
import '../state/router.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';
import '../widgets/granth_image.dart';
import '../widgets/light_markdown.dart';
import '../widgets/overlays.dart';
import '../widgets/panel.dart';

/// Where the AI usage policy page is (the note under the text box links here).
const String kAiPolicyLink = '#/legal?p=ai';

/// तत्त्व AI से पूछे — the chat. The text box ([AiComposer]) is pinned under the page by
/// `HomeShell`; everything else is a normal sliver list inside the shared scroll view.
class AiPanel extends StatefulWidget {
  const AiPanel({super.key});

  @override
  State<AiPanel> createState() => _AiPanelState();
}

class _AiPanelState extends State<AiPanel> {
  final ChatController c = ChatController.I;
  final GlobalKey _lastAnswer = GlobalKey();
  int _tick = 0;
  String? _id;
  final Map<int, Praman> _byId = {};
  List<AiSuggestion> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    _tick = c.tick;
    _id = c.current?.id;
    _suggestions = pickAiSuggestionItems();
    c.addListener(_onChat);
    c.load().then((_) {
      if (mounted) _toBottomIfFresh();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _toBottomIfFresh());
  }

  @override
  void dispose() {
    c.removeListener(_onChat);
    super.dispose();
  }

  ScrollPosition? get _pos => Scrollable.maybeOf(context)?.position;

  /// First visit (nothing saved for this list): show the newest message, not the top.
  void _toBottomIfFresh() {
    if (!mounted || c.messages.isEmpty || Places.y('ai-place') > 0) return;
    _jumpBottom();
  }

  void _jumpBottom({int frames = 4}) {
    void step(int n) {
      if (!mounted) return;
      final p = _pos;
      if (p != null && p.hasContentDimensions && p.userScrollDirection == ScrollDirection.idle) p.jumpTo(p.maxScrollExtent);
      if (n > 1) WidgetsBinding.instance.addPostFrameCallback((_) => step(n - 1));
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => step(frames));
  }

  /// Scrolling that doesn't fight the person: a new question always shows; an answer
  /// scrolls into view only if they were already following the end; switching chats
  /// jumps to the newest message.
  void _onChat() {
    if (!mounted) return;
    final switched = c.current?.id != _id;
    _id = c.current?.id;
    if (c.tick == _tick) return;
    _tick = c.tick;
    final p = _pos;
    final near = p == null || !p.hasContentDimensions || p.maxScrollExtent - p.pixels < 260;
    final last = c.messages.isEmpty ? null : c.messages.last;
    if (last == null) {
      _suggestions = pickAiSuggestionItems();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && (_pos?.hasContentDimensions ?? false)) _pos!.jumpTo(0);
      });
    } else if (switched) {
      _jumpBottom();
    } else if (last.isUser) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final p = _pos;
        if (!mounted || p == null) return;
        p.animateTo(p.maxScrollExtent, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
      });
    } else if (near) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _lastAnswer.currentContext;
        if (!mounted || ctx == null) return;
        Scrollable.ensureVisible(ctx, alignment: 0.04, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
      });
    }
  }

  Praman? _find(int id) {
    if (_byId.isEmpty) {
      for (final p in CatalogStore.I.pramans) {
        final n = int.tryParse(p.id);
        if (n != null) _byId[n] = p;
      }
    }
    return _byId[id];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: RemoteConfig.I, builder: (context, _) => RemoteConfig.I.aiEnabled ? _chat(context) : const _AiOff());

  Widget _chat(BuildContext context) {
    final dx = panelDx();
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final msgs = c.messages;
        final lastAi = msgs.lastIndexWhere((m) => !m.isUser && !m.isAdmin);
        // ज्ञान चर्चा: a question repeated in later messages is shown once.
        final shown = visibleChatIndexes(msgs, activeId: c.quiz?.convId == c.current?.id ? c.quiz?.q.id : null);
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Entry(
                index: 0,
                dx: dx,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: PageHeader(
                    tone: Tone.saffron,
                    icon: 'sparkles',
                    title: 'तत्त्व AI से पूछे',
                    subtitle: 'अपना प्रश्न पूछिए, प्रमाण पाइए',
                    tools: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Pill(
                          key: const ValueKey('ai-history'),
                          icon: 'history',
                          label: 'पुरानी बातचीत',
                          fontSize: 13,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          onTap: () => openChatHistory(context),
                        ),
                        Pill(
                          key: const ValueKey('ai-gyan'),
                          icon: 'book-open',
                          label: 'ज्ञान चर्चा',
                          fontSize: 13,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          onTap: c.sending ? null : () => _gyan(context),
                        ),
                        Pill(
                          key: const ValueKey('ai-new'),
                          icon: 'plus',
                          label: 'नई चैट',
                          tone: PillTone.maroon,
                          fontSize: 13,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          onTap: msgs.isEmpty ? null : c.newChat,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (msgs.isEmpty)
              SliverToBoxAdapter(
                child: Entry(
                  index: 1,
                  dx: dx,
                  child: _Intro(onAsk: (q) => askQuestion(q), suggestions: _suggestions),
                ),
              )
            else
              SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (context, k) {
                  final i = shown[k];
                  final m = msgs[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: m.isUser
                        ? UserBubble(m.text)
                        : m.isAdmin
                        ? AdminBubble(m)
                        : AnswerBubble(key: i == lastAi ? _lastAnswer : ValueKey('ans-${c.current?.id}-$i'), msg: m, question: i > 0 ? msgs[i - 1].text : '', find: _find, chatId: c.current?.id ?? ''),
                  );
                },
              ),
            if (msgs.isNotEmpty)
              SliverToBoxAdapter(
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.topCenter,
                  child: c.sending
                      ? const Padding(padding: EdgeInsets.only(bottom: 14), child: ThinkingBubble())
                      : (c.error != null || (c.current?.pending ?? false))
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _ErrorCard(error: c.error, onRetry: c.retry),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ),
            if (msgs.isNotEmpty && !c.sending && c.offer != null && c.offer!.convId == c.current?.id)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: AskAdminCard(offer: c.offer!, onYes: c.askAdmin, onNo: c.declineOffer),
                ),
              ),
            if (c.offerNext)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: SheetButton(key: const ValueKey('quiz-next'), label: 'नया प्रश्न', icon: 'chevron-right', primary: true, onTap: () => c.nextQuestion()),
                ),
              ),
          ],
        );
      },
    );
  }
}

Future<void> _gyan(BuildContext context) async {
  final flow=AiV2Flow.I;
  final mode=await flow.prepare();
  if(!context.mounted)return;
  if(mode=='legacy'){
    if(!await ChatController.I.startGyan())Toast.show('अभी चर्चा के लिए कोई प्रश्न नहीं है');
  }else if(mode=='ready'){
    await showPop<void>(context,(_)=>_QuizV2Sheet(flow:flow));
  }else if(mode=='auth'){
    Toast.show('ज्ञान चर्चा के लिए Google से साइन इन करें');
  }else if(mode=='disabled'){
    Toast.show('ज्ञान चर्चा अभी admin ने बंद रखी है');
  }
}

String _v2ReportMessage(String status)=>switch(status){
 'queued'=>'रिपोर्ट सुरक्षित है — भेजना बाकी है',
 'sent'=>'यह रिपोर्ट admin को भेजी जा चुकी है',
 'auth'=>'रिपोर्ट के लिए Google से साइन इन करें',
 'legacy_quiz'=>'पुरानी चर्चा की जगह नई ज्ञान चर्चा से प्रश्न की रिपोर्ट भेजें',
 'disabled'=>'इस प्रकार की रिपोर्ट अभी admin ने बंद रखी है',
 _=>'रिपोर्ट सेव नहीं हुई — कम शब्दों में फिर कोशिश करें',
};

class _QuizV2Sheet extends StatelessWidget {
 const _QuizV2Sheet({required this.flow});
 final AiV2Flow flow;
 Future<void> _report(BuildContext context)async{
   final attempt=flow.question?.attemptId, owner=flow.currentOwner;
   final result=await showPop<AiDownResult>(context,(_)=>const AiReasonCard(),blurFocus:true);
   if(result==null||!context.mounted)return;
   if(flow.currentOwner!=owner||flow.question?.attemptId!=attempt){Toast.show(_v2ReportMessage('auth'));return;}
   final status=await flow.reportQuiz(correction:result.correction?result.text:null,reason:result.correction?null:result.text);
   Toast.show(_v2ReportMessage(status));
   if(status=='queued')unawaited(flow.flushReports());
 }
 @override Widget build(BuildContext context)=>ListenableBuilder(listenable:flow,builder:(context,_)=>SheetCard(children:[
   SheetHead(title:'ज्ञान चर्चा',onBack:()=>Navigator.pop(context)),
   QuizV2View(state:flow.state,question:flow.question,grade:flow.grade,reason:flow.exhaustionReason,
     busy:flow.busy||flow.pending,onSource:flow.chooseSource,onAnswer:flow.submit,onNext:flow.canAdvance?flow.next:null,onChangeSource:flow.changeSource,
     onReport:RemoteConfig.I.aiFlagsEnabled&&flow.canReportQuiz?()=>_report(context):null,reportStatus:flow.quizReportStatus),
   if(flow.busy)const Padding(padding:EdgeInsets.only(top:12),child:LinearProgressIndicator()),
   if(flow.errorCode!=null&&!flow.busy)...[
     const SizedBox(height:12),
     Text(flow.errorCode=='auth_required'?'Google से दोबारा साइन इन करें।':flow.errorCode=='question_unavailable'?'यह प्रश्न अब उपलब्ध नहीं है। अगला प्रश्न चुनें।':'अनुरोध पूरा नहीं हुआ। वही अनुरोध फिर भेज सकते हैं।',style:GText.sans(size:14,height:1.5)),
     if(flow.pending)SheetButton(label:'फिर कोशिश करें',onTap:flow.retry),
     if(flow.canAdvance&&flow.grade==null)SheetButton(label:'अगला प्रश्न',onTap:flow.next),
   ],
 ]));
}

/// Sends [q] unless the catalog is not there yet (the answer must rest on granth data).
Future<bool> askQuestion(String q) async {
  final c = ChatController.I;
  if (c.sending) return false;
  if (c.pramans.isEmpty) {
    Toast.show('पहले ग्रंथ-डेटा लोड होने दें, फिर प्रश्न पूछें');
    return false;
  }
  return c.send(q);
}

// ---------------------------------------------------------------------------------------

class _Intro extends StatelessWidget {
  const _Intro({required this.onAsk, required this.suggestions});
  final void Function(String) onAsk;
  final List<AiSuggestion> suggestions;

  @override
  Widget build(BuildContext context) => GCard(
    key: const ValueKey('ai-intro'),
    padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const IconBox(tone: Tone.saffron, icon: 'sparkles', size: 44, radius: 12, iconSize: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text('नमस्ते! पूछिए', style: GText.display(size: 24, color: GColors.maroon, height: 1.3)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'अपना प्रश्न नीचे लिखिए। मैं इसी ऐप के ग्रंथों और प्रमाणों में से सबसे मिलते-जुलते प्रमाण खोजकर उत्तर दूँगा, और हर उत्तर के साथ वे प्रमाण भी दिखाऊँगा जिन पर वह टिका है।',
          style: GText.sans(size: 15, color: GColors.muted, height: 1.65),
        ),
        const SizedBox(height: 14),
        Text(
          'कुछ सुझाव',
          style: GText.sans(size: 13, weight: FontWeight.w700, color: GColors.brown),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in suggestions)
              Pill(key: ValueKey('ai-sug-${s.title}'), label: s.title, tone: PillTone.topic, fontSize: 14, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), onTap: () { Analytics.I.fb('ai_suggestion_tap', {'suggestion_id': s.id}); onAsk(s.title); }),
          ],
        ),
        const SizedBox(height: 14),
        const _Caution(),
      ],
    ),
  );
}

/// "AI गलती कर सकता है, मूल ग्रंथ से मिलाएँ" + the policy link.
class _Caution extends StatelessWidget {
  const _Caution({this.size = 12.5});
  final double size;
  @override
  Widget build(BuildContext context) => Pressable(
    onTap: () => AppNav.I.openLink(kAiPolicyLink),
    scale: 0.99,
    child: Text.rich(
      TextSpan(
        style: GText.sans(size: size, color: GColors.muted, height: 1.5),
        children: [
          const TextSpan(text: 'AI गलती कर सकता है, मूल ग्रंथ से मिलाएँ · '),
          TextSpan(
            text: 'AI उपयोग नीति',
            style: GText.sans(size: size, weight: FontWeight.w700, color: GColors.maroon, height: 1.5).copyWith(decoration: TextDecoration.underline),
          ),
        ],
      ),
    ),
  );
}

class UserBubble extends StatelessWidget {
  const UserBubble(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [GColors.maroonLight, GColors.maroon]),
          borderRadius: BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(5)),
        ),
        child: SelectableText(text, style: GText.sans(size: 16, color: GColors.paper, height: 1.55)),
      ),
    ),
  );
}

class _Avatar extends StatelessWidget {
  const _Avatar();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 2),
    child: IconBox(tone: Tone.saffron, icon: 'sparkles', size: 32, radius: 10, iconSize: 17),
  );
}

class AnswerBubble extends StatefulWidget {
  const AnswerBubble({super.key, required this.msg, required this.question, required this.find, this.chatId = ''});
  final ChatMsg msg;
  final String question;
  final Praman? Function(int id) find;
  final String chatId;

  @override
  State<AnswerBubble> createState() => _AnswerBubbleState();
}

class _AnswerBubbleState extends State<AnswerBubble> {
  final _card = GlobalKey();
  bool _busy = false;

  ChatMsg get msg => widget.msg;
  String get _fkey => '${widget.chatId}-${msg.at}';

  /// Never shows a raw "id-467": known ids become the praman's name, unknown ones are dropped.
  String get _text => sanitizeAiText(msg.text, (id) => widget.find(id)?.title);
  List<AiRef> get _shownRefs => [for (final r in msg.refs) if (r.type != 'note') r];
  String get _plain => markdownPlain(_text);

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _plain));
    Toast.show('उत्तर कॉपी हो गया');
  }

  Future<void> _share() async {
    final q = widget.question.isEmpty ? '' : 'प्रश्न: ${widget.question}\n\n';
    await FileActions.shareText('तत्त्व AI', '$q$_plain\n\n— तत्त्व AI, ग्रंथ प्रबंधन (AI गलती कर सकता है, मूल ग्रंथ से मिलाएँ)');
  }

  void _up() {
    final was = AiFeedback.I.vote(_fkey) == 1;
    AiFeedback.I.up(_fkey);
    if (!was) {
      Analytics.I.fb('ai_feedback', {'kind': 'up'});
      Toast.show('धन्यवाद! आपकी राय दर्ज हो गई');
    }
  }

  bool _flagBusy=false;
  Future<bool> _tryV2({required String question,required String answer,String? correction,String? reason})async{
    final status=await AiV2Flow.I.tryReportChat(correction==null?_fkey:'$_fkey:c',question:question,answer:answer,correction:correction,reason:reason,legacyQuiz:msg.quizQuestion!=null||msg.quizResult!=null);
    if(status=='legacy')return false;
    Toast.show(_v2ReportMessage(status));
    if(status=='queued')unawaited(AiV2Flow.I.flushReports());
    return true;
  }
  Future<void> _down() async {
    if(_flagBusy)return;
    final existing=AiV2Flow.I.reportStatus(_fkey);
    if(existing!=null)return Toast.show(_v2ReportMessage(existing));
    if(AiFeedback.I.vote(_fkey)==-1)return Toast.show(AiFeedback.I.isQueued(_fkey)?'रिपोर्ट सुरक्षित है — इंटरनेट मिलने पर भेजेंगे':'यह उत्तर पहले ही admin को भेजा जा चुका है');
    _flagBusy=true;
    final owner=AiV2Flow.I.currentOwner;
    try{
      final r=await showPop<AiDownResult>(context,(_)=>const AiReasonCard(),blurFocus:true);
      if(r==null||!mounted)return;
      if(owner!=AiV2Flow.I.currentOwner)return Toast.show(_v2ReportMessage('auth'));
      if(await _tryV2(question:widget.question,answer:_plain,correction:r.correction?r.text:null,reason:r.correction?null:r.text))return;
      if(r.correction){
        unawaited(AiFeedback.I.correct(_fkey,question:widget.question,answer:_plain,correction:r.text,chat:widget.chatId));
        if(mounted)setState(()=>_corrSent=true);
      }else{
        unawaited(AiFeedback.I.down(_fkey,question:widget.question,answer:_plain,reason:r.text,chat:widget.chatId,quiz:_quizFlag()));
      }
      Analytics.I.fb('ai_feedback', {'kind': 'down'});
      Toast.show('धन्यवाद! रिपोर्ट admin को जाँच के लिए भेजी जा रही है');
    }finally{_flagBusy=false;}
  }
  /// A 👎 on a quiz card: the question, its options and (when graded) the right / picked option.
  Map<String,Object?>? _quizFlag(){
    final q=msg.quizQuestion;
    if(q==null)return null;
    final res=msg.quizResult;
    final sel=msg.quizSelection;
    final pick=sel==null?-1:quizOptionIndex(q.options,sel);
    return AiFeedback.quizFlag(
      questionId:q.id,text:q.text,options:q.options,
      correctIndex:res?.correctIndexIn(q.options,selected:sel),
      selectedIndex:res!=null?res.selectedIndexIn(q.options,sel):(pick<0?null:pick),
    );
  }
  bool _corrSent=false;
  Future<void> _sendCorrection()async{
    final c=msg.correction;
    if(c==null||_corrSent||_flagBusy)return;
    if(c.text.trim().isEmpty)return Toast.show('सुधार खाली है');
    _flagBusy=true;
    try{
      if(await _tryV2(question:c.question.isNotEmpty?c.question:widget.question,answer:c.answer,correction:c.text))return;
      unawaited(AiFeedback.I.correct(_fkey,question:c.question.isNotEmpty?c.question:widget.question,answer:c.answer,correction:c.text,chat:widget.chatId));
      if(mounted)setState(()=>_corrSent=true);
      Toast.show('धन्यवाद! आपका सुधार admin को जाँच के लिए भेजा जा रहा है');
    }finally{_flagBusy=false;}
  }

  Future<void> _cardPdf() async {
    if (_busy) return;
    final how = await showPop<String>(context, (ctx) => const CardPdfChoice());
    if (how == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final f = await CardPdf.build(_card, CardPdf.fileName(widget.question.isEmpty ? 'तत्त्व AI उत्तर' : widget.question));
      if (f == null) return Toast.show('कार्ड PDF नहीं बन सका');
      if (how == 'save') {
        Toast.show(await CardPdf.save(f) ? 'कार्ड PDF सेव हो गई' : 'सेव नहीं हो सका');
      } else {
        await CardPdf.share(f);
      }
    } catch (_) {
      Toast.show('कार्ड PDF नहीं बन सका');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A fresh verdict explains itself after the options are colored; the next question comes last.
  Widget _maybeReveal(Widget card) => msg.quizResult != null && msg.quizQuestion == null
      ? QuizReveal(at: msg.at, child: card)
      : msg.quizQuestion != null && msg.quizResult == null
      ? QuizReveal(at: msg.at, late: true, child: card)
      : card;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable:AiV2Flow.I,builder:(context,_)=>_answer(context));
  Widget _answer(BuildContext context) {
    final cited = [
      for (final id in msg.cited) ?widget.find(id),
      // VIP citations: the catalog copy when this user may browse it, else the citation's own
      // picture, title, granth, page and description (any user may open a cited VIP pramaan).
      for (final v in msg.vipCitations)
        ?resolveVipCitation(v.id, catalog: CatalogStore.I.pramans, citation: v),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Avatar(),
        const SizedBox(width: 8),
        Expanded(
          child: RepaintBoundary(
            key: _card,
            child: _maybeReveal(GCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Long-press selects a word and shows Copy; handles extend the selection.
                  if (msg.quizResult != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Align(alignment: Alignment.centerLeft, child: QuizResultChip(msg.quizResult!))),
                  SelectionArea(child: LightMarkdown(_text, size: 15.5)),
                  if (msg.quizQuestion != null) ...[
                    const SizedBox(height: 10),
                    QuizOptions(question: msg.quizQuestion!, selected: msg.quizSelection, result: msg.quizResult,
                      onAnswer: ChatController.I.canAnswerCard(widget.chatId, msg) ? (o) => ChatController.I.answerQuiz(o, questionId: msg.quizQuestion!.id) : null),
                    // After the verdict: the praman the question came from (tap opens it).
                    if (msg.quizResult != null && msg.quizQuestion!.pramanId != null && !msg.cited.contains(msg.quizQuestion!.pramanId))
                      if (widget.find(msg.quizQuestion!.pramanId!) case final p?) ...[
                        const SizedBox(height: 6),
                        Text('प्रमाण', key: const ValueKey('quiz-praman-label'), style: GText.sans(size: 12.5, weight: FontWeight.w700, color: GColors.brown)),
                        const SizedBox(height: 6),
                        PramanPreview(p),
                      ],
                  ],
                  if (msg.actions.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ChatActionBar(key: ValueKey('chat-actions-$_fkey'), actions: msg.actions, runKey: _fkey),
                  ],
                  if (_shownRefs.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'आधार प्रमाण',
                      style: GText.sans(size: 12.5, weight: FontWeight.w700, color: GColors.brown),
                    ),
                    const SizedBox(height: 6),
                    AiRefPills(_shownRefs, find: widget.find),
                    for (final p in cited.take(2)) Padding(padding: const EdgeInsets.only(top: 8), child: PramanPreview(p)),
                  ] else if (cited.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'आधार प्रमाण',
                      style: GText.sans(size: 12.5, weight: FontWeight.w700, color: GColors.brown),
                    ),
                    const SizedBox(height: 6),
                    _Citations(cited),
                    for (final p in cited.take(2)) Padding(padding: const EdgeInsets.only(top: 8), child: PramanPreview(p)),
                  ],
                  if (msg.sources.isNotEmpty) ...[const SizedBox(height: 10), BookSourceLinks(msg.sources)],
                  if (msg.correction != null && msg.correction!.text.trim().isNotEmpty && RemoteConfig.I.aiFlagsEnabled) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Pill(
                        key: const ValueKey('ai-send-correction'),
                        icon: 'send',
                        label: AiV2Flow.I.reportStatus('$_fkey:c')=='queued'?'सुधार भेजना बाकी':AiV2Flow.I.reportStatus('$_fkey:c')=='sent'?'सुधार भेजा ✓':_corrSent?'सुधार भेजा ✓':'सुधार एडमिन को भेजें',
                        tone: PillTone.topic,
                        onTap: _corrSent||AiV2Flow.I.reportStatus('$_fkey:c')!=null?null:_sendCorrection,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  ListenableBuilder(
                    listenable: AiFeedback.I,
                    builder: (context, _) {
                      final v = AiFeedback.I.vote(_fkey);
                      final v2=AiV2Flow.I.reportStatus(_fkey);
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Pill(key: const ValueKey('ai-up'), icon: 'thumbs-up', label: v == 1 ? 'पसंद ✓' : 'पसंद', tone: v == 1 ? PillTone.topic : PillTone.plain, onTap: _up),
                          if (RemoteConfig.I.aiFlagsEnabled)
                            Pill(key: const ValueKey('ai-down'), icon: 'thumbs-down', label: v2=='queued'?'भेजना बाकी':v2=='sent'?'भेजा ✓':v == -1 ? (AiFeedback.I.isQueued(_fkey) ? 'भेजना बाकी' : 'भेजा ✓') : 'गलत', tone: v == -1||v2!=null ? PillTone.topic : PillTone.plain, onTap: _down),
                          Pill(key: const ValueKey('ai-share'), icon: 'share-2', label: 'शेयर', onTap: _share),
                          Pill(key: const ValueKey('ai-copy'), icon: 'copy', label: 'कॉपी', onTap: _copy),
                          Pill(key: const ValueKey('ai-card-pdf'), icon: 'file-text', label: _busy ? 'बन रही…' : 'कार्ड PDF', onTap: _cardPdf),
                        ],
                      );
                    },
                  ),
                ],
              ),
            )),
          ),
        ),
      ],
    );
  }
}

/// What the 👎 sheet pops: a reason (`correction:false`) or a user correction (`correction:true`).
typedef AiDownResult = ({String text, bool correction});

/// 👎: an optional reason, then Send; or "सुधार भेजें" with the correct answer. Pops an [AiDownResult], or null when closed.
class AiReasonCard extends StatefulWidget {
  const AiReasonCard({super.key});
  @override
  State<AiReasonCard> createState() => _AiReasonCardState();
}

class _AiReasonCardState extends State<AiReasonCard> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FrostCard(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('इस उत्तर में क्या गलत है?', style: GText.script(size: 19, color: GColors.maroon)),
        const SizedBox(height: 4),
        Text('यह प्रश्न और उत्तर admin को जाँच के लिए भेजा जाएगा। कारण लिखना ज़रूरी नहीं।', style: GText.sans(size: 13.5, color: GColors.muted, height: 1.45)),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('ai-reason'),
          controller: _c,
          maxLines: 3,
          minLines: 2,
          maxLength: 2000,
          style: GText.sans(size: 15),
          decoration: InputDecoration(
            hintText: 'कारण (वैकल्पिक) या सही जानकारी',
            filled: true,
            fillColor: GColors.cream,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: GColors.creamDark),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SheetButton(
          key: const ValueKey('ai-reason-correct'),
          icon: 'send',
          label: 'सुधार भेजें',
          onTap: () {
            final t = _c.text.trim();
            if (t.isEmpty) return Toast.show('पहले सही जानकारी लिखें, फिर सुधार भेजें');
            Navigator.pop<AiDownResult>(context, (text: t, correction: true));
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: SheetButton(key: const ValueKey('ai-reason-cancel'), label: 'रहने दें', onTap: () => Navigator.pop(context)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SheetButton(key: const ValueKey('ai-reason-send'), label: 'भेजें', primary: true, onTap: () {if(_c.text.trim().runes.length>300){Toast.show('कारण 300 अक्षरों तक रखें; लंबा सुधार अलग से भेजें');return;}Navigator.pop<AiDownResult>(context,(text:_c.text.trim(),correction:false));}),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Card PDF: share it or save it to the phone. Pops 'share' / 'save', or null.
class CardPdfChoice extends StatelessWidget {
  const CardPdfChoice({super.key});
  @override
  Widget build(BuildContext context) => FrostCard(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('कार्ड PDF', style: GText.script(size: 19, color: GColors.maroon)),
        const SizedBox(height: 4),
        Text('यह कार्ड जैसा ऐप में दिखता है, वैसा ही PDF बनेगा।', style: GText.sans(size: 13.5, color: GColors.muted, height: 1.45)),
        const SizedBox(height: 12),
        SheetButton(key: const ValueKey('card-pdf-share'), icon: 'share-2', label: 'शेयर करें', primary: true, onTap: () => Navigator.pop(context, 'share')),
        const SizedBox(height: 8),
        SheetButton(key: const ValueKey('card-pdf-save'), icon: 'folder-down', label: 'फ़ोन में सेव करें', onTap: () => Navigator.pop(context, 'save')),
      ],
    ),
  );
}

void openPraman(Praman p) {
  Analytics.I.aiCiteTap(p.granthId.isEmpty ? null : p.granthId);
  AppNav.I.openLink('#/pramans?id=${Uri.encodeComponent(p.id)}');
}

class _Citations extends StatelessWidget {
  const _Citations(this.pramans);
  final List<Praman> pramans;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final p in pramans.take(kMaxPramanShown))
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth),
            child: Pill(
              key: ValueKey('ai-cite-${p.id}'),
              label: '📖 ${p.granthTitle.isEmpty ? 'ग्रंथ' : p.granthTitle} › ${p.title}',
              tone: PillTone.topic,
              maxLines: 2,
              fontSize: 12.5,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              onTap: () => openPraman(p),
            ),
          ),
      ],
    ),
  );
}

/// A small card for one cited praman: thumbnail (when it has a picture) + title + a snippet.
class PramanPreview extends StatelessWidget {
  const PramanPreview(this.p, {super.key});
  final Praman p;

  @override
  Widget build(BuildContext context) {
    final img = mediaPath(p.imagePath) ?? mediaPath(p.granthImage);
    final snippet = p.description.trim().isEmpty ? p.topicTitle : p.description.trim();
    return Pressable(
      onTap: () => openPraman(p),
      scale: 0.985,
      child: Container(
        key: ValueKey('ai-preview-${p.id}'),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: GColors.cream,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: GColors.creamDark),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (img != null) ...[GranthImage(path: img, kind: ShotKind.thumb), const SizedBox(width: 10)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GText.script(size: 15, color: GColors.maroon),
                  ),
                  if (snippet.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        snippet,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GText.sans(size: 13, color: GColors.muted, height: 1.45),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: AiOpenButton(
                      label: 'खोलें',
                      compact: true,
                      onTap: () => openPraman(p),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ThinkingBubble extends StatefulWidget {
  const ThinkingBubble({super.key});
  @override
  State<ThinkingBubble> createState() => _ThinkingBubbleState();
}

class _ThinkingBubbleState extends State<ThinkingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = !MediaQuery.disableAnimationsOf(context);
    if (on && !_started) {
      _a.repeat();
      _started = true;
    } else if (!on && _started) {
      _a.stop();
      _started = false;
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('ai-thinking'),
    children: [
      const _Avatar(),
      const SizedBox(width: 8),
      Flexible(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: GColors.paper,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: GColors.creamDark),
          ),
          child: AnimatedBuilder(
            animation: _a,
            builder: (context, _) {
              final t = _started ? _a.value : 0.0;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'सोच रहा हूँ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GText.sans(size: 15, color: GColors.muted, weight: FontWeight.w500),
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.only(left: 3),
                      child: Opacity(
                        opacity: _started ? (0.25 + 0.75 * math.max(0.0, math.sin((t * 2 - i * 0.28) * math.pi))).clamp(0.25, 1.0) : 0.7,
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(color: GColors.saffron, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ],
  );
}

/// A message from the admin (an answer to a question the user sent), shown apart from AI answers.
class AdminBubble extends StatelessWidget {
  const AdminBubble(this.msg, {super.key});
  final ChatMsg msg;

  @override
  Widget build(BuildContext context) => GCard(
    key: const ValueKey('admin-msg'),
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'admin का संदेश आया',
          style: GText.sans(size: 13, weight: FontWeight.w700, color: GColors.maroon),
        ),
        if (msg.ask != null) ...[const SizedBox(height: 4), Text('आपका प्रश्न: ${msg.ask}', style: GText.sans(size: 12.5, color: GColors.muted, height: 1.5))],
        const SizedBox(height: 8),
        SelectableText(msg.text, style: GText.sans(size: 15, color: GColors.brown, height: 1.6)),
      ],
    ),
  );
}

/// "क्या आप यह प्रश्न admin को भेजना चाहेंगे?" with हाँ / नहीं.
class AskAdminCard extends StatelessWidget {
  const AskAdminCard({super.key, required this.offer, required this.onYes, required this.onNo});
  final AdminOffer offer;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) => GCard(
    key: const ValueKey('ask-admin'),
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'क्या आप इसे एडमिन को भेजना चाहते हैं?',
          style: GText.sans(size: 15, weight: FontWeight.w600, color: GColors.brown, height: 1.5),
        ),
        if (offer.message != null) ...[const SizedBox(height: 6), Text(offer.message!, style: GText.sans(size: 13, color: GColors.muted, height: 1.5))],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (offer.canRetry) SheetButton(key: const ValueKey('ask-admin-yes'), label: offer.sending ? 'भेज रहे हैं…' : 'हाँ, एडमिन को भेजें', icon: 'send', primary: true, enabled: !offer.sending, onTap: onYes),
            SheetButton(key: const ValueKey('ask-admin-no'), label: 'नहीं', icon: 'x', onTap: onNo),
          ],
        ),
      ],
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.error, required this.onRetry});
  final AiException? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _Avatar(),
      const SizedBox(width: 8),
      Expanded(
        child: GCard(
          key: const ValueKey('ai-error'),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(error?.message ?? 'इस प्रश्न का उत्तर अभी नहीं मिला। कृपया फिर कोशिश करें।', style: GText.sans(size: 15, color: GColors.brown, height: 1.6)),
              const SizedBox(height: 4),
              Text('आपका प्रश्न ऊपर सुरक्षित है — दोबारा लिखने की ज़रूरत नहीं।', style: GText.sans(size: 12.5, color: GColors.muted, height: 1.5)),
              const SizedBox(height: 12),
              SheetButton(key: const ValueKey('ai-retry'), label: 'फिर कोशिश करें', icon: 'refresh-cw', primary: true, onTap: onRetry),
            ],
          ),
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------------------

/// The text box + send button + the AI-can-be-wrong note, pinned under the page.
class AiComposer extends StatefulWidget {
  const AiComposer({super.key});
  @override
  State<AiComposer> createState() => _AiComposerState();
}

class _AiComposerState extends State<AiComposer> {
  final ChatController c = ChatController.I;

  Future<void> _send() async {
    final t = c.input.text.trim();
    if (t.isEmpty || c.sending) return;
    if (c.pramans.isEmpty) {
      Toast.show('पहले ग्रंथ-डेटा लोड होने दें, फिर प्रश्न पूछें');
      return;
    }
    c.input.clear();
    HapticFeedback.selectionClick();
    final ok = await c.send(t);
    if (!ok && c.input.text.isEmpty) c.input.text = t;
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: GColors.cream,
      border: const Border(top: BorderSide(color: GColors.creamDark)),
      boxShadow: [BoxShadow(color: GColors.shadow(0.08), blurRadius: 14, offset: const Offset(0, -4))],
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListenableBuilder(
              listenable: Listenable.merge([c, c.input]),
              builder: (context, _) {
                final empty = c.input.text.trim().isEmpty;
                final can = !empty && !c.sending;
                final n = c.input.text.length;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: GColors.paper,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: GColors.saffron.withValues(alpha: 0.55), width: 1.2),
                          boxShadow: [BoxShadow(color: GColors.shadow(0.06), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 2, 12, 2),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            TextField(
                              key: const ValueKey('ai-input'),
                              controller: c.input,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: kQuestionMax,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.newline,
                              textCapitalization: TextCapitalization.sentences,
                              cursorColor: GColors.saffron,
                              style: GText.sans(size: 16, height: 1.5),
                              buildCounter: (context, {required currentLength, required isFocused, required maxLength}) => null,
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                hintText: 'अपना प्रश्न लिखिए…',
                                hintStyle: GText.sans(size: 16, color: GColors.muted),
                                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                            ),
                            if (n > kQuestionMax - 100)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text('$n/$kQuestionMax', style: GText.sans(size: 11, color: n >= kQuestionMax ? GColors.maroon : GColors.muted)),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pressable(
                      key: const ValueKey('ai-send'),
                      onTap: can ? _send : null,
                      enabled: can,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(color: can ? GColors.maroon : GColors.creamDark, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: c.sending
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: GColors.saffron))
                            : GIcon('send', size: 21, color: can ? GColors.paper : GColors.muted),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 5),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: _Caution(size: 11.5)),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------------------

String _when(int ms) {
  if (ms <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String t(int n) => n.toString().padLeft(2, '0');
  return '${t(d.day)}/${t(d.month)}/${d.year} ${t(d.hour)}:${t(d.minute)}';
}

Future<void> openChatHistory(BuildContext context) async {
  await ChatController.I.load();
  if (!context.mounted) return;
  await showPop<void>(context, (ctx) => const _HistorySheet());
}

class _HistorySheet extends StatelessWidget {
  const _HistorySheet();

  @override
  Widget build(BuildContext context) {
    final c = ChatController.I;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => SheetCard(
        maxWidth: 480,
        children: [
          SheetHead(title: 'पुरानी बातचीत', onBack: () => Navigator.pop(context)),
          if (c.chats.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'अभी कोई बातचीत सेव नहीं है।',
                textAlign: TextAlign.center,
                style: GText.sans(size: 15, color: GColors.muted),
              ),
            )
          else ...[
            for (final i in c.chats)
              Padding(
                key: ValueKey('chat-${i.id}'),
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Pressable(
                        onTap: () async {
                          Navigator.pop(context);
                          await c.open(i.id);
                        },
                        scale: 0.985,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: i.id == c.current?.id ? GColors.pillTopic : GColors.cream,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: GColors.creamDark),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                i.title.isEmpty ? 'नई बातचीत' : i.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GText.sans(size: 15, weight: FontWeight.w600, color: GColors.maroon, height: 1.4),
                              ),
                              const SizedBox(height: 2),
                              Text('${_when(i.updated)} · ${i.count} संदेश', style: GText.sans(size: 12, color: GColors.muted)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Pressable(
                      key: ValueKey('chat-del-${i.id}'),
                      onTap: () async {
                        if (await confirmPop(context, 'यह बातचीत मिटा दें?')) await c.delete(i.id);
                      },
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: GIcon('trash-2', size: 20, color: GColors.maroon),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            SheetButton(
              key: const ValueKey('chat-clear-all'),
              label: 'सारी बातचीत मिटाएँ',
              icon: 'trash-2',
              onTap: () async {
                if (await confirmPop(context, 'सारी AI बातचीत इस फ़ोन से मिटा दें? यह वापस नहीं आएगी।')) {
                  await c.clearAll();
                  Toast.show('AI बातचीत मिटा दी गई');
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// `ai_enabled: false` in the remote config: a friendly note instead of the chat.
class _AiOff extends StatelessWidget {
  const _AiOff();
  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: EmptyState(
      key: const ValueKey('ai-off'),
      title: 'तत्त्व AI अभी बंद है',
      body: 'यह सुविधा कुछ समय के लिए रोकी गई है। कृपया थोड़ी देर बाद फिर देखिए।',
      actionLabel: 'होम पर जाएँ',
      onAction: () => AppNav.I.go('#/dashboard'),
    ),
  );
}

/// Worker w3 `refs`: tappable pills that open app routes. Cited refs are prominent (topic tone,
/// bold); related ones (topic/granth of a cited praman, suggestions) are plain and smaller.
/// Goutam (Nov 10): at most 5 pramaan under one answer (cited ones first).
const kMaxPramanShown = 5;

class AiRefPills extends StatelessWidget {
  const AiRefPills(this.refs, {super.key, required this.find});
  final List<AiRef> refs;
  final Praman? Function(int id) find;

  static String _icon(String t) => switch (t) {
    'praman' => '📖',
    'topic' => '🏷️',
    'granth' => '📚',
    _ => '📝',
  };

  String _label(AiRef r) {
    var t = r.title;
    if (r.type == 'praman') {
      final p = find(r.id);
      if (t.isEmpty) t = p?.title ?? '';
      if (p != null && p.granthTitle.isNotEmpty && !t.contains('›')) t = '${p.granthTitle} › $t';
    }
    if (t.isEmpty) {
      t = switch (r.type) {
        'praman' => 'प्रमाण',
        'topic' => 'विषय',
        'granth' => 'ग्रंथ',
        _ => 'स्रोत',
      };
    }
    return '${_icon(r.type)} $t';
  }

  void _open(AiRef r) {
    final route = r.route;
    if (route == null) return;
    if (r.type == 'praman') Analytics.I.aiCiteTap(find(r.id)?.granthId.isEmpty == false ? find(r.id)!.granthId : null);
    AppNav.I.openLink(route);
  }

  @override
  Widget build(BuildContext context) {
    final shown = refs.where((r) => r.type != 'note'); // t184: admin notes are never shown as refs
    final sorted = [...shown.where((r) => r.cited), ...shown.where((r) => !r.cited)].take(kMaxPramanShown);
    return LayoutBuilder(
      builder: (context, c) => Wrap(
        key: const ValueKey('ai-refs'),
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (i, r) in sorted.indexed)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth),
              child: Pill(
                key: ValueKey('ai-ref-$i-${r.type}-${r.id}'),
                label: _label(r),
                tone: r.cited ? PillTone.topic : PillTone.plain,
                maxLines: 2,
                fontSize: r.cited ? 12.5 : 11.5,
                weight: r.cited ? FontWeight.w700 : FontWeight.w500,
                padding: r.cited ? const EdgeInsets.symmetric(horizontal: 10, vertical: 7) : const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                onTap: r.route == null ? null : () => _open(r),
              ),
            ),
        ],
      ),
    );
  }
}

/// SRJM book citations under an answer: small links; a tap opens the url outside the app.
class BookSourceLinks extends StatelessWidget {
  const BookSourceLinks(this.sources, {super.key});
  final List<BookSource> sources;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('ai-book-sources'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'पुस्तक स्रोत',
        style: GText.sans(size: 12.5, weight: FontWeight.w700, color: GColors.brown),
      ),
      const SizedBox(height: 4),
      for (final (i, s) in sources.indexed)
        InkWell(
          key: ValueKey('ai-book-src-$i'),
          onTap: s.hasLink ? () => openAppOrExternalUrl(s.url) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '📖 ${s.label}',
              style: GText.sans(size: 12.5, color: s.hasLink ? GColors.maroon : GColors.muted, height: 1.4).copyWith(decoration: s.hasLink ? TextDecoration.underline : null),
            ),
          ),
        ),
    ],
  );
}


/// ज्ञान चर्चा `quiz_result`: ✓ सही / ✗ गलत / • neutral, with the Worker's feedback.
class QuizResultChip extends StatelessWidget {
  const QuizResultChip(this.r, {super.key});
  final QuizResult r;
  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (r.correct) {
      true => ('✓ सही उत्तर', const Color(0xFFE3F4E6), const Color(0xFF1E6B34)),
      false => ('✗ सही नहीं', const Color(0xFFFBE4E1), const Color(0xFF9A2A1F)),
      null => ('• उत्तर देखा', GColors.cream, GColors.brown),
    };
    return Container(
      key: ValueKey('quiz-result-${r.correct}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(r.feedback.isEmpty ? label : '$label · ${r.feedback}', style: GText.sans(size: 13, weight: FontWeight.w600, color: fg, height: 1.35)),
    );
  }
}

/// Verdicts come only from the worker after submit; never guess a correct option.
///
/// Card-style options (the earlier ज्ञान चर्चा look: white card, gold border, bold maroon text,
/// like [SheetButton]). After the worker's verdict: a right pick turns green; a wrong pick turns
/// every wrong option red and the right one green (when the worker names it).
class QuizOptions extends StatelessWidget {
  const QuizOptions({super.key, required this.question, this.selected, this.result, this.onAnswer});
  final QuizQuestion question;
  final String? selected;
  final QuizResult? result;
  final void Function(String)? onAnswer;

  static const kGreenBg = Color(0xFFE3F4E6), kGreen = Color(0xFF1E6B34), kGreenLine = Color(0xFF3C9A5A);
  static const kRedBg = Color(0xFFFBE4E1), kRed = Color(0xFF9A2A1F), kRedLine = Color(0xFFD0574A);

  @override
  Widget build(BuildContext context) {
    final r = result;
    final opts = question.options;
    // The pick is saved on the question at tap time, so it shows (gold) while the verdict is on its way.
    final sel = (r ?? const QuizResult(questionId: '')).selectedIndexIn(opts, selected);
    final right = r?.correctIndexIn(opts, selected: selected);
    final active = r == null && onAnswer != null;
    return Column(key: const ValueKey('quiz-options'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, option) in opts.indexed)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Builder(builder: (context) {
          // 'right' | 'wrong' | 'picked' (no verdict) | null (plain card)
          final tone = r == null || r.correct == null
              ? (sel == i ? 'picked' : null)
              : i == right
              ? 'right'
              // Pick unknown (free-text answer): only the right option is painted, nothing red.
              // A wrong pick: the pick and every other wrong option red, the right one green.
              : r.correct == false && (sel == i || (right != null && sel != null))
              ? 'wrong'
              : null;
          final (bg, line, fg) = switch (tone) {
            'right' => (kGreenBg, kGreenLine, kGreen),
            'wrong' => (kRedBg, kRedLine, kRed),
            'picked' => (Color(0xFFFDF6E3), GColors.gold, GColors.maroon),
            _ => (Colors.white, GColors.gold, GColors.maroon),
          };
          final mark = tone == 'right' ? '✓ ' : tone == 'wrong' && sel == i ? '✗ ' : '';
          return Semantics(
            button: true, selected: sel == i,
            child: Pressable(key: ValueKey('quiz-opt-$i'), onTap: active ? () => onAnswer!(option) : null,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 160),
                opacity: r == null && onAnswer == null ? 0.6 : (r != null && tone == null ? 0.75 : 1),
                child: AnimatedContainer(
                  key: ValueKey('quiz-opt-card-$i-${tone ?? 'plain'}'),
                  duration: const Duration(milliseconds: 180),
                  constraints: const BoxConstraints(minHeight: 52),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: line, width: tone == 'right' || tone == 'wrong' ? 1.5 : 1),
                  ),
                  child: Text('$mark$option', textAlign: TextAlign.center, style: GText.sans(size: 16, weight: FontWeight.w700, color: fg, height: 1.4)),
                ),
              ),
            ),
          );
        })),
    ]);
  }
}

/// ज्ञान चर्चा: a fresh verdict's explanation (and the next question) fade in only after the
/// tapped option has turned green/red. Older messages (history) show at once.
class QuizReveal extends StatelessWidget {
  const QuizReveal({super.key, required this.child, required this.at, this.late = false});
  final Widget child;
  final int at;
  final bool late;
  @override
  Widget build(BuildContext context) {
    if (DateTime.now().millisecondsSinceEpoch - at > 4000) return child;
    return TweenAnimationBuilder<double>(
      key: const ValueKey('quiz-reveal'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: late ? 1100 : 750),
      curve: Interval(late ? 0.6 : 0.45, 1, curve: Curves.easeOut),
      builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child)),
      child: child,
    );
  }
}

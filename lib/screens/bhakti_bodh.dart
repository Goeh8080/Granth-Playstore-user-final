import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/file_actions.dart';
import '../services/media_manifest.dart';
import '../services/storage.dart';
import '../state/toast.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';

/// CP10 (Goutam) — भक्ति बोध, opened only from the ☰ menu (never on the dashboard): two
/// square cards, आरती (the three daily aartis; a tap plays its video) and गुरुजी की पुस्तकें
/// (every book of the eBook app, in our look). Books are NOT bundled: each PDF is downloaded
/// from its link the first time it is opened, then kept on the phone.
class BhaktiBodhPage extends StatelessWidget {
  const BhaktiBodhPage({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BhaktiBodhPage()));

  @override
  Widget build(BuildContext context) => _Shell(
        title: 'भक्ति बोध',
        subtitle: 'आरती और गुरुजी की पुस्तकें',
        child: LayoutBuilder(
          builder: (context, c) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _SquareCard(key: const ValueKey('bb-aarti'), icon: 'flower-2', title: 'आरती', hint: 'दिन में 3 बार', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AartiPage())))),
              const SizedBox(width: 14),
              Expanded(child: _SquareCard(key: const ValueKey('bb-books'), icon: 'book-open', title: 'गुरुजी की पुस्तकें', hint: '${kGurujiBooks.length} पुस्तकें', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GurujiBooksPage())))),
            ]),
          ),
        ),
      );
}

/// Our page frame: maroon bar with back, cream page.
class _Shell extends StatelessWidget {
  const _Shell({required this.title, required this.subtitle, required this.child});
  final String title;
  final String subtitle;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: GColors.cream,
        appBar: AppBar(
          backgroundColor: GColors.maroon,
          foregroundColor: GColors.goldLight,
          titleSpacing: 0,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: GText.display(size: 21, color: GColors.goldLight)),
            Text(subtitle, style: GText.sans(size: 12, color: GColors.cream.withValues(alpha: 0.8))),
          ]),
        ),
        body: SafeArea(top: false, child: child),
      );
}

class _SquareCard extends StatelessWidget {
  const _SquareCard({super.key, required this.icon, required this.title, required this.hint, required this.onTap});
  final String icon;
  final String title;
  final String hint;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 1,
        child: GCard(
          onTap: onTap,
          padding: const EdgeInsets.all(14),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconBox(tone: Tone.maroon, icon: icon, size: 56, radius: 16, iconSize: 28),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, maxLines: 2, style: GText.sans(size: 16, weight: FontWeight.w800, color: GColors.maroon, height: 1.25)),
            const SizedBox(height: 4),
            Text(hint, textAlign: TextAlign.center, style: GText.sans(size: 12, color: GColors.muted)),
          ]),
        ),
      );
}

// ── आरती ────────────────────────────────────────────────────────────────────

class Aarti {
  const Aarti(this.id, this.title, this.time, this.youtubeQuery);
  final String id;
  final String title;
  final String time;
  final String youtubeQuery;
}

/// The three daily aartis of the SRJM app's नित्य नियम.
const kAartis = [
  Aarti('morning', 'सुबह की आरती — नित्य नियम', 'प्रातः', 'Sant Rampal Ji Maharaj nitya niyam subah aarti'),
  Aarti('noon', 'दोपहर — असुर निकंदन रमैणी', 'दोपहर', 'Sant Rampal Ji Maharaj asur nikandan ramaini'),
  Aarti('evening', 'संध्या आरती', 'सायं', 'Sant Rampal Ji Maharaj sandhya aarti'),
];

/// The aarti's video: the admin's clip (media manifest placement `aarti`, target = the id;
/// R2 / direct / Firebase play inside the app), else YouTube (search) in the YouTube app.
ManifestVideo? aartiVideo(String id) => MediaManifest.I.videoFor('aarti', target: id);

Future<void> playAarti(BuildContext context, Aarti a) async {
  final v = aartiVideo(a.id);
  if (v != null) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _VideoPage(title: a.title, url: v.url)));
    return;
  }
  await FileActions.openUrl('https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(a.youtubeQuery)}');
}

class AartiPage extends StatelessWidget {
  const AartiPage({super.key});
  @override
  Widget build(BuildContext context) => _Shell(
        title: 'आरती',
        subtitle: 'दिन में 3 बार · छूकर चलाएँ',
        child: ListView(padding: const EdgeInsets.all(16), children: [
          for (final a in kAartis) ...[
            GCard(
              key: ValueKey('aarti-${a.id}'),
              onTap: () => playAarti(context, a),
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const IconBox(tone: Tone.saffron, icon: 'play', size: 48, radius: 14, iconSize: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.title, style: GText.sans(size: 15.5, weight: FontWeight.w800, color: GColors.maroon)),
                    const SizedBox(height: 3),
                    Text(a.time, style: GText.sans(size: 12.5, color: GColors.muted)),
                  ]),
                ),
                const GIcon('chevron-right', size: 18, color: GColors.brown),
              ]),
            ),
            const SizedBox(height: 12),
          ],
        ]),
      );
}

class _VideoPage extends StatefulWidget {
  const _VideoPage({required this.title, required this.url});
  final String title;
  final String url;
  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _c.initialize().then((_) {
      if (mounted) setState(() {});
      _c.play();
    }).catchError((Object _) {
      if (mounted) setState(() => _failed = true);
    });
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(widget.title, style: GText.sans(size: 15, color: Colors.white))),
        body: Center(
          child: _failed
              ? Text('वीडियो नहीं चल पाया', style: GText.sans(size: 15, color: Colors.white70))
              : !_c.value.isInitialized
                  ? const CircularProgressIndicator(color: GColors.gold)
                  : GestureDetector(
                      onTap: () => _c.value.isPlaying ? _c.pause() : _c.play(),
                      child: Stack(alignment: Alignment.center, children: [
                        AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
                        if (!_c.value.isPlaying) const Icon(Icons.play_circle_fill, size: 72, color: Colors.white70),
                        Positioned(left: 0, right: 0, bottom: 0, child: VideoProgressIndicator(_c, allowScrubbing: true, colors: const VideoProgressColors(playedColor: GColors.gold))),
                      ]),
                    ),
        ),
      );
}

// ── गुरुजी की पुस्तकें ─────────────────────────────────────────────────────────

class GurujiBook {
  const GurujiBook(this.title, this.file);
  final String title;
  final String file;
  String get url => 'https://www.jagatgururampalji.org/$file';
}

/// Every book of the eBook app (its links; PDFs are fetched on demand, not bundled).
const kGurujiBooks = [
  GurujiBook('ज्ञान गंगा', 'gyan_ganga_hindi.pdf'),
  GurujiBook('जीने की राह', 'jeene-ki-rah.pdf'),
  GurujiBook('अंध श्रद्धा भक्ति — खतरा-ए-जान', 'andh_shradha_khatra_e_jaan.pdf'),
  GurujiBook('हिन्दू साहेबान! नहीं समझे गीता, वेद, पुराण', 'hindu-saheban-nahin-samjhe-gita-ved-puran_lts.pdf'),
  GurujiBook('मुसलमान नहीं समझे ज्ञान कुरान', 'musalman-nahin-samjhe-gyan-quran.pdf'),
  GurujiBook('गीता तेरा ज्ञान अमृत', 'gita_tera_gyan_amrit_full.pdf'),
  GurujiBook('गहरी नज़र गीता में', 'gehri-nazar-gita-mein-full.pdf'),
  GurujiBook('गरिमा गीता की', 'garima-gita-ki.pdf'),
  GurujiBook('भक्ति बोध', 'bhaktibodh_hindi_lts-1.pdf'),
  GurujiBook('भक्ति से भगवान तक', 'bhakti_se_bhagwan_tak.pdf'),
  GurujiBook('मुक्ति बोध', 'muktibodh.pdf'),
  GurujiBook('आध्यात्मिक ज्ञान गंगा', 'adhyatmik_gyan_ganga.pdf'),
  GurujiBook('अध्यात्म ज्ञान रूपी तोप का गोला', 'adhyatm-gyan-roopi-tob-ka-gola.pdf'),
  GurujiBook('सृष्टि रचना (विस्तृत)', 'Srishti_Rachna_Vistrit.pdf'),
  GurujiBook('कबीर परमेश्वर', 'kabir-parmeshwar.pdf'),
  GurujiBook('कबीर बड़ा या कृष्ण', 'kabir-bada-ya-krishna.pdf'),
  GurujiBook('कबीर सागर का सरलार्थ', 'kabir-sagar-ka-sarlarth.pdf'),
  GurujiBook('यथार्थ कबीर पंथ परिचय', 'yatharth_kabir_panth_parichay.pdf'),
  GurujiBook('हिन्दू धर्म महान', 'hindu-dharam-mahan.pdf'),
  GurujiBook('धरती पर अवतार', 'Dharti_Par_Avtar.pdf'),
  GurujiBook('धरती ऊपर स्वर्ग', 'Dharti-Upar-Swarg.pdf'),
  GurujiBook('सचखण्ड का संदेश', 'sachkhand_ka_sandesh.pdf'),
  GurujiBook('आग', 'aag.pdf'),
  GurujiBook('पुस्तक — KKKR', 'kkkr.pdf'), // title not in the eBook app bundle; admin can rename
  GurujiBook('बाइबल — भाग 1', 'babpart1.pdf'),
  GurujiBook('बाइबल — भाग 2', 'babpart2.pdf'),
];

/// Where a downloaded book is kept.
File bookFile(GurujiBook b) => File('${Store.I.root.path}/ebooks/${b.file}');

class GurujiBooksPage extends StatefulWidget {
  const GurujiBooksPage({super.key});
  @override
  State<GurujiBooksPage> createState() => _GurujiBooksPageState();
}

class _GurujiBooksPageState extends State<GurujiBooksPage> {
  final Map<String, double> _progress = {};

  Future<void> _open(GurujiBook b) async {
    final f = bookFile(b);
    if (!f.existsSync()) {
      if (_progress.containsKey(b.file)) return;
      setState(() => _progress[b.file] = 0);
      final part = File('${f.path}.part');
      try {
        f.parent.createSync(recursive: true);
        await Dio().download(b.url, part.path, onReceiveProgress: (n, total) {
          if (mounted && total > 0) setState(() => _progress[b.file] = n / total);
        });
        await part.rename(f.path);
      } catch (_) {
        try {
          if (part.existsSync()) part.deleteSync();
        } catch (_) {}
        Toast.show('पुस्तक डाउनलोड नहीं हो पाई — इंटरनेट देखें');
        if (mounted) setState(() => _progress.remove(b.file));
        return;
      }
      if (mounted) setState(() => _progress.remove(b.file));
    }
    final ok = await FileActions.open(f.path, b.file);
    if (!ok) Toast.show('PDF खोलने के लिए कोई ऐप नहीं मिला');
  }

  @override
  Widget build(BuildContext context) => _Shell(
        title: 'गुरुजी की पुस्तकें',
        subtitle: 'संत रामपाल जी महाराज · ${kGurujiBooks.length} पुस्तकें',
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: kGurujiBooks.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final b = kGurujiBooks[i];
            final p = _progress[b.file];
            final have = bookFile(b).existsSync();
            return GCard(
              key: ValueKey('book-${b.file}'),
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(children: [
                const IconBox(tone: Tone.maroon, icon: 'book-open', size: 44, radius: 12, iconSize: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${i + 1}. ${b.title}', style: GText.sans(size: 15, weight: FontWeight.w800, color: GColors.maroon, height: 1.3)),
                    const SizedBox(height: 3),
                    if (p != null)
                      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: p == 0 ? null : p, minHeight: 4, color: GColors.saffron, backgroundColor: GColors.creamDark))
                    else
                      Text(have ? 'फ़ोन में सेव · ऑफ़लाइन पढ़ें' : 'PDF · पहली बार खोलने पर डाउनलोड', style: GText.sans(size: 12, color: GColors.muted)),
                  ]),
                ),
                const SizedBox(width: 8),
                Pill(key: ValueKey('book-open-${b.file}'), label: p != null ? '…' : 'PDF खोलें', tone: PillTone.maroon, onTap: () => _open(b)),
                IconButton(
                  key: ValueKey('book-share-${b.file}'),
                  tooltip: 'शेयर',
                  onPressed: () => FileActions.shareText(b.title, b.url),
                  icon: const GIcon('share-2', size: 18, color: GColors.brown),
                ),
              ]),
            );
          },
        ),
      );
}

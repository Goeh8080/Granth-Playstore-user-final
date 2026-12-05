import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../services/file_actions.dart';
import '../services/storage.dart';
import '../state/toast.dart';
import '../services/content_manifest.dart';
import '../theme/colors.dart';
import '../widgets/aarti_player.dart';
import '../widgets/ebook_reader.dart';
export '../widgets/ebook_reader.dart' show EbookReaderPage, kGurujiCoverAsset;
export '../widgets/aarti_player.dart' show Aarti, AartiPlayerPage, AartiMiniPlayer, kAartis, aartiVideo, playAarti, kManglacharanAsset, kAartiStreamUrl, kAartiYoutubeUrl;
import '../widgets/common.dart';

/// CP10 (Goutam) — भक्ति बोध, opened only from the ☰ menu (never on the dashboard): two
/// square cards, आरती (मंगलाचरण and the three daily aartis; a tap opens the in-app audio player) and गुरुजी की पुस्तकें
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
              Expanded(child: _SquareCard(key: const ValueKey('bb-aarti'), icon: 'flower-2', title: 'आरती', hint: 'मंगलाचरण · दिन में 3 बार', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AartiPage())))),
              const SizedBox(width: 14),
              Expanded(child: _SquareCard(key: const ValueKey('bb-books'), icon: 'book-open', title: 'गुरुजी की पुस्तकें', hint: '${configuredBooks().length} पुस्तकें', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GurujiBooksPage())))),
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

class AartiPage extends StatelessWidget {
  const AartiPage({super.key});
  @override
  Widget build(BuildContext context) => _Shell(
        title: 'आरती',
        subtitle: 'मंगलाचरण और दिन में 3 बार · छूकर सुनें',
        child: Column(children: [
          Expanded(child: ListView(padding: const EdgeInsets.all(16), children: [
          for (final a in configuredAartis()) ...[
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
          ])),
          const AartiMiniPlayer(),
        ]),
      );
}

class GurujiBook {
  const GurujiBook(this.title, this.file, {this.remoteUrl, this.coverUrl});
  final String title;
  final String file;
  final String? remoteUrl;
  final String? coverUrl;
  String get url => remoteUrl ?? 'https://www.jagatgururampalji.org/$file';
}

List<GurujiBook> configuredBooks() {
  final items = ContentManifest.I.books();
  if (items.isEmpty) return kGurujiBooks;
  return [
    for (final b in items) GurujiBook(b.title, b.file.isEmpty ? '${b.id}.pdf' : b.file, remoteUrl: b.url, coverUrl: b.cover),
  ];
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
  GurujiBook('अद्वितीय आध्यात्मिक ज्ञान', 'aag.pdf'),
  GurujiBook('करौंथा काण्ड का रहस्य', 'kkkr.pdf'),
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
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EbookReaderPage(key: ValueKey('ebook-reader-${b.file}'), book: b, pdfPath: f.path, playOpen: true),
    ));
  }

  Widget _coverOf(GurujiBook b) {
    final a = kGurujiCoverAsset[b.file];
    final cached = File('${Store.I.root.path}/ebooks/covers/${b.file}.jpg');
    Widget img;
    if (b.coverUrl != null && b.coverUrl!.isNotEmpty) {
      img = Image.network(b.coverUrl!, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => Image.asset(a ?? 'assets/brand/ebook/covers/gyanganga.jpg', fit: BoxFit.cover));
    } else if (a != null) {
      img = Image.asset(a, fit: BoxFit.cover, gaplessPlayback: true);
    } else if (cached.existsSync()) {
      img = Image.file(cached, fit: BoxFit.cover, gaplessPlayback: true);
    } else {
      img = const ColoredBox(color: Color(0xFFF5E6C8), child: Center(child: GIcon('book-open', size: 28, color: GColors.maroon)));
    }
    return ClipRRect(borderRadius: BorderRadius.circular(6), child: img);
  }

  @override
  Widget build(BuildContext context) => _Shell(
        title: 'गुरुजी की पुस्तकें',
        subtitle: 'संत रामपाल जी महाराज · ${configuredBooks().length} पुस्तकें',
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 14, crossAxisSpacing: 14, childAspectRatio: 0.62),
          itemCount: configuredBooks().length,
          itemBuilder: (context, i) {
            final b = configuredBooks()[i];
            final p = _progress[b.file];
            final have = bookFile(b).existsSync();
            return GCard(
              key: ValueKey('book-${b.file}'),
              onTap: () => _open(b),
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Stack(fit: StackFit.expand, children: [
                    DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), boxShadow: [BoxShadow(color: GColors.brown.withValues(alpha: 0.18), blurRadius: 8, offset: const Offset(0, 3))]), child: _coverOf(b)),
                    Positioned.fill(child: KeyedSubtree(key: ValueKey('book-cover-${b.file}'), child: const SizedBox.expand())),
                    if (p != null)
                      ColoredBox(color: const Color(0x88000000), child: Center(child: Padding(padding: const EdgeInsets.all(10), child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('Downloading · ${(p * 100).round()}%', style: GText.sans(size: 11, weight: FontWeight.w700, color: GColors.goldLight)),
                        const SizedBox(height: 6),
                        ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: p == 0 ? null : p, minHeight: 4, color: GColors.gold, backgroundColor: const Color(0x44FFFFFF))),
                      ])))),
                  ]),
                ),
                const SizedBox(height: 8),
                Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: GText.sans(size: 13, weight: FontWeight.w800, color: GColors.maroon, height: 1.25)),
                const SizedBox(height: 2),
                Row(children: [
                  Expanded(child: Text(p != null ? '…' : (have ? 'ऑफ़लाइन' : 'PDF'), style: GText.sans(size: 11, color: GColors.muted))),
                  GestureDetector(key: ValueKey('book-open-${b.file}'), onTap: () => _open(b), child: Text('खोलें', style: GText.sans(size: 11.5, weight: FontWeight.w800, color: GColors.maroon))),
                  IconButton(key: ValueKey('book-share-${b.file}'), tooltip: 'शेयर', padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32), onPressed: () => FileActions.shareText(b.title, b.url), icon: const GIcon('share-2', size: 16, color: GColors.brown)),
                ]),
              ]),
            );
          },
        ),
      );
}

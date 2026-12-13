import '../util/io.dart';

import 'package:material_ui/material_ui.dart';

import '../services/file_actions.dart';
import '../widgets/in_app_doc.dart' show openOriginalPdf;
import '../services/storage.dart';
import '../state/router.dart';
import '../services/content_manifest.dart';
import '../theme/colors.dart';
import '../widgets/aarti_player.dart';
import '../widgets/granth_image.dart' show displayDecodeWidth;
import '../widgets/panel.dart';
export '../widgets/ebook_reader.dart' show EbookReaderPage, kGurujiCoverAsset;
import '../widgets/ebook_reader.dart' show kGurujiCoverAsset;
export '../widgets/aarti_player.dart' show Aarti, AartiPlayerPage, AartiMiniPlayer, kAartis, aartiVideo, playAarti, kManglacharanAsset, kAartiStreamUrl, kAartiYoutubeUrl;
import '../widgets/common.dart';

/// CP10 (Goutam) — भक्ति बोध, opened only from the ☰ menu (never on the dashboard): two
/// square cards, आरती (मंगलाचरण and the three daily aartis; a tap opens the in-app audio player) and गुरुजी की पुस्तकें
/// (every book of the eBook app, in our look). Books are NOT bundled and NOT downloaded: a tap
/// opens the book's web link in the external browser (never inside the app).
class BhaktiBodhPage extends StatelessWidget {
  const BhaktiBodhPage({super.key});

  static void open([BuildContext? context]) => AppNav.I.go('#/bhakti');

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(slivers: [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: PageHeader(tone: Tone.saffron, icon: 'flower-2', title: 'भक्ति बोध', subtitle: 'आरती और गुरुजी की पुस्तकें'),
          ),
        ),
        SliverToBoxAdapter(
          child: LayoutBuilder(
            builder: (context, c) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _SquareCard(key: const ValueKey('bb-aarti'), icon: 'flower-2', title: 'आरती', hint: 'मंगलाचरण · दिन में 3 बार', onTap: () => AppNav.I.go('#/bhakti/aarti'))),
              const SizedBox(width: 14),
              Expanded(child: _SquareCard(key: const ValueKey('bb-books'), icon: 'book-open', title: 'गुरुजी की पुस्तकें', hint: '${configuredBooks().length} पुस्तकें', onTap: () => AppNav.I.go('#/bhakti/books'))),
            ]),
          ),
        ),
      ]);
}

/// Dec 13: the आरती list inside HomeShell (#/bhakti/aarti), under the same default masthead
/// (logo + विषय / ग्रन्थ / प्रमाण buttons) as the dashboard, on Android and web.
class AartiPanel extends StatelessWidget {
  const AartiPanel({super.key});
  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(slivers: [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: PageHeader(tone: Tone.saffron, icon: 'flower-2', title: 'आरती', subtitle: 'मंगलाचरण · दिन में 3 बार'),
          ),
        ),
        SliverToBoxAdapter(
          child: ListenableBuilder(
            listenable: AartiPlayback.I,
            builder: (context, _) => GCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Material(type: MaterialType.transparency, child: Column(children: [
                for (final a in configuredAartis())
                  ListTile(
                    key: ValueKey('aarti-${a.id}'),
                    onTap: () => playAarti(context, a),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: GText.sans(size: 15, weight: FontWeight.w700, color: GColors.maroon)),
                    subtitle: Text(kGurujiName, maxLines: 1, style: GText.sans(size: 12, color: GColors.muted)),
                    trailing: AartiPlayback.I.current?.id == a.id ? const Icon(Icons.play_arrow, color: GColors.maroon, size: 22) : null,
                  ),
              ])),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.only(top: 12), child: AartiMiniPlayer())),
      ]);
}

/// Our page frame: maroon bar with back, cream page.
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
  static const _blue = Color(0xFF1E5BB8);
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF7F8FA),
        appBar: AppBar(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          elevation: 0,
          title: const Text('आरती', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ),
        body: Column(children: [
          Expanded(
            child: ListenableBuilder(
              listenable: AartiPlayback.I,
              builder: (context, _) => ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: configuredAartis().length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 16, endIndent: 16, color: Color(0xFFE6E6E6)),
              itemBuilder: (context, i) {
                final a = configuredAartis()[i];
                final on = AartiPlayback.I.current?.id == a.id;
                return ListTile(
                  key: ValueKey('aarti-${a.id}'),
                  onTap: () => playAarti(context, a),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF1A1A1A), fontSize: 15, fontWeight: FontWeight.w700)),
                  subtitle: const Text(kGurujiName, maxLines: 1, style: TextStyle(color: Color(0xFF7A7A7A), fontSize: 12)),
                  trailing: on ? const Icon(Icons.play_arrow, color: _blue, size: 22) : null,
                );
              },
            ),
            ),
          ),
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
  /// Hide "Open in web" when there is no resolvable http(s) URL.
  bool get hasWebUrl {
    final u = url.trim();
    return u.startsWith('https://') || u.startsWith('http://');
  }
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
  /// Dec 13 (Goutam): Guruji's books open INSIDE the app again — Android: downloaded once, then the
  /// pdf.js reader; web: the in-page reader. Never an external browser.
  Future<void> _open(GurujiBook b) async {
    if (!b.hasWebUrl) return;
    await openOriginalPdf(context, title: b.title, url: b.url, id: b.file.replaceAll(RegExp(r'[.]pdf$', caseSensitive: false), ''), cover: b.coverUrl, folder: 'books');
  }

  Widget _coverOf(GurujiBook b) {
    final a = kGurujiCoverAsset[b.file];
    final cached = File('${Store.I.root.path}/ebooks/covers/${b.file}.jpg');
    Widget img;
    final cw = displayDecodeWidth(context, 180);
    if (b.coverUrl != null && b.coverUrl!.isNotEmpty) {
      img = Image.network(b.coverUrl!, fit: BoxFit.contain, alignment: Alignment.center, gaplessPlayback: true, cacheWidth: cw, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => Image.asset(a ?? 'assets/brand/ebook/covers/gyanganga.jpg', fit: BoxFit.contain, alignment: Alignment.center, cacheWidth: cw));
    } else if (a != null) {
      img = Image.asset(a, fit: BoxFit.contain, alignment: Alignment.center, gaplessPlayback: true, cacheWidth: cw, filterQuality: FilterQuality.medium);
    } else if (cached.existsSync()) {
      img = WebImage.file(cached, fit: BoxFit.contain, alignment: Alignment.center, gaplessPlayback: true, cacheWidth: cw, filterQuality: FilterQuality.medium);
    } else {
      img = const ColoredBox(color: Color(0xFFF5E6C8), child: Center(child: GIcon('book-open', size: 28, color: GColors.maroon)));
    }
    return ClipRRect(borderRadius: BorderRadius.circular(6), child: img);
  }

  @override
  Widget build(BuildContext context) {
    final books = configuredBooks();
    return SliverMainAxisGroup(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: PageHeader(tone: Tone.maroon, icon: 'book-open', title: 'गुरुजी की पुस्तकें', subtitle: 'संत रामपाल जी महाराज · ${books.length} पुस्तकें'),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.only(bottom: 24),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 14, crossAxisSpacing: 14, childAspectRatio: 0.56),
          delegate: SliverChildBuilderDelegate((context, i) {
            final b = books[i];
            return GCard(
              key: ValueKey('book-${b.file}'),
              onTap: () => _open(b),
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Stack(fit: StackFit.expand, children: [
                    DecoratedBox(decoration: BoxDecoration(color: const Color(0xFFF5E6C8), borderRadius: BorderRadius.circular(6), boxShadow: [BoxShadow(color: GColors.brown.withValues(alpha: 0.18), blurRadius: 8, offset: const Offset(0, 3))]), child: _coverOf(b)),
                    Positioned.fill(child: KeyedSubtree(key: ValueKey('book-cover-${b.file}'), child: const SizedBox.expand())),
                  ]),
                ),
                const SizedBox(height: 8),
                Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: GText.sans(size: 13, weight: FontWeight.w800, color: GColors.maroon, height: 1.25)),
                const SizedBox(height: 2),
                Row(children: [
                  Expanded(child: Text('PDF', style: GText.sans(size: 11, color: GColors.muted))),
                  GestureDetector(key: ValueKey('book-open-${b.file}'), onTap: () => _open(b), child: Text('खोलें', style: GText.sans(size: 11.5, weight: FontWeight.w800, color: GColors.maroon))),
                  IconButton(key: ValueKey('book-share-${b.file}'), tooltip: 'शेयर', padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32), onPressed: () => FileActions.shareText(b.title, b.url), icon: const GIcon('share-2', size: 16, color: GColors.brown)),
                ]),
              ]),
            );
          }, childCount: books.length),
        ),
      ),
    ]);
  }
}

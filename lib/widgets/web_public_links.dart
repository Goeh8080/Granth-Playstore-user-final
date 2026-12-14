/// Web (Dec 14): "About · Privacy · Terms" — links to the public static pages
/// (web/about/, web/privacy/, web/terms/) that Google's OAuth branding check reads.
library;

import 'package:material_ui/material_ui.dart';

import '../services/file_actions.dart';
import '../theme/colors.dart';

/// Public page paths on the web host (granth.wnmsolutions.com, granth-management.web.app).
const kWebPublicPages = [('about', 'About', '/about/'), ('privacy', 'Privacy', '/privacy/'), ('terms', 'Terms', '/terms/')];

/// Full address of a public page on the site the web app runs from.
String webPublicUrl(String path, Uri base) {
  final ok = (base.scheme == 'https' || base.scheme == 'http') && base.host.isNotEmpty;
  return ok ? '${base.origin}$path' : 'https://granth.wnmsolutions.com$path';
}

class WebPublicLinks extends StatelessWidget {
  const WebPublicLinks({super.key, this.open, this.color});

  /// Tests: receives the URL instead of opening it.
  final void Function(String url)? open;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? GColors.maroon;
    final style = GText.sans(size: 12.5, weight: FontWeight.w700, color: c).copyWith(decoration: TextDecoration.underline);
    final items = <Widget>[];
    for (final (id, label, path) in kWebPublicPages) {
      if (items.isNotEmpty) items.add(Text(' · ', style: GText.sans(size: 12.5, color: GColors.muted)));
      items.add(InkWell(
        key: ValueKey('web-link-$id'),
        borderRadius: BorderRadius.circular(6),
        onTap: () {
          final url = webPublicUrl(path, Uri.base);
          if (open != null) {
            open!(url);
          } else {
            FileActions.openUrl(url).catchError((Object _) {});
          }
        },
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8), child: Text(label, style: style)),
      ));
    }
    return Semantics(
      container: true,
      label: 'About, Privacy Policy, Terms of Use',
      child: Wrap(key: const ValueKey('web-public-links'), alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: items),
    );
  }
}

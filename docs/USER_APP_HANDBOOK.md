# User app handbook (Android + Windows + Web, one repo)

Last updated: 13 Dec 2026. Repo: `Goeh8080/Granth-Playstore-user-final` (branch `main`). Version is **1.0.0+3** (versionCode 2 was already used on Play Console).

## One repo, one workflow, three platforms
- A single GitHub Actions workflow (`.github/workflows/android-apk.yml`) builds **Android APK (arm64) + AAB**, the **Windows single-launcher Setup exe** and the **Web** bundle from the same source. Nothing is built on a developer machine.
- Android APK/AAB are signed with the Satlok keystore (secrets live in GitHub Actions only; `google-services.json` is written by CI and never committed).
- Web is deployed by the same run to Firebase Hosting (project `granth-management`, default domain `granth-management.web.app`). The custom domain `granth.wnmsolutions.com` moves to it when its DNS `CNAME` points there.
- iOS is not part of the user-app builds.
- Platform differences live behind conditional imports (`lib/util/io.dart`, `http_adapter*.dart`, `web_frame*.dart`, `ebook_reader_web.dart`).

## Where the data comes from
| Data | Source |
|---|---|
| Topics / Granths / Pramans (`getTopics`, `getGranths`, `getPramans`, `topicId=`, `granthId=`) | PHP origin `https://granth-prabandhan.wnmsolutions.com/api/index.php` (Android + Windows call it directly) |
| Same catalog on Web | Cloudflare Worker `granth-admin` `/web-proxy` (`kWebOrigin` in `lib/services/api.dart`), so the browser avoids CORS |
| Remote config, layout, announcements, Counter media | Worker `/config.json` and `/content/manifest.json` (Ed25519 signature verified in the app) |
| Sign-in, push, crash reports | Firebase (Google sign-in; Android `google-services.json`, Web uses the public Firebase web config via dart-define) |
| AI chat, quiz, events | Worker `granth-ai` with the user's Firebase ID token and the build-time `X-App-Key`; private LLM keys never reach the app |

## Web build (13 Dec 2026)
- Opens **straight on the Sign-in / Sign-up page** (`LoginGate`). `AnimatedSplash` is skipped when `kIsWeb`.
- **No SVG / mala animation on Web:** `MalaShine`, the sign-in lotus mandala (`LoginMandala`) and the sun-ray background (`SunPetalBackground`) render static when `kIsWeb`.
- **Android keeps** the mala animation, shine, rotating mandala and `AnimatedSplash` exactly as before.
- 4G-fast open: pure CSS instant loader in `web/index.html` until the first Flutter frame, aggressive Firebase Hosting cache headers for hashed assets (`firebase.json`), icon tree-shaking.
- **No web analytics:** analytics and presence hooks are no-ops on Web. Photo Highlighter and other native-only features are hidden on Web.

## UI state (13 Dec 2026)
- **Bottom navigation:** one sliding maroon pill (`AnimatedAlign`, 280 ms, `easeInOut`) moves between tabs in `BottomTabs` (`lib/screens/home_shell.dart`). This is the smooth indicator that b8b72c7 had replaced with per-tab `AnimatedContainer`.
- **Header buttons / logos:** the mast buttons (Settings, menu, Counter) are the original normal style again: 44 px, 12 px radius, white 8 % fill, gold 45 % border, gold icon. The Apple-style translucent "Liquid Glass" chips (`LiquidGlass`, added in e8e6381) are no longer used in the header.
- **Decoupled grids (12 Dec):** the folder (shelf) grid and the Original PDF tab each keep their own 1x1 / 2x2 / 3x3 choice; the Granth list has its own; admin never locks a layout.
- Original PDF pill on Granth cards, Granth-style PDF cards, smooth sharp zoom, Guruji books open externally (unchanged).

## Checks
- `flutter analyze`: 0 issues. `flutter test`: **869 tests, all pass** (run before every push).
- Never run `flutter build` locally for releases; push to `main` and take the artifacts from the Actions run.

## Related docs
[README](../README.md) · [AI.md](AI.md) · [PARITY.md](PARITY.md) · [REMOTE_MEDIA.md](REMOTE_MEDIA.md) · [HIGHLIGHTER.md](HIGHLIGHTER.md) · [STRUCTURE.md](STRUCTURE.md) (generated folder tree, do not edit by hand)

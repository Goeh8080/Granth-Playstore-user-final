{{flutter_js}}
{{flutter_build_config}}
// Dec 14, 2026: no Flutter service worker. web/sw.js (registered in index.html) is the only
// worker for this site; Flutter's default loader would replace it with flutter_service_worker.js.
_flutter.loader.load();

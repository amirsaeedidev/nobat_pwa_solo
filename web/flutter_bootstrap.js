{{flutter_js}}
{{flutter_build_config}}

// Keep Flutter initialization independent from its legacy service-worker
// cleanup stub. The app registers only web/sw.js from index.html, so a second
// worker cannot replace it or trigger repeated reloads on the same scope.
_flutter.loader.load();

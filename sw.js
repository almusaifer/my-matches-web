// يحفظ كل ملفات التطبيق عند أول فتح ليعمل دون إنترنت. لا يمس بيانات المستخدم.
// القيمتان التاليتان يكتبهما tool/finish_web.py عند البناء.
const VERSION = '50621e8757f5';
const FILES = ["assets/AssetManifest.bin", "assets/AssetManifest.bin.json", "assets/AssetManifest.json", "assets/FontManifest.json", "assets/NOTICES", "assets/assets/brand/README.txt", "assets/assets/brand/logos.zip", "assets/assets/data/bahrain_results.json", "assets/assets/data/clubs_seed.json", "assets/assets/data/league_decisions.json", "assets/assets/data/season_results.json", "assets/assets/fonts/Cairo_400Regular.ttf", "assets/assets/fonts/Cairo_700Bold.ttf", "assets/assets/fonts/Extra_400Regular.ttf", "assets/assets/fonts/NotoNaskhArabic_400Regular.ttf", "assets/assets/fonts/NotoNaskhArabic_700Bold.ttf", "assets/assets/sql/001_initial.sql", "assets/assets/sql/002_fixtures.sql", "assets/assets/sql/003_standings.sql", "assets/assets/sql/004_venues_audit.sql", "assets/assets/sql/005_result_sources.sql", "assets/assets/sql/006_collection.sql", "assets/fonts/MaterialIcons-Regular.otf", "assets/shaders/ink_sparkle.frag", "canvaskit/canvaskit.js", "canvaskit/canvaskit.wasm", "canvaskit/chromium/canvaskit.js", "canvaskit/chromium/canvaskit.wasm", "flutter.js", "flutter_bootstrap.js", "flutter_service_worker.js", "icons/icon-180.png", "icons/icon-192.png", "icons/icon-512.png", "index.html", "main.dart.js", "manifest.json", "sqflite_sw.js", "sqlite3.wasm", "version.json"];
const CACHE = 'my-matches-' + VERSION;

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    await cache.addAll(FILES.map((f) => new Request(f, { cache: 'reload' })));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key.startsWith('my-matches-') && key !== CACHE) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== 'GET' || url.origin !== location.origin) return;
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const target = event.request.mode === 'navigate' ? 'index.html' : event.request;
    return (await cache.match(target, { ignoreSearch: true })) || fetch(event.request);
  })());
});

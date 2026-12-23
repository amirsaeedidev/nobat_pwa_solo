const CACHE_NAME = 'datetime-pwa-v10';
const APP_SHELL = [
  './',
  './index.html',
  './assets/booking-loader.svg',
  './assets/assets/datadate_liquid_glass_optimized.svg',
  './assets/assets/prismatic_glass_loader.json',
  './assets/assets/fonts/Vazirmatn-Regular.ttf',
  './flutter_bootstrap.js',
  './manifest.json',
  './favicon.png',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
  './icons/Icon-maskable-512.png'
];

const isAppCode = (request, url) => {
  const fileName = url.pathname.slice(url.pathname.lastIndexOf('/') + 1);
  return request.destination === 'script' ||
    /^(?:flutter_bootstrap|flutter_service_worker|flutter|main\.dart)\.(?:js|mjs)$/i.test(fileName) ||
    /^(?:version|FontManifest)\.json$/i.test(fileName) ||
    /^AssetManifest\.(?:bin|json)(?:\.json)?$/i.test(fileName) ||
    /\.wasm$/i.test(fileName);
};

async function fetchAndCache(request, cache) {
  try {
    const response = await fetch(request, { cache: 'no-store' });
    if (response && response.ok && response.type === 'basic') {
      await cache.put(request, response.clone());
    }
    return response;
  } catch (_) {
    return (await cache.match(request)) || Response.error();
  }
}

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    // Cache shell files independently: one optional/missing asset must not
    // cancel caching of the remaining startup files.
    await Promise.all(APP_SHELL.map(async (url) => {
      try {
        const response = await fetch(url, { cache: 'reload' });
        if (response && response.ok && response.type === 'basic') {
          await cache.put(url, response);
        }
      } catch (_) {
        // Flutter-generated assets may be absent from the source web folder
        // and are filled by the runtime cache after the first successful load.
      }
    }));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(
        keys.filter((key) => key.startsWith('datetime-pwa-') && key !== CACHE_NAME)
          .map((key) => caches.delete(key))
      ))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  // Never cache Supabase, APIs, auth, or other cross-origin data.
  if (url.origin !== self.location.origin) return;

  const criticalAppCode = isAppCode(request, url);

  // Documents and executable Flutter files must prefer the newest deployment.
  // Cache is only a fallback while offline, preventing an old JS bundle from
  // being served forever after a new web release.
  if (request.mode === 'navigate' || criticalAppCode) {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE_NAME);
      return fetchAndCache(request, cache);
    })());
    return;
  }

  // Static media/fonts can be served cache-first and refreshed in background.
  event.respondWith((async () => {
    const cache = await caches.open(CACHE_NAME);
    const cached = await cache.match(request);
    if (cached) {
      fetch(request).then((response) => {
        if (response && response.ok && response.type === 'basic') {
          cache.put(request, response.clone());
        }
      }).catch(() => {});
      return cached;
    }
    return fetchAndCache(request, cache);
  })());
});

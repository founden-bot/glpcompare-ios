self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', e => {
  if (new URL(e.request.url).pathname.startsWith('/local/'))
    e.respondWith(caches.match(e.request, {ignoreSearch: true}).then(r => r || new Response('not made', {status: 404})));
});

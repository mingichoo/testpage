/* にほんご 웹앱 서비스워커: 매일 알림 받기 */
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));

self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (err) { d = { body: e.data ? e.data.text() : '' }; }
  e.waitUntil(self.registration.showNotification(d.title || '오늘의 회화 표현', {
    body: d.body || '오늘의 표현을 확인해 보세요',
    icon: 'icon-180.png',
    badge: 'icon-180.png',
    data: { url: d.url || './' }
  }));
});

self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = new URL((e.notification.data && e.notification.data.url) || './', self.registration.scope).href;
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => {
    for (const c of list) { if (c.url.startsWith(self.registration.scope)) return c.focus(); }
    return self.clients.openWindow(url);
  }));
});

// 녹음 음성(audio/*.mp3)은 한 번 받으면 기기에 저장 → 다음부터 바로 재생, 오프라인도 가능
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || !/\/audio\/[0-9a-f]+\.mp3$/.test(u.pathname)) return;
  e.respondWith(caches.open('audio-v2').then(c => c.match(e.request).then(hit => hit || fetch(e.request).then(r => { if (r.ok) c.put(e.request, r.clone()); return r; }))));
});

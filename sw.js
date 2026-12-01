// Service worker do painel: recebe os avisos (push) mesmo com o app fechado.
// Não guarda páginas em cache: o painel sempre abre a versão mais nova.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (e) => e.waitUntil(self.clients.claim()));
self.addEventListener("fetch", () => {}); // deixa a rede responder normalmente

self.addEventListener("push", (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch { d = { corpo: e.data && e.data.text() }; }
  e.waitUntil(self.registration.showNotification(d.titulo || "Seventh Day", {
    body: d.corpo || "",
    icon: "/icones/icone-192.png",
    badge: "/icones/icone-192.png",
    tag: d.tag || undefined,
    renotify: !!d.tag,
    data: { url: d.url || "/admin.html" },
  }));
});

self.addEventListener("notificationclick", (e) => {
  e.notification.close();
  const url = new URL((e.notification.data && e.notification.data.url) || "/admin.html", self.location.origin).href;
  e.waitUntil((async () => {
    const abertas = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const c of abertas) {
      if (c.url.includes("/admin.html")) { await c.focus(); try { await c.navigate(url); } catch {} return; }
    }
    await self.clients.openWindow(url);
  })());
});

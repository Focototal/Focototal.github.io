/* Foco Total — Service Worker (app instalável e offline)
   - Página: rede primeiro, cópia guardada sem internet.
   - Arquivos do app e bibliotecas de CDN: guardados e atualizados em segundo plano.
   - Banco de Questões (leitura pública): rede primeiro; sem internet, usa a última resposta guardada.
   - Login, sincronização, envios e IA sempre vão direto para a rede (nada disso é guardado aqui).
   - Os dados do aluno ficam no aparelho (localStorage) e NÃO são apagados quando o app atualiza. */
const VERSION = "foco-total-v26-13";
const CORE = "core-" + VERSION, RUNTIME = "runtime-v1", DATA = "data-v1";
const CORE_FILES = ["./", "./index.html", "./manifest.webmanifest", "./icon-192.png", "./icon-512.png", "./apple-touch-icon.png"];
const CDN = /^https:\/\/(cdn\.jsdelivr\.net|unpkg\.com|cdnjs\.cloudflare\.com|fonts\.googleapis\.com|fonts\.gstatic\.com)\//;
const BANCO = /\/rest\/v1\/(ft_question_bank|ft_public_config|vip_app_config)\?/;

self.addEventListener("install", e => {
  e.waitUntil(caches.open(CORE).then(c => c.addAll(CORE_FILES)).then(() => self.skipWaiting()));
});
self.addEventListener("activate", e => {
  e.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k.startsWith("core-") && k !== CORE || k.startsWith("foco-total-")).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
function guardar(nome, req, res) { if (res && res.ok) { const copy = res.clone(); caches.open(nome).then(c => c.put(req, copy)); } return res; }
async function limitar(nome, max) { const c = await caches.open(nome), ks = await c.keys(); for (let i = 0; i < ks.length - max; i++) await c.delete(ks[i]); }
self.addEventListener("fetch", e => {
  const req = e.request; if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.origin === location.origin && url.pathname.includes("/imports/")) return; // pacotes de questões: sempre da rede
  if (url.origin === location.origin) {
    if (req.mode === "navigate" || url.pathname.endsWith(".html") || url.pathname.endsWith("/")) {
      e.respondWith(fetch(req).then(r => guardar(CORE, req, r)).catch(() => caches.match(req).then(r => r || caches.match("./index.html"))));
      return;
    }
    e.respondWith(caches.match(req).then(r => r || fetch(req).then(res => guardar(RUNTIME, req, res))));
    return;
  }
  if (CDN.test(req.url)) { // guardado + atualiza em segundo plano
    e.respondWith(caches.match(req).then(r => { const net = fetch(req).then(res => guardar(RUNTIME, req, res)).catch(() => r); return r || net; }));
    return;
  }
  if (BANCO.test(url.pathname + url.search)) { // rede primeiro, cópia offline
    e.respondWith(fetch(req).then(res => { guardar(DATA, req, res); limitar(DATA, 300); return res; }).catch(() => caches.match(req).then(r => r || new Response("[]", { headers: { "Content-Type": "application/json" } }))));
  }
});
self.addEventListener("message", e => { if (e.data === "limpar-dados") caches.delete(DATA); });
self.addEventListener("notificationclick", e => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: "window" }).then(list => list.length ? list[0].focus() : self.clients.openWindow("./index.html")));
});

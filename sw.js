"use strict";
/* Service worker: guarda só a casca do próprio aplicativo para abrir
   offline. Nunca guarda respostas de outros sites nem dados da pessoa. */
const CACHE = "bora-uruguaiana-v26";
const ARQUIVOS = ["./", "index.html", "privacidade.html", "termos.html", "styles.css", "app.js", "backend-config.js", "manifest.webmanifest", "icon.svg", "icon-maskable.svg"];
const CAMINHOS = new Set(ARQUIVOS.map(a => new URL(a, self.location.href).pathname));

self.addEventListener("install", evento => {
  evento.waitUntil(caches.open(CACHE).then(cache => cache.addAll(ARQUIVOS)));
  self.skipWaiting();
});

self.addEventListener("activate", evento => {
  evento.waitUntil(
    caches.keys().then(chaves =>
      Promise.all(chaves.filter(c => c !== CACHE).map(c => caches.delete(c))))
  );
  self.clients.claim();
});

self.addEventListener("fetch", evento => {
  const url = new URL(evento.request.url);
  /* Só o próprio endereço do aplicativo entra no cache. Pedidos para outros
     sites passam direto, sem guardar nada. */
  if (evento.request.method !== "GET" || url.origin !== self.location.origin) return;
  if (evento.request.mode === "navigate") {
    /* Sem rede, abre a cópia guardada da própria página pedida (privacidade
       e termos incluídos); só cai para a tela inicial se ela não existir. */
    evento.respondWith(
      fetch(evento.request).catch(() =>
        caches.match(evento.request, { ignoreSearch: true })
          .then(guardada => guardada || caches.match("index.html")))
    );
    return;
  }
  if (!CAMINHOS.has(url.pathname)) return;
  /* Mostra a cópia guardada na hora e atualiza em segundo plano. */
  evento.respondWith(
    caches.open(CACHE).then(async cache => {
      const guardada = await cache.match(evento.request);
      const rede = fetch(evento.request).then(resposta => {
        if (resposta.ok && resposta.type === "basic") cache.put(evento.request, resposta.clone());
        return resposta;
      });
      return guardada || rede;
    })
  );
});

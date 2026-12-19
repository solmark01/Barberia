const C="barberia-v12",F=["./","index.html","reservar.html","nube.js","manifest.webmanifest","icon-192.png","icon-512.png"];
self.addEventListener("install",e=>e.waitUntil(caches.open(C).then(c=>c.addAll(F)).then(()=>self.skipWaiting())));
self.addEventListener("activate",e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!==C).map(x=>caches.delete(x)))).then(()=>self.clients.claim())));
self.addEventListener("fetch",e=>{
  const req=e.request;
  // Solo se guardan páginas propias (GET del mismo origen).
  // Las llamadas a la nube de turnos van siempre a la red.
  if(req.method!=="GET")return;
  const u=new URL(req.url);
  if(u.origin!==location.origin)return;
  e.respondWith(fetch(req).then(r=>{const c=r.clone();caches.open(C).then(x=>x.put(req,c));return r}).catch(()=>caches.match(req)));
});

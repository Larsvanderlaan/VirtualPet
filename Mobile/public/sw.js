importScripts("/assets/version.js");

const cachePrefix = "virtualpet-mobile-";
const cacheName = cachePrefix + self.virtualPetVersion;
const shell = [
  "/", "/style.css", "/app.js", "/model.js", "/coat.js", "/scene.js", "/manifest.webmanifest",
  "/assets/dogs/manifest.json", "/assets/dogs/yorkie.png", "/assets/dogs/yorkie-walk.png",
  "/assets/dogs/yorkie-rest.png", "/assets/beds/donut.png", "/assets/icon-192.png", "/assets/icon-512.png",
];

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(cacheName).then((cache) => cache.addAll(shell)));
});

self.addEventListener("activate", (event) => {
  event.waitUntil(caches.keys().then(async (keys) => {
    await Promise.all(keys.filter((key) => key.startsWith(cachePrefix) && key !== cacheName)
      .map((key) => caches.delete(key)));
    await self.clients.claim();
  }));
});

async function cacheFirst(request) {
  const cache = await caches.open(cacheName);
  const hit = await cache.match(request);
  if (hit) return hit;
  const response = await fetch(request);
  if (response.ok) await cache.put(request, response.clone());
  return response;
}

self.addEventListener("fetch", (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== "GET" || url.origin !== self.location.origin || url.pathname.startsWith("/api/")) return;
  if (url.pathname === "/" || shell.includes(url.pathname) || url.pathname.startsWith("/assets/")) {
    event.respondWith(cacheFirst(event.request));
  }
});

self.addEventListener("message", (event) => {
  if (event.data?.kind !== "cache-dog" || !Array.isArray(event.data.paths)) return;
  const paths = event.data.paths.filter((path) => /^\/assets\/(dogs|beds)\/[a-z0-9-]+\.png$/.test(path));
  event.waitUntil(Promise.allSettled(paths.map((path) => cacheFirst(new Request(new URL(path, self.location.origin))))));
});

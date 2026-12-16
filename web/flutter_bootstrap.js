{{flutter_js}}
{{flutter_build_config}}

// Some browsers skip the HTTP cache after a certificate exception. Limit
// explicit caching to known binary assets and validate decoded bytes on reuse.
(() => {
  const hashes = /* asset hashes */{};
  if (!window.crypto?.subtle || !('caches' in window)) return;
  const request = window.fetch.bind(window);
  const store = Promise.resolve().then(() => caches.open('hivecast-binaries-v1'))
    .catch(() => null);
  window.fetch = async (input, options) => {
    const url = new URL(input instanceof Request ? input.url : input, location.href);
    const hash = hashes[url.pathname];
    if (!hash || url.origin !== location.origin || url.search ||
        (options?.method ?? input.method ?? 'GET') !== 'GET') {
      return request(input, options);
    }
    const cache = await store;
    if (cache) {
      try {
        const hit = await cache.match(url.href);
        if (hit && hit.headers.get('X-HiveCast-Hash') === hash) {
          const bytes = await hit.arrayBuffer();
          const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
          if (Array.from(digest, n => n.toString(16).padStart(2, '0')).join('') === hash) {
            return new Response(bytes, {headers: hit.headers});
          }
        }
      } catch (_) { /* Storage may be unavailable in private browsing. */ }
    }
    const response = await request(input, options);
    if (cache && response.status === 200) {
      const headers = {'Content-Type': response.headers.get('Content-Type'), 'X-HiveCast-Hash': hash};
      cache.put(url.href, new Response(response.clone().body, {headers})).catch(() => {});
    }
    return response;
  };
})();

stage.textContent = '正在加载应用和渲染引擎…';
_flutter.loader.load({
  onEntrypointLoaded: async (initializer) => {
    try {
      stage.textContent = '正在初始化引擎和字体…';
      const runner = await initializer.initializeEngine();
      stage.textContent = '正在打开房间…';
      await runner.runApp();
    } catch (error) {
      loadFailed();
      console.error(error);
    }
  }
}).catch(loadFailed);

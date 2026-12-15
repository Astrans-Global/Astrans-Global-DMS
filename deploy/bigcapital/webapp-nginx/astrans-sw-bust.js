/* Kill a leftover CRA service worker that keeps the logo-only splash.
   Browsers that have not been through the cookie wipe go to the reset page
   first. That page sends Clear-Site-Data, which document.cookie cannot. */
(function () {
  var path = location.pathname || '';
  if (path === '/astrans-reset.html' || path === '/__astrans_reset') return;
  if (
    document.cookie.indexOf('astrans_cache_ok=1') === -1 &&
    location.search.indexOf('fresh=') === -1
  ) {
    location.replace('/__astrans_reset');
    return;
  }

  var KEY = 'astrans-sw-bust-v3';
  if (!('serviceWorker' in navigator)) return;

  function flagged() {
    try {
      return sessionStorage.getItem(KEY) === '1';
    } catch (e) {
      return false;
    }
  }

  function flag() {
    try {
      sessionStorage.setItem(KEY, '1');
    } catch (e) {}
  }

  navigator.serviceWorker.getRegistrations().then(function (rs) {
    if ((!rs || !rs.length) && !navigator.serviceWorker.controller) return;
    if (flagged()) return;

    var jobs = rs.map(function (r) {
      return r.unregister();
    });
    if (window.caches) {
      jobs.push(
        caches.keys().then(function (keys) {
          return Promise.all(
            keys.map(function (k) {
              return caches.delete(k);
            }),
          );
        }),
      );
    }

    Promise.all(jobs)
      .catch(function () {})
      .then(function () {
        flag();
        location.reload();
      });
  });
})();

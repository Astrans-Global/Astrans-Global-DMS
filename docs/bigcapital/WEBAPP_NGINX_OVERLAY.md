# Webapp nginx overlay

The live site uses an extra compose file, `deploy/bigcapital/docker-compose.webapp-nginx.yml`, which bind-mounts `deploy/bigcapital/webapp-nginx/` over the webapp nginx config. It must stay **last** in the compose list (same order as `systemd/bigcapital.service` and `astrans-books-watchdog.sh`). Without it, a recreate brings back the stock nginx and normal Chrome can stick on the logo.

What the overlay does (see `webapp-nginx/default.conf`):

- `/service-worker.js`, `sw.js`, and workbox files return **410**, so old service workers unregister.
- `/astrans-reset.html` returns **200**. `/__astrans_reset` rewrites to that page.
- A visit without the cookie `astrans_cache_ok` is sent **302** to `/__astrans_reset`.
- A visit with that cookie (or after the reset page sets it) gets the app with **200**.

Checks: `/service-worker.js` → 410, `/astrans-reset.html` → 200, `/` with cookie `astrans_cache_ok=1` → 200, `/` with no cookie → 302.

The home-tiles rollback tag is `astrans-reset-before-home-tiles`. See [HOME_TILES.md](./HOME_TILES.md). The live compose list is in [deploy/bigcapital/README.md](../../deploy/bigcapital/README.md).

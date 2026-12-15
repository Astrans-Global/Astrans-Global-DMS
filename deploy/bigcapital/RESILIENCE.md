# Astrans Books — keep online for end users

Goal: `https://books.astransdms.xyz` survives PC reboot, VM restart, and DNS glitches without SSH.

## What fails (Error 1033)

Cloudflare **1033** = tunnel offline. Common causes on this setup:

1. Windows host asleep / VirtualBox VM not running  
2. `cloudflared` crash-loop (often bad router DNS)  
3. Bigcapital containers stopped (`restart: on-failure` does **not** restart clean `Exited (0)` stops)

## Hardening already designed for the VM

Install once on the Ubuntu VM (see `install-resilience.sh`):

| Piece | Role |
|--------|------|
| `docker-compose.restart.yml` | `restart: unless-stopped` on all long-running services |
| `docker-compose.webapp-nginx.yml` | Bind-mounts service-worker **410** + reset page so a reboot cannot put back the old nginx that made normal Chrome stick on the logo |
| `docker-compose.fork-build.yml` | Branded fork images (`astrans/bigcapital-{server,webapp}:local`) — branding/subcategory/pack-size/bug-fixes live in source now, not runtime overlays |
| `bigcapital.service` | `docker compose up -d` on boot — **must** include `docker-compose.fork-build.yml` and have `BIGCAPITAL_SRC` set as an absolute path in `.env`, or it fails atomically and takes the whole stack down (see `docs/bigcapital/MIGRATE_TO_DEDICATED_PC.md`) |
| `astrans-books-watchdog.timer` | 30s after boot, then every 2 minutes: fix DNS if missing, restart tunnel if it is not **registered** (Error 1033), start containers if `:8088` is down, restart `bigcapital-server` if `/api/auth/meta` is down. Must use the same compose file list as `bigcapital.service` (fork-build.yml) |
| `/etc/systemd/resolved.conf.d/astrans-dns.conf` | Prefer `1.1.1.1` / `8.8.8.8` over flaky router DNS |
| `systemd/cloudflared-override.conf` | Force tunnel `http2`, `Restart=always`, **TimeoutStartSec=120** (vendor 15s kills the tunnel on slow VM boots → Error 1033) |
| `systemd/sshd-astrans.conf` | `UseDNS no` so SSH does not stall on NAT reverse DNS after reboot |

The old `docker-compose.webapp-patch.yml` / `docker-compose.server-patch.yml` / `branding/docker-compose.branding.yml` runtime overlays are **retired** — do not add them back to `bigcapital.service` or the watchdog script. Their fixes and branding now live natively in the `Astrans-Global/bigcapital` fork source (`astrans-main` branch).

## Reboot checklist (2026-09-19)

After a VirtualBox power-off/on, wait **about two minutes**, then open `https://books.astransdms.xyz/auth/login`. If the logo is still up, wait **8 seconds** — it should give way to the login form. Do not keep refreshing during the first minute; that is what taught Chrome to cache the broken splash.

If **Incognito works but the normal Chrome window is still only the logo**, that profile is holding an old service worker. In the *broken* window (not Incognito) open https://books.astransdms.xyz/astrans-reset.html and press **Ctrl+Shift+R**. Wait for the login form.

1. **~0–40s** — VM boots, `sshd` + `cloudflared` start (`TimeoutStartSec=120`).
2. **~8s after docker is up** — `bigcapital.service` runs `compose up -d` (short delay so the guest is not stampeded).
3. **~30s** — watchdog first run: register tunnel if needed, start containers, restart server if `/api/auth/meta` is not 200.
4. **~60–120s** — branded login form (not just the logo). HTML is `no-store`; `/service-worker.js` returns **410**.

If the logo is still the only thing after ~3 minutes, the guest may have **locked up** (SSH banner never arrives). That is a VirtualBox hang, not a Books bug: reset the VM from VirtualBox, do not keep retrying SSH.

If it is still down after ~3 minutes and SSH works:

```bash
ssh -p 2222 astrans@127.0.0.1
systemctl is-active docker cloudflared bigcapital.service astrans-books-watchdog.timer
sudo systemctl restart cloudflared          # tunnel (Cloudflare error 1033/530)
sudo systemctl start bigcapital.service     # containers (502 from edge)
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8088/   # expect 200
```

The watchdog timer runs every 2 minutes and does the same repairs automatically.

## Windows host (required)

Tunnel + Books live **inside** the VM. If Windows is off or the VM is stopped, the public site dies.

1. **Keep the PC awake** when Books must be online (or move later to a small always-on PC — still Always Free / no paid OCI).  
2. **Autostart VirtualBox VM** after Windows login/boot:

```bat
"C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" setproperty autostartdbpath "C:\Program Files\Oracle\VirtualBox\autostart"
"C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" modifyvm "Astrans-Ubuntu" --autostart-enabled on --autostart-delay 30
```

Then install/enable **VirtualBox Autostart** (Oracle docs / `VBoxAutostartSvc`) so the VM starts without opening the GUI.

3. Optional: Windows Task Scheduler at logon → start `Astrans-Ubuntu` headless:

```bat
"C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" startvm "Astrans-Ubuntu" --type headless
```

## Quick health check (from Windows)

```bat
curl -I https://books.astransdms.xyz
ssh -p 2222 astrans@127.0.0.1 "systemctl is-active cloudflared; curl -s -o NUL -w %%{http_code} http://127.0.0.1:8088/"
```

Expect tunnel `active` and local `200`.

## What Coolify is for

Optional control panel. Books reliability does **not** depend on Coolify; it depends on **VM up + cloudflared + compose**.

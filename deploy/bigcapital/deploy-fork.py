#!/usr/bin/env python3
"""Pull the latest Astrans-Global/bigcapital fork source, rebuild the
server+webapp images, and recreate them on the VM.

This is the ONE canonical way to ship a new fork commit to
books.astransdms.xyz. Run it from Windows, with the VM reachable at
127.0.0.1:2222 over SSH (VirtualBox port-forward):

    python deploy/bigcapital/deploy-fork.py
    Set ASTRANS_VM_PASSWORD first (or pass --ssh-password). Use --only webapp for UI-only changes (skips the server build and recreate).

Deliberately does NOT include `branding/docker-compose.branding.yml` --
that runtime overlay is retired (see README.md / RESILIENCE.md). Branding
(title, favicons, manifest, logos, dark/light preload) is baked natively
into the fork source (`packages/webapp/index.html` + `public/*`) and is
always correct on every fresh build. Re-adding that overlay bind-mounts a
stale, hand-generated `index.html` that still references the *previous*
build's content-hashed JS/CSS filenames -- since those hashes change on
every webapp rebuild, the mismatch 404s the main bundle and the whole app
renders as a blank page. This exact incident happened on 2026-08-18;
don't re-add the overlay to fix branding drift -- fix/re-bake the source
webapp/index.html + public/* assets instead.

Migrations: this script does NOT run `tenants:migrate:latest` -- if your
fork commit adds a tenant migration, run it manually first (see
README.md "To rebuild and redeploy after pulling new fork commits").
"""
from __future__ import annotations

import argparse
import os
import sys
import time

import paramiko

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SITE = "https://books.astransdms.xyz"

# Same files and order as systemd/bigcapital.service and astrans-books-watchdog.sh.
# docker-compose.webapp-nginx.yml MUST stay last: it bind-mounts the nginx pin
# (service-worker 410 + reset page). Without it a redeploy silently brings back
# the stock nginx that made normal Chrome stick on the logo.
COMPOSE_FILES = (
    "-f /opt/bigcapital/docker-compose.prod.yml "
    "-f /opt/bigcapital/docker-compose.minio.yml "
    "-f /opt/bigcapital/docker-compose.fork-build.yml "
    "-f /opt/bigcapital/docker-compose.restart.yml "
    "-f /opt/bigcapital/docker-compose.webapp-nginx.yml"
)

# docker creates an empty DIRECTORY for a missing bind-mount source file,
# which breaks nginx. Check these exist on the VM before building.
NGINX_PIN_FILES = (
    "/opt/bigcapital/docker-compose.webapp-nginx.yml",
    "/opt/bigcapital/webapp-nginx/default.conf",
    "/opt/bigcapital/webapp-nginx/astrans-reset.html",
    "/opt/bigcapital/webapp-nginx/astrans-sw-bust.js",
)

SERVICES_BY_ONLY = {
    "server": ("server",),
    "webapp": ("webapp",),
    "both": ("server", "webapp"),
}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ssh-host", default="127.0.0.1")
    ap.add_argument("--ssh-port", type=int, default=2222)
    ap.add_argument("--ssh-user", default="astrans")
    ap.add_argument(
        "--ssh-password",
        default=os.environ.get("ASTRANS_VM_PASSWORD"),
        help="VM SSH password. Defaults to the ASTRANS_VM_PASSWORD environment variable.",
    )
    ap.add_argument(
        "--skip-pull",
        action="store_true",
        help="Rebuild/redeploy the currently checked-out commit on the VM without git fetch/reset first.",
    )
    ap.add_argument(
        "--only",
        choices=("server", "webapp", "both"),
        default="both",
        help="Which service(s) to build and recreate. 'webapp' is the fast path for UI-only changes.",
    )
    args = ap.parse_args()
    if not args.ssh_password:
        ap.error(
            "no SSH password given. Set the ASTRANS_VM_PASSWORD environment variable "
            "or pass --ssh-password."
        )
    services = SERVICES_BY_ONLY[args.only]

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(
        args.ssh_host,
        port=args.ssh_port,
        username=args.ssh_user,
        password=args.ssh_password,
        timeout=25,
        allow_agent=False,
        look_for_keys=False,
    )

    def run(cmd: str, timeout: int = 1800) -> int:
        print(f"\n$ {cmd}", flush=True)
        _i, o, e = client.exec_command(cmd, timeout=timeout)
        while not o.channel.exit_status_ready():
            while o.channel.recv_ready():
                print(o.channel.recv(4096).decode("utf-8", "replace"), end="", flush=True)
            time.sleep(0.5)
        while o.channel.recv_ready():
            print(o.channel.recv(4096).decode("utf-8", "replace"), end="", flush=True)
        code = o.channel.recv_exit_status()
        err = e.read().decode("utf-8", "replace")
        if err.strip():
            print("STDERR:", err.strip()[:3000], flush=True)
        print(f"[exit={code}]", flush=True)
        return code

    failures: list[str] = []

    def expect(path: str, want: str, cookie: bool = False) -> None:
        header = "-H 'Cookie: astrans_cache_ok=1' " if cookie else ""
        cmd = f"curl -s -o /dev/null -w '%{{http_code}}' {header}'{SITE}{path}'"
        _i, o, _e = client.exec_command(cmd, timeout=60)
        got = o.read().decode("utf-8", "replace").strip()
        ok = got == want
        suffix = " (with cookie)" if cookie else ""
        print(f"{'OK  ' if ok else 'FAIL'} {path}{suffix}: expected {want}, got {got}", flush=True)
        if not ok:
            failures.append(path + suffix)

    # Preflight: the nginx pin files must exist on the VM.
    preflight = (
        "bash -c 'rc=0; for f in "
        + " ".join(NGINX_PIN_FILES)
        + '; do test -f "$f" || { echo "MISSING: $f"; rc=1; }; done; exit $rc\''
    )
    if run(preflight) != 0:
        print(
            "Preflight failed: copy docker-compose.webapp-nginx.yml and webapp-nginx/* "
            "to /opt/bigcapital first (deploy/bigcapital/install-resilience.sh does this)."
        )
        client.close()
        return 1

    if not args.skip_pull:
        code = run(
            "cd /home/astrans/bigcapital-src && git fetch origin && "
            "git reset --hard origin/astrans-main && git log --oneline -3"
        )
        if code != 0:
            print("git pull failed, aborting.")
            client.close()
            return 1

    for service in services:
        code = run(
            f"bash -lc 'set -o pipefail; cd /opt/bigcapital && docker compose {COMPOSE_FILES} "
            f"build {service} 2>&1 | tail -n 120'"
        )
        if code != 0:
            print(f"{service} build failed, aborting.")
            client.close()
            return 1

    run(
        f"cd /opt/bigcapital && docker compose {COMPOSE_FILES} "
        f"up -d --force-recreate {' '.join(services)}"
    )
    time.sleep(10)
    run("docker ps --format '{{.Names}}\\t{{.Status}}' | grep bigcapital")

    # The gate in nginx sends a cookie-less GET / to the reset page, so the
    # asset check must send the marker cookie.
    cookie_hdr = "-H 'Cookie: astrans_cache_ok=1'"
    run(
        f"curl -s {cookie_hdr} {SITE}/ | "
        "grep -oE '(src|href)=\"[^\"]*\\.(js|css)\"|<title>[^<]*</title>'"
    )
    run(
        f"curl -s -o /dev/null -w 'index.html: HTTP:%{{http_code}}\\n' {cookie_hdr} {SITE}/ && "
        f"for f in $(curl -s {cookie_hdr} {SITE}/ | grep -oE '/assets/[^\"]+\\.(js|css)'); do "
        f"curl -s -o /dev/null -w \"$f: HTTP:%{{http_code}}\\n\" \"{SITE}$f\"; done"
    )

    if args.only in ("webapp", "both"):
        print("\nnginx pin checks:", flush=True)
        expect("/service-worker.js", "410")
        expect("/astrans-reset.html", "200")
        expect("/", "200", cookie=True)
        expect("/", "302")  # no cookie -> redirected to /__astrans_reset

    client.close()
    if failures:
        print("\nFAILED checks: " + ", ".join(failures))
        return 1
    print("\nDone. Confirm every asset above returned HTTP:200 before calling this deploy good.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

# Nginx pin for Astrans Books webapp.
# Bind-mounted by docker-compose.webapp-nginx.yml so a VM reboot / compose
# recreate cannot lose the service-worker 410 + reset page (that is what
# made normal Chrome stick on the logo after every power cycle).

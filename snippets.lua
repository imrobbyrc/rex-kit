-- Snippets: ctrl+alt+p → pick → diketik ke pane fokus (lokal/ssh sama saja).
-- {var} = placeholder: pas dipilih, ditanya sekali, disuntik ke semua tempat.
-- Edit file ini kapan saja — dibaca ulang tiap kali picker dibuka.
-- Snippet TANPA {var} juga ikut jadi sumber saran tombol →.
--
-- Stack: Django + gunicorn + caddy + crowdsec + grafana, Ubuntu server,
-- project di /var/www/{project}, uv venv (.venv/bin/python).
return {
  -- ================================================================ django
  { title = "django: shell_plus",     cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py shell_plus" },
  { title = "django: shell",          cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py shell" },
  { title = "django: check",          cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py check" },
  { title = "django: check deploy",   cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py check --deploy" },
  { title = "django: migrate",        cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py migrate" },
  { title = "django: showmigrations", cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py showmigrations" },
  { title = "django: dbshell",        cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py dbshell" },
  { title = "django: collectstatic",  cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py collectstatic --noinput" },
  { title = "django: dumpdata",       cmd = "/var/www/{project}/.venv/bin/python /var/www/{project}/src/manage.py dumpdata --indent 2 > /tmp/dump-{project}.json" },
  { title = "django: pip freeze",     cmd = "/var/www/{project}/.venv/bin/python -m pip freeze" },

  -- ============================================================== deploy
  { title = "deploy: full (pull+sync+migrate+restart)", cmd = "cd /var/www/{project} && git pull && uv sync && .venv/bin/python src/manage.py migrate && sudo systemctl restart gunicorn" },
  { title = "deploy: git status project",  cmd = "cd /var/www/{project} && git status && git log --oneline -5" },
  { title = "deploy: git pull project",    cmd = "cd /var/www/{project} && git pull" },
  { title = "deploy: uv sync",             cmd = "cd /var/www/{project} && uv sync" },

  -- ============================================================= gunicorn
  { title = "gunicorn: status",       cmd = "sudo systemctl status gunicorn" },
  { title = "gunicorn: restart",      cmd = "sudo systemctl restart gunicorn" },
  { title = "gunicorn: reload",       cmd = "sudo systemctl reload gunicorn" },
  { title = "gunicorn: logs follow",  cmd = "sudo journalctl -u gunicorn -f" },
  { title = "gunicorn: errors hari ini", cmd = "sudo journalctl -u gunicorn --since today -p err" },
  { title = "gunicorn: proses worker", cmd = "ps aux | grep gunicorn | grep -v grep" },

  -- ================================================================ caddy
  { title = "caddy: status",          cmd = "sudo systemctl status caddy" },
  { title = "caddy: restart",         cmd = "sudo systemctl restart caddy" },
  { title = "caddy: reload",          cmd = "sudo systemctl reload caddy" },
  { title = "caddy: logs follow",     cmd = "sudo journalctl -u caddy -f" },
  { title = "caddy: edit Caddyfile",  cmd = "sudo vim /etc/caddy/Caddyfile" },
  { title = "caddy: validate",        cmd = "caddy validate --config /etc/caddy/Caddyfile" },
  { title = "caddy: format Caddyfile", cmd = "caddy fmt --overwrite /etc/caddy/Caddyfile" },
  { title = "caddy: access log follow", cmd = "sudo tail -f /var/log/caddy/access.log" },
  { title = "caddy: cek site respons", cmd = "curl -I http://localhost:{port}" },

  -- ============================================================= crowdsec
  { title = "crowdsec: decisions",    cmd = "sudo cscli decisions list" },
  { title = "crowdsec: alerts",       cmd = "sudo cscli alerts list" },
  { title = "crowdsec: metrics",      cmd = "sudo cscli metrics" },
  { title = "crowdsec: bouncers",     cmd = "sudo cscli bouncers list" },
  { title = "crowdsec: hub list",     cmd = "sudo cscli hub list" },
  { title = "crowdsec: hub update",   cmd = "sudo cscli hub update && sudo cscli hub upgrade" },
  { title = "crowdsec: ban ip",       cmd = "sudo cscli decisions add --ip {ip} --duration 4h" },
  { title = "crowdsec: unban ip",     cmd = "sudo cscli decisions delete --ip {ip}" },
  { title = "crowdsec: unban semua",  cmd = "sudo cscli decisions delete --all" },
  { title = "crowdsec: logs follow",  cmd = "sudo journalctl -u crowdsec -f" },

  -- =============================================================== grafana
  { title = "grafana: status",        cmd = "sudo systemctl status grafana-server" },
  { title = "grafana: restart",       cmd = "sudo systemctl restart grafana-server" },
  { title = "grafana: logs follow",   cmd = "sudo journalctl -u grafana-server -f" },
  { title = "grafana: edit config",   cmd = "sudo vim /etc/grafana/grafana.ini" },

  -- ====================================================== postgresql (db)
  { title = "pg: status",             cmd = "sudo systemctl status postgresql" },
  { title = "pg: logs follow",        cmd = "sudo journalctl -u postgresql -f" },
  { title = "pg: koneksi aktif",      cmd = "sudo -u postgres psql -c 'SELECT count(*) FROM pg_stat_activity;'" },

  -- ================================================= log hunting generik
  { title = "logs: follow service",   cmd = "sudo journalctl -u {service} -f" },
  { title = "logs: grep service",     cmd = "sudo journalctl -u {service} --since {since} | grep -i {term}" },
  { title = "logs: errors hari ini",  cmd = "sudo journalctl --since today -p err" },
  { title = "logs: follow semua",     cmd = "sudo journalctl -f" },
  { title = "logs: sejak boot",       cmd = "sudo journalctl -b -p err" },
  { title = "logs: grep access log",  cmd = "grep -i {term} /var/log/caddy/access.log | tail -50" },
  { title = "logs: vacuum journal",   cmd = "sudo journalctl --vacuum-size=500M" },

  -- ========================================================= ubuntu/sistem
  { title = "sys: disk",              cmd = "df -h" },
  { title = "sys: disk besar-besar",  cmd = "sudo du -xh / --max-depth=2 2>/dev/null | sort -rh | head -20" },
  { title = "sys: memori",            cmd = "free -h" },
  { title = "sys: port listener",     cmd = "sudo ss -tlnp" },
  { title = "sys: service gagal",     cmd = "systemctl --failed" },
  { title = "sys: htop",              cmd = "htop" },
  { title = "sys: kill port",         cmd = "sudo fuser -k {port}/tcp" },
  { title = "sys: apt update",        cmd = "sudo apt update && apt list --upgradable" },
  { title = "sys: ssl cek domain",    cmd = "echo | openssl s_client -connect {domain}:443 2>/dev/null | openssl x509 -noout -dates -subject" },
  { title = "sys: login terakhir",    cmd = "last -20" },
  { title = "sys: reboot",            cmd = "sudo reboot" },
}

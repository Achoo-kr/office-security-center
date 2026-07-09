#!/usr/bin/env bash
set -euo pipefail

release_tar="${1:?usage: jiranton_remote_deploy.sh RELEASE_TAR RELEASE_ID DOMAIN [PORT] [SERVICE_USER]}"
release_id="${2:?usage: jiranton_remote_deploy.sh RELEASE_TAR RELEASE_ID DOMAIN [PORT] [SERVICE_USER]}"
domain="${3:?usage: jiranton_remote_deploy.sh RELEASE_TAR RELEASE_ID DOMAIN [PORT] [SERVICE_USER]}"
port="${4:-4000}"
service_user="${5:-ubuntu}"

app_name="office-security-center"
release_name="office_security_center"
base_dir="/opt/${app_name}"
release_root="${base_dir}/releases"
release_dir="${release_root}/${release_id}"
current_link="${base_dir}/current"
env_file="/etc/${app_name}.env"
service_file="/etc/systemd/system/${app_name}.service"
nginx_file="/etc/nginx/sites-available/${app_name}"

if ! id "${service_user}" >/dev/null 2>&1; then
  echo "service user does not exist: ${service_user}" >&2
  exit 1
fi

if [ ! -f "${release_tar}" ]; then
  echo "release tarball not found: ${release_tar}" >&2
  exit 1
fi

install -d -m 755 "${release_root}"
rm -rf "${release_dir}"
install -d -m 755 "${release_dir}"
tar -xzf "${release_tar}" -C "${release_dir}"
chown -R "${service_user}:${service_user}" "${base_dir}"
ln -sfn "${release_dir}/${release_name}" "${current_link}"

if [ -f "${env_file}" ]; then
  secret_key_base="$(grep -E '^SECRET_KEY_BASE=' "${env_file}" | tail -n 1 | cut -d= -f2- || true)"
else
  secret_key_base=""
fi

if [ -z "${secret_key_base}" ]; then
  secret_key_base="$(openssl rand -base64 64 | tr -d '\n')"
fi

cat >"${env_file}" <<ENV
SECRET_KEY_BASE=${secret_key_base}
PHX_HOST=${domain}
PORT=${port}
PHX_SERVER=true
DNS_CLUSTER_QUERY=
ENV
chown root:root "${env_file}"
chmod 600 "${env_file}"

cat >"${service_file}" <<SERVICE
[Unit]
Description=Office Security Center Phoenix application
After=network.target

[Service]
Type=simple
User=${service_user}
WorkingDirectory=${current_link}
EnvironmentFile=${env_file}
ExecStart=${current_link}/bin/${release_name} start
ExecStop=${current_link}/bin/${release_name} stop
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
SERVICE

systemctl daemon-reload
systemctl enable "${app_name}.service"
systemctl restart "${app_name}.service"

cat >"${nginx_file}" <<NGINX
server {
    listen 80;
    listen [::]:80;
    server_name ${domain};
    return 301 https://\$host\$request_uri;
}

server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name ${domain};

    ssl_certificate /etc/letsencrypt/live/${domain}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${domain}/privkey.pem;
    include /etc/letsencrypt/options-ssl-nginx.conf;
    ssl_dhparam /etc/letsencrypt/ssl-dhparams.pem;

    location / {
        proxy_pass http://127.0.0.1:${port};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 60s;
        proxy_send_timeout 60s;
    }
}
NGINX

ln -sfn "${nginx_file}" "/etc/nginx/sites-enabled/${app_name}"
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl reload nginx

for attempt in $(seq 1 30); do
  if curl -fsS "http://127.0.0.1:${port}/" >/dev/null; then
    break
  fi

  if [ "${attempt}" -eq 30 ]; then
    systemctl --no-pager --full status "${app_name}.service" || true
    journalctl -u "${app_name}.service" -n 80 --no-pager || true
    exit 1
  fi

  sleep 1
done

systemctl --no-pager --full status "${app_name}.service"
rm -f "${release_tar}"

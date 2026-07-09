#!/usr/bin/env bash
set -euo pipefail

usage="usage: jiranton_remote_deploy.sh RELEASE_TAR RELEASE_ID DOMAIN [PORT] [SERVICE_USER]"

release_tar="${1:?${usage}}"
release_id="${2:?${usage}}"
domain="${3:?${usage}}"
port="${4:-4000}"
service_user="${5:-ubuntu}"

app_name="office-security-center"
release_name="office_security_center"
base_dir="/opt/${app_name}"
release_root="${base_dir}/releases"
incoming_dir="${base_dir}/incoming"
release_dir="${release_root}/${release_id}"
staging_dir="${release_root}/.${release_id}.staging"
current_link="${base_dir}/current"
current_tmp="${base_dir}/.current.${release_id}.tmp"
env_file="/etc/${app_name}.env"
service_file="/etc/systemd/system/${app_name}.service"
nginx_file="/etc/nginx/sites-available/${app_name}"
lock_file="/var/lock/${app_name}.deploy.lock"

keep_releases="${KEEP_RELEASES:-5}"
min_free_mb="${MIN_FREE_MB:-1024}"
previous_target=""
switched="false"
completed="false"

log() {
  printf '[deploy] %s\n' "$*"
}

die() {
  printf '[deploy] ERROR: %s\n' "$*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "missing required command: $1"
}

validate_inputs() {
  [[ "${release_id}" =~ ^[A-Za-z0-9._-]+$ ]] || die "invalid release id: ${release_id}"
  [[ "${port}" =~ ^[0-9]+$ ]] || die "invalid port: ${port}"
  [[ "${keep_releases}" =~ ^[0-9]+$ ]] || die "invalid KEEP_RELEASES: ${keep_releases}"
  [[ "${min_free_mb}" =~ ^[0-9]+$ ]] || die "invalid MIN_FREE_MB: ${min_free_mb}"

  if [ "${keep_releases}" -lt 2 ]; then
    die "KEEP_RELEASES must be at least 2 so rollback has one previous release"
  fi

  id "${service_user}" >/dev/null 2>&1 || die "service user does not exist: ${service_user}"
  [ -f "${release_tar}" ] || die "release tarball not found: ${release_tar}"
}

disk_free_mb() {
  df -Pm "${base_dir}" | awk 'NR == 2 { print $4 }'
}

tar_size_mb() {
  du -Pm "${release_tar}" | awk '{ print $1 }'
}

ensure_free_space() {
  local phase="$1"
  local free_mb required_mb release_mb

  free_mb="$(disk_free_mb)"
  release_mb="$(tar_size_mb)"
  required_mb=$((min_free_mb + release_mb * 3))

  log "disk check (${phase}): free=${free_mb}MB required=${required_mb}MB keep=${keep_releases}"

  if [ "${free_mb}" -lt "${required_mb}" ]; then
    die "not enough disk space for safe deploy (${free_mb}MB free, ${required_mb}MB required)"
  fi
}

current_target() {
  readlink -f "${current_link}" 2>/dev/null || true
}

switch_current_to() {
  local target="$1"

  [ -x "${target}/bin/${release_name}" ] || die "release start script missing: ${target}/bin/${release_name}"
  ln -sfn "${target}" "${current_tmp}"
  mv -Tf "${current_tmp}" "${current_link}"
  chown -h "${service_user}:${service_user}" "${current_link}" || true
}

cleanup_staging_dirs() {
  find "${release_root}" -mindepth 1 -maxdepth 1 -type d -name ".*.staging" -mtime +1 -exec rm -rf {} +
}

cleanup_old_releases() {
  local current_real

  current_real="$(current_target)"
  log "retaining current release plus newest $((keep_releases - 1)) previous release(s)"

  find "${release_root}" -mindepth 1 -maxdepth 1 -type d ! -name ".*.staging" -printf '%T@ %p\n' \
    | sort -rn \
    | awk -v current="${current_real}" -v keep="${keep_releases}" '
        {
          path = $2
          if (path == current) {
            next
          }
          kept += 1
          if (kept >= keep) {
            print path
          }
        }
      ' \
    | while IFS= read -r old_release; do
        if [ -n "${old_release}" ] && [ "${old_release}" != "${current_real}" ]; then
          log "removing old release: ${old_release}"
          rm -rf "${old_release}"
        fi
      done
}

read_runtime_env_value() {
  local key="$1"

  if [ -f "${env_file}" ]; then
    grep -E "^${key}=" "${env_file}" | tail -n 1 | cut -d= -f2- || true
  fi
}

write_runtime_env() {
  local secret_key_base=""
  local openai_api_key=""
  local openai_base_url=""
  local openai_model=""

  secret_key_base="$(read_runtime_env_value SECRET_KEY_BASE)"
  openai_api_key="$(read_runtime_env_value OPENAI_API_KEY)"
  openai_base_url="$(read_runtime_env_value OPENAI_BASE_URL)"
  openai_model="$(read_runtime_env_value OPENAI_MODEL)"

  if [ -z "${secret_key_base}" ]; then
    secret_key_base="$(openssl rand -base64 64 | tr -d '\n')"
  fi

  cat >"${env_file}" <<ENV
SECRET_KEY_BASE=${secret_key_base}
PHX_HOST=${domain}
PORT=${port}
PHX_SERVER=true
DNS_CLUSTER_QUERY=
OFFICE_SECURITY_CENTER_DOTENV_DIR=${base_dir}
ENV

  if [ -n "${openai_api_key}" ]; then
    printf 'OPENAI_API_KEY=%s\n' "${openai_api_key}" >>"${env_file}"
  fi

  if [ -n "${openai_base_url}" ]; then
    printf 'OPENAI_BASE_URL=%s\n' "${openai_base_url}" >>"${env_file}"
  fi

  if [ -n "${openai_model}" ]; then
    printf 'OPENAI_MODEL=%s\n' "${openai_model}" >>"${env_file}"
  fi

  chown root:root "${env_file}"
  chmod 600 "${env_file}"
}

write_systemd_service() {
  cat >"${service_file}" <<SERVICE
[Unit]
Description=Office Sense Phoenix application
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
TimeoutStartSec=60
TimeoutStopSec=30

[Install]
WantedBy=multi-user.target
SERVICE

  systemctl daemon-reload
  systemctl enable "${app_name}.service" >/dev/null
}

write_nginx_site() {
  [ -f "/etc/letsencrypt/live/${domain}/fullchain.pem" ] || die "missing certbot fullchain for ${domain}"
  [ -f "/etc/letsencrypt/live/${domain}/privkey.pem" ] || die "missing certbot private key for ${domain}"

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
}

wait_for_health() {
  local attempts="${1:-45}"

  for attempt in $(seq 1 "${attempts}"); do
    if curl -fsS "http://127.0.0.1:${port}/" >/dev/null; then
      log "health check passed on attempt ${attempt}"
      return 0
    fi

    sleep 1
  done

  return 1
}

rollback_if_needed() {
  if [ "${switched}" != "true" ] || [ -z "${previous_target}" ]; then
    return 0
  fi

  if [ ! -d "${previous_target}" ]; then
    log "rollback skipped: previous release missing (${previous_target})"
    return 0
  fi

  log "rolling back to previous release: ${previous_target}"
  switch_current_to "${previous_target}"
  systemctl restart "${app_name}.service" || true
  wait_for_health 30 || true
  switched="false"
}

print_diagnostics() {
  systemctl --no-pager --full status "${app_name}.service" || true
  journalctl -u "${app_name}.service" -n 100 --no-pager || true
  df -h "${base_dir}" || true
}

on_exit() {
  local exit_code="$?"
  set +e

  rm -rf "${staging_dir}" "${current_tmp}"
  rm -f "${release_tar}"

  if [ "${exit_code}" -ne 0 ] && [ "${completed}" != "true" ]; then
    log "deploy failed with exit code ${exit_code}"
    rollback_if_needed
    print_diagnostics
  fi

  exit "${exit_code}"
}

main() {
  require_command awk
  require_command curl
  require_command df
  require_command du
  require_command flock
  require_command nginx
  require_command openssl
  require_command systemctl
  require_command tar

  validate_inputs

  exec 9>"${lock_file}"
  flock -n 9 || die "another deployment is already running"

  log "starting deployment release=${release_id} domain=${domain} port=${port}"

  install -d -m 755 "${base_dir}" "${release_root}" "${incoming_dir}"
  chown "${service_user}:${service_user}" "${base_dir}" "${release_root}" "${incoming_dir}"

  cleanup_staging_dirs
  cleanup_old_releases
  ensure_free_space "before extract"

  previous_target="$(current_target)"
  log "previous release: ${previous_target:-none}"

  rm -rf "${release_dir}" "${staging_dir}"
  install -d -m 755 "${staging_dir}"
  tar -xzf "${release_tar}" -C "${staging_dir}"
  [ -x "${staging_dir}/${release_name}/bin/${release_name}" ] || die "invalid release archive"

  mv "${staging_dir}" "${release_dir}"
  chown -R "${service_user}:${service_user}" "${release_dir}"

  write_runtime_env
  write_systemd_service
  write_nginx_site

  switch_current_to "${release_dir}/${release_name}"
  switched="true"

  log "restarting ${app_name}.service"
  systemctl restart "${app_name}.service"

  if ! wait_for_health 45; then
    die "new release did not pass health check"
  fi

  cleanup_old_releases
  ensure_free_space "after cleanup"

  systemctl --no-pager --full status "${app_name}.service"
  completed="true"
  log "deployment completed release=${release_id}"
}

trap on_exit EXIT
main

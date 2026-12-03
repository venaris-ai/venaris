#!/usr/bin/env bash
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Run as root." >&2
  exit 1
fi

CONF_FILE=${VSFTPD_CONF_FILE:-/etc/vsftpd.conf}
USER_CONFIG_DIR=${FTPS_USER_CONFIG_DIR:-/etc/vsftpd_user_conf}
CERT_FILE=${FTPS_TLS_CERT_FILE:-/etc/letsencrypt/live/cams.venaris.io/fullchain.pem}
KEY_FILE=${FTPS_TLS_KEY_FILE:-/etc/letsencrypt/live/cams.venaris.io/privkey.pem}
PROVISIONER_ENV_FILE=${FTPS_PROVISIONER_ENV_FILE:-/opt/venaris-worker/.env.provisioner}

[[ -r "$CERT_FILE" ]] || { echo "TLS certificate not readable: $CERT_FILE" >&2; exit 1; }
[[ -r "$KEY_FILE" ]] || { echo "TLS private key not readable: $KEY_FILE" >&2; exit 1; }
[[ -f "$CONF_FILE" ]] || { echo "vsftpd config not found: $CONF_FILE" >&2; exit 1; }
[[ -f "$PROVISIONER_ENV_FILE" ]] || { echo "Provisioner env file not found: $PROVISIONER_ENV_FILE" >&2; exit 1; }

if ! grep -q '^FTPS_CREDENTIAL_ENCRYPTION_KEY=' "$PROVISIONER_ENV_FILE"; then
  printf '\nFTPS_CREDENTIAL_ENCRYPTION_KEY=%s\n' "$(openssl rand -hex 32)" >> "$PROVISIONER_ENV_FILE"
fi
chmod 0600 "$PROVISIONER_ENV_FILE"

backup="${CONF_FILE}.venaris-ftps.$(date -u +%Y%m%dT%H%M%SZ).bak"
cp -a "$CONF_FILE" "$backup"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

sed -E '/^[[:space:]]*(ssl_enable|rsa_cert_file|rsa_private_key_file|ssl_sslv2|ssl_sslv3|ssl_tlsv1|ssl_tlsv1_1|ssl_tlsv1_2|force_local_logins_ssl|force_local_data_ssl|user_config_dir|require_ssl_reuse)=/d' "$CONF_FILE" > "$tmp"
cat >> "$tmp" <<EOF

# Venaris: explicit FTPS on the existing control port. Existing FTP users remain compatible.
ssl_enable=YES
rsa_cert_file=$CERT_FILE
rsa_private_key_file=$KEY_FILE
ssl_sslv2=NO
ssl_sslv3=NO
ssl_tlsv1=NO
ssl_tlsv1_1=NO
ssl_tlsv1_2=YES
force_local_logins_ssl=NO
force_local_data_ssl=NO
require_ssl_reuse=NO
user_config_dir=$USER_CONFIG_DIR
EOF

install -d -o root -g root -m 0750 "$USER_CONFIG_DIR"
install -o root -g root -m 0640 "$tmp" "$CONF_FILE"
systemctl restart vsftpd
systemctl is-active --quiet vsftpd
install -d -o root -g root -m 0755 /etc/letsencrypt/renewal-hooks/deploy
install -o root -g root -m 0750 "$(dirname "$0")/cert-renewal-hook.sh" /etc/letsencrypt/renewal-hooks/deploy/venaris-ftps-reload
echo "FTPS enabled on the existing FTP listener. Previous config: $backup"


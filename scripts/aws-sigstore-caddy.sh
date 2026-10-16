#!/usr/bin/env bash
# Instala Caddy (versión fijada, verificada por SHA-512) en la EC2 de Sigstore con la configuración de
# infra/sigstore/Caddyfile. Uso: ./scripts/aws-sigstore-caddy.sh [--iniciar]
# Sin --iniciar solo instala: arrancar antes de que el DNS resuelva consume intentos ACME de Let's Encrypt.
set -euo pipefail
cd "$(dirname "$0")/.."
V=2.11.7
I="$(terraform -chdir=infra/base output -raw sigstore_instance_id)"; R="$(terraform -chdir=infra/base output -raw region)"
CADDYFILE_B64="$(base64 -w0 infra/sigstore/Caddyfile)"
INICIAR="${1:-}"
read -r -d '' SCRIPT <<EOS || true
set -euo pipefail
cd /tmp
curl -fsSLO https://github.com/caddyserver/caddy/releases/download/v$V/caddy_${V}_linux_amd64.tar.gz
curl -fsSLO https://github.com/caddyserver/caddy/releases/download/v$V/caddy_${V}_checksums.txt
grep " caddy_${V}_linux_amd64.tar.gz\$" caddy_${V}_checksums.txt | sha512sum -c -
tar xzf caddy_${V}_linux_amd64.tar.gz caddy && install -m 0755 caddy /usr/local/bin/caddy
id caddy >/dev/null 2>&1 || useradd --system --home /var/lib/caddy --shell /sbin/nologin caddy
mkdir -p /etc/caddy /var/lib/caddy && chown caddy:caddy /var/lib/caddy
echo $CADDYFILE_B64 | base64 -d > /etc/caddy/Caddyfile
/usr/local/bin/caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
cat > /etc/systemd/system/caddy.service <<'UNIT'
[Unit]
Description=Caddy (TLS de Sigstore)
After=network-online.target
Wants=network-online.target
[Service]
User=caddy
Group=caddy
Environment=XDG_DATA_HOME=/var/lib/caddy XDG_CONFIG_HOME=/var/lib/caddy
ExecStart=/usr/local/bin/caddy run --config /etc/caddy/Caddyfile --adapter caddyfile
ExecReload=/usr/local/bin/caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
AmbientCapabilities=CAP_NET_BIND_SERVICE
Restart=on-failure
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload && systemctl enable caddy
[ "$INICIAR" = "--iniciar" ] && systemctl restart caddy && sleep 3 && systemctl is-active caddy
caddy version
EOS
C=$(aws ssm send-command --region "$R" --instance-ids "$I" --document-name AWS-RunShellScript \
  --parameters "$(python3 -c 'import json,sys;print(json.dumps({"commands":[sys.argv[1]]}))' "$SCRIPT")" --query Command.CommandId --output text)
aws ssm wait command-executed --region "$R" --command-id "$C" --instance-id "$I" || true
aws ssm get-command-invocation --region "$R" --command-id "$C" --instance-id "$I" --query '[Status,StandardOutputContent,StandardErrorContent]' --output text

#!/bin/sh
set -eu

ORIGIN="${STS_LAB05_OPENWEBUI_PUBLIC_ORIGIN:-https://localhost:3000}"
HOST=$(printf '%s' "$ORIGIN" | sed -e 's#^[a-zA-Z][a-zA-Z0-9+.-]*://##' -e 's#[:/].*##')

mkdir -p /etc/nginx/certs
cp /certs/localhost.key /etc/nginx/certs/localhost.key

case "$HOST" in
  ""|localhost|127.0.0.1)
    cp /certs/localhost.crt /etc/nginx/certs/localhost.crt
    ;;
  *)
    if printf '%s' "$HOST" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
      SAN="DNS:localhost,IP:127.0.0.1,IP:${HOST}"
    else
      SAN="DNS:localhost,DNS:${HOST},IP:127.0.0.1"
    fi
    openssl req -new -x509 \
      -key /etc/nginx/certs/localhost.key \
      -sha256 -days 3650 \
      -out /etc/nginx/certs/localhost.crt \
      -subj "/CN=${HOST}" \
      -addext "subjectAltName=${SAN}"
    ;;
esac

exec nginx -g 'daemon off;'

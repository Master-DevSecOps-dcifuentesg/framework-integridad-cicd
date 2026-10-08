#!/usr/bin/env bash
# Genera la CA del laboratorio y el certificado TLS del registro OCI local.
# El registro se sirve por HTTPS como lo hará ECR en la etapa EKS; así el laboratorio no depende
# de las opciones de registro inseguro de los controladores (docs/fase-3/bitacora.md, I10).
set -euo pipefail
D="$(dirname "$0")/../lab/.trust/registro"; mkdir -p "$D"; cd "$D"
[ -f ca.crt ] && { echo "CA existente en $D (bórrela para regenerar)"; exit 0; }
# Extensiones completas: verificadores X.509 estrictos (p. ej. Python >= 3.13) rechazan una CA sin
# keyUsage (bitácora, I16).
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
  -subj "/O=framework-integridad-cicd/CN=CA del laboratorio" -keyout ca.key -out ca.crt \
  -addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
  -addext "keyUsage=critical,keyCertSign,cRLSign" \
  -addext "subjectKeyIdentifier=hash" 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
  -subj "/O=framework-integridad-cicd/CN=kind-registry" -keyout registro.key -out registro.csr 2>/dev/null
printf "subjectAltName=DNS:kind-registry,DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nauthorityKeyIdentifier=keyid\nsubjectKeyIdentifier=hash\n" > ext.cnf
openssl x509 -req -in registro.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile ext.cnf -out registro.crt 2>/dev/null
chmod 644 registro.crt registro.key ca.crt
rm -f registro.csr ext.cnf
echo "CA y certificado generados en $D"

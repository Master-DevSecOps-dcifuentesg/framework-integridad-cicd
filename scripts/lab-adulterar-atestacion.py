#!/usr/bin/env python3
"""Escenario A3 — adulteración de la atestación de procedencia (docs/fase-2/03-protocolo-experimental.md §4.4).

Toma una imagen firmada y atestada correctamente y reemplaza su atestación SLSA por una versión
adulterada: modifica el contenido de la carga útil del sobre DSSE **sin volver a firmar**, de modo que
la firma del sobre deja de corresponder al contenido. La firma de la imagen permanece intacta.

Pasos:
  1. Localiza, vía la API de referrers de OCI 1.1, el bundle de Sigstore que contiene la atestación.
  2. Decodifica la carga útil (enunciado in-toto) y modifica el campo indicado.
  3. Publica el bundle adulterado como nuevo referrer de la misma imagen.
  4. Elimina el referrer de la atestación original, para que solo quede la evidencia adulterada.

Uso:
  lab-adulterar-atestacion.py <repositorio> <digest> [--campo builder|material] [--registro URL] [--ca CA]
                              [--no-borrar]
Autenticación opcional (ECR): variables REGISTRO_USUARIO y REGISTRO_CLAVE.
  En ECR el referrer original se elimina con la API de ECR (batch-delete-image), no con la del registro:
  usar --no-borrar y eliminarlo después (scripts/aws-escenarios.sh lo hace).

Ejemplo:
  ./scripts/lab-adulterar-atestacion.py app-referencia sha256:abcd… --campo builder
"""
import argparse
import base64
import hashlib
import json
import os
import ssl
import sys
import urllib.error
import urllib.request

MT_MANIFIESTO = "application/vnd.oci.image.manifest.v1+json"
MT_INDICE = "application/vnd.oci.image.index.v1+json"
TIPO_SLSA = "https://slsa.dev/provenance/v1"
CONSTRUCTOR_ATACANTE = "https://kubernetes.io/namespaces/pipeline/serviceaccounts/atacante"


class Registro:
    def __init__(self, base, ca=None):
        self.base = base.rstrip("/")
        self.ctx = ssl.create_default_context(cafile=ca)  # sin CA: almacén del sistema
        usuario, clave = os.environ.get("REGISTRO_USUARIO"), os.environ.get("REGISTRO_CLAVE")
        self.auth = ("Basic " + base64.b64encode(f"{usuario}:{clave}".encode()).decode()) if usuario else None

    def _req(self, metodo, ruta, datos=None, cabeceras=None):
        url = ruta if ruta.startswith("http") else self.base + ruta
        cab = dict(cabeceras or {})
        if self.auth:
            cab["Authorization"] = self.auth
        req = urllib.request.Request(url, data=datos, method=metodo, headers=cab)
        return urllib.request.urlopen(req, context=self.ctx)

    def json(self, ruta, acepta):
        return json.load(self._req("GET", ruta, cabeceras={"Accept": acepta}))

    def blob(self, repo, digest):
        # ECR responde con una redirección a una URL prefirmada de S3, que rechaza la petición si además
        # lleva la cabecera Authorization: se sigue la redirección sin credenciales.
        class SinRedireccion(urllib.request.HTTPRedirectHandler):
            def redirect_request(self, *a, **k):
                return None
        cab = {"Authorization": self.auth} if self.auth else {}
        req = urllib.request.Request(f"{self.base}/v2/{repo}/blobs/{digest}", headers=cab)
        abridor = urllib.request.build_opener(SinRedireccion, urllib.request.HTTPSHandler(context=self.ctx))
        try:
            return abridor.open(req).read()
        except urllib.error.HTTPError as e:
            if e.code in (301, 302, 303, 307, 308):
                return urllib.request.urlopen(e.headers["Location"], context=self.ctx).read()
            raise

    def subir_blob(self, repo, datos):
        digest = "sha256:" + hashlib.sha256(datos).hexdigest()
        r = self._req("POST", f"/v2/{repo}/blobs/uploads/")
        ubicacion = r.headers["Location"]
        sep = "&" if "?" in ubicacion else "?"
        self._req("PUT", f"{ubicacion}{sep}digest={digest}", datos, {"Content-Type": "application/octet-stream"})
        return digest, len(datos)

    def subir_manifiesto(self, repo, manifiesto):
        datos = json.dumps(manifiesto, separators=(",", ":")).encode()
        digest = "sha256:" + hashlib.sha256(datos).hexdigest()
        self._req("PUT", f"/v2/{repo}/manifests/{digest}", datos, {"Content-Type": MT_MANIFIESTO})
        return digest

    def borrar_manifiesto(self, repo, digest):
        self._req("DELETE", f"/v2/{repo}/manifests/{digest}")


def localizar_atestacion(reg, repo, digest):
    """Devuelve (digest del manifiesto, manifiesto, bundle) del referrer con la atestación SLSA.

    En cosign v3 la firma de la imagen también es un sobre DSSE (predicateType
    https://sigstore.dev/cosign/sign/v1), así que se selecciona por el tipo de predicado.
    """
    indice = reg.json(f"/v2/{repo}/referrers/{digest}", MT_INDICE)
    for ref in indice.get("manifests", []):
        if "sigstore.bundle" not in (ref.get("artifactType") or ""):
            continue
        manifiesto = reg.json(f"/v2/{repo}/manifests/{ref['digest']}", MT_MANIFIESTO)
        bundle = json.loads(reg.blob(repo, manifiesto["layers"][0]["digest"]))
        if "dsseEnvelope" not in bundle:
            continue
        enunciado = json.loads(base64.b64decode(bundle["dsseEnvelope"]["payload"]))
        if enunciado.get("predicateType") == TIPO_SLSA:
            return ref["digest"], manifiesto, bundle
    return None, None, None


def adulterar(bundle, campo):
    sobre = bundle["dsseEnvelope"]
    enunciado = json.loads(base64.b64decode(sobre["payload"]))
    predicado = enunciado["predicate"]
    if campo == "builder":
        antes = predicado["runDetails"]["builder"]["id"]
        predicado["runDetails"]["builder"]["id"] = CONSTRUCTOR_ATACANTE
        despues = CONSTRUCTOR_ATACANTE
    else:  # material: se altera el resumen del primer material declarado
        material = predicado["buildDefinition"]["resolvedDependencies"][0]
        algoritmo, antes = next(iter(material["digest"].items()))
        despues = "0" * len(antes)
        material["digest"][algoritmo] = despues
    # Se reemplaza la carga útil; las firmas del sobre (sobre["signatures"]) NO se tocan.
    sobre["payload"] = base64.b64encode(json.dumps(enunciado, separators=(",", ":")).encode()).decode()
    return antes, despues


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("repositorio")
    p.add_argument("digest")
    p.add_argument("--campo", choices=["builder", "material"], default="builder")
    p.add_argument("--registro", default="https://127.0.0.1:5001")
    p.add_argument("--ca", default="lab/.trust/registro/ca.crt", help="CA del registro; 'sistema' para la del sistema")
    p.add_argument("--no-borrar", action="store_true", help="no eliminar el referrer original")
    a = p.parse_args()

    reg = Registro(a.registro, None if a.ca == "sistema" else a.ca)
    original, manifiesto, bundle = localizar_atestacion(reg, a.repositorio, a.digest)
    if not original:
        sys.exit(f"No se encontró una atestación SLSA para {a.repositorio}@{a.digest}")

    antes, despues = adulterar(bundle, a.campo)
    capa_digest, capa_tam = reg.subir_blob(a.repositorio, json.dumps(bundle, separators=(",", ":")).encode())
    manifiesto["layers"][0]["digest"] = capa_digest
    manifiesto["layers"][0]["size"] = capa_tam
    manifiesto.setdefault("annotations", {})["experimento/escenario"] = "A3"
    nuevo = reg.subir_manifiesto(a.repositorio, manifiesto)
    if not a.no_borrar:
        reg.borrar_manifiesto(a.repositorio, original)

    print(f"campo adulterado : {a.campo}")
    print(f"valor original   : {antes}")
    print(f"valor adulterado : {despues}")
    print(f"referrer original: {original} ({'conservado: eliminar aparte' if a.no_borrar else 'eliminado'})")
    print(f"referrer A3      : {nuevo}")


if __name__ == "__main__":
    main()

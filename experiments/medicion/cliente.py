#!/usr/bin/env python3
"""Cliente de medición del experimento (Fase 4). Se ejecuta como Job dentro de cada clúster EKS.

Cada repetición envía la creación de un pod con dryRun=All: el API server ejecuta la admisión completa
(mutación y validación de los webhooks) sin persistir ni programar el pod. Así se aísla exactamente lo que
miden RQ1 y RQ2, sin ruido de planificación, descarga de imágenes ni límite de pods por nodo.

Por repetición se registra:
  - resultado de admisión y motivo del rechazo (RQ1);
  - latencia de la petición medida en el cliente con reloj monotónico de alta resolución, sobre una
    conexión HTTPS persistente, de modo que no incluye el establecimiento de TLS (RQ2);
  - la cubeta del histograma apiserver_admission_webhook_admission_duration_seconds en que cayó cada
    webhook invocado por esa petición (verificación cruzada; el histograma no da valores por petición);
  - la imagen admitida, para verificar la mutación al resumen (V1).

El plan se recibe en la variable PLAN (JSON). La salida es JSONL por stdout: un registro de metadatos
y un registro por repetición. Solo usa la biblioteca estándar.
"""
import datetime
import http.client
import json
import os
import random
import re
import ssl
import sys
import time
import uuid

SA = "/var/run/secrets/kubernetes.io/serviceaccount"
METRICA = "apiserver_admission_webhook_admission_duration_seconds_bucket"
PATRON = re.compile(METRICA + r'\{([^}]*)\} ([0-9.e+]+)')


def log(*a):
    print(*a, file=sys.stderr, flush=True)


class Api:
    """Conexión HTTPS persistente con el API server, autenticada con la cuenta de servicio del Job."""

    def __init__(self):
        self.host = os.environ["KUBERNETES_SERVICE_HOST"]
        self.puerto = int(os.environ.get("KUBERNETES_SERVICE_PORT", "443"))
        self.ctx = ssl.create_default_context(cafile=f"{SA}/ca.crt")
        self.token = open(f"{SA}/token").read().strip()
        self.conexion = None

    def _conectar(self):
        self.conexion = http.client.HTTPSConnection(self.host, self.puerto, context=self.ctx, timeout=60)
        self.conexion.connect()

    def peticion(self, metodo, ruta, cuerpo=None):
        """Devuelve (estado, cuerpo, latencia en ms). Reintenta una vez si la conexión se cerró."""
        cab = {"Authorization": f"Bearer {self.token}", "Accept": "application/json"}
        datos = None
        if cuerpo is not None:
            datos = json.dumps(cuerpo).encode()
            cab["Content-Type"] = "application/json"
        for intento in (1, 2):
            if self.conexion is None:
                self._conectar()
            try:
                t0 = time.perf_counter_ns()
                self.conexion.request(metodo, ruta, body=datos, headers=cab)
                r = self.conexion.getresponse()
                contenido = r.read()
                t1 = time.perf_counter_ns()
                return r.status, contenido, (t1 - t0) / 1e6
            except (http.client.HTTPException, OSError):
                self.conexion = None
                if intento == 2:
                    raise


def histograma(api):
    """{(etiquetas de la serie sin le, le): conteo} del histograma de latencia de webhooks de admisión.

    La clave incluye todas las etiquetas (name, operation, type, rejected…): si se omitiera alguna, las
    series de peticiones aceptadas y rechazadas se sobrescribirían entre sí.
    """
    _, cuerpo, _ = api.peticion("GET", "/metrics")
    res = {}
    for linea in cuerpo.decode().splitlines():
        m = PATRON.match(linea)
        if m:
            et = {k: v.strip('"') for k, v in (kv.split("=", 1) for kv in m.group(1).split(","))}
            le = et.pop("le")
            res[(tuple(sorted(et.items())), le)] = float(m.group(2))
    return res


def cubetas(antes, despues):
    """Para cada webhook invocado entre dos lecturas, la cubeta más baja que se incrementó."""
    invocados = {}
    for (serie, le), v in despues.items():
        if v - antes.get((serie, le), 0.0) > 0:
            et = dict(serie)
            clave = f"{et.get('type')}/{et.get('name')}"
            cota = float("inf") if le == "+Inf" else float(le)
            invocados[clave] = min(invocados.get(clave, float("inf")), cota)
    return {k: ("+Inf" if v == float("inf") else v) for k, v in invocados.items()}


def pod(nombre, imagen, escenario, condicion):
    return {
        "apiVersion": "v1", "kind": "Pod",
        "metadata": {"name": nombre, "labels": {"experimento/escenario": escenario, "experimento/condicion": condicion}},
        "spec": {"containers": [{
            "name": "app", "image": imagen, "imagePullPolicy": "Always",
            "securityContext": {"allowPrivilegeEscalation": False, "runAsNonRoot": True},
        }]},
    }


def construir_plan(plan):
    """Lista aleatorizada de repeticiones; el calentamiento va primero y se marca para excluirlo."""
    rnd = random.Random(plan["semilla"])
    calentamiento, principal = [], []
    for condicion, ns in plan["condiciones"].items():
        for i in range(plan["calentamiento"]):
            calentamiento.append((condicion, ns, "A0", plan["escenarios"]["A0"]["etiquetas"][0], i + 1, True))
        for esc, cfg in plan["escenarios"].items():
            for i in range(cfg["n"]):
                etiqueta = cfg["etiquetas"][i % len(cfg["etiquetas"])]   # p. ej. A3: constructor/material alternados
                principal.append((condicion, ns, esc, etiqueta, i + 1, False))
    rnd.shuffle(calentamiento)
    # Aleatorización conjunta de condiciones y escenarios del clúster: la deriva temporal afecta por igual a
    # la condición con política y a su línea base sin verificación.
    rnd.shuffle(principal)
    return calentamiento + principal


def main():
    plan = json.loads(os.environ["PLAN"])
    api = Api()
    imagen_base = plan["imagen_base"]
    corrida = plan.get("corrida") or datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")

    _, version, _ = api.peticion("GET", "/version")
    print(json.dumps({"tipo": "metadatos", "corrida": corrida, "cluster": plan["cluster"],
                      "kubernetes": json.loads(version).get("gitVersion"), "semilla": plan["semilla"],
                      "plan": plan, "inicio": datetime.datetime.now(datetime.timezone.utc).isoformat()}), flush=True)

    repeticiones = construir_plan(plan)
    log(f"{len(repeticiones)} repeticiones ({plan['calentamiento'] * len(plan['condiciones'])} de calentamiento)")
    antes = histograma(api)
    for k, (condicion, ns, esc, etiqueta, rep, calentamiento) in enumerate(repeticiones, 1):
        nombre = f"{condicion.lower()}-{esc.lower()}-{rep:04d}-{uuid.uuid4().hex[:6]}"
        imagen = f"{imagen_base}:{etiqueta}"
        registro = {
            "tipo": "repeticion", "corrida": corrida, "run_id": nombre, "cluster": plan["cluster"],
            "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "condicion": condicion, "namespace": ns, "escenario": esc, "variante": etiqueta,
            "repeticion": rep, "orden": k, "warmup": calentamiento, "imagen_solicitada": imagen,
            "excluida": False, "motivo_exclusion": None,
        }
        try:
            estado, cuerpo, ms = api.peticion("POST", f"/api/v1/namespaces/{ns}/pods?dryRun=All",
                                              pod(nombre, imagen, esc, condicion))
            despues = histograma(api)
            registro.update(http_status=estado, latencia_ms=round(ms, 3), webhooks=cubetas(antes, despues))
            antes = despues
            datos = json.loads(cuerpo or b"{}")
            if estado == 201:
                registro.update(admitido=1, motivo_rechazo=None,
                                imagen_admitida=datos["spec"]["containers"][0]["image"])
            elif "admission webhook" in datos.get("message", "") and "denied" in datos.get("message", ""):
                registro.update(admitido=0, motivo_rechazo=datos["message"][:2000], imagen_admitida=None)
            else:
                # Un fallo que no es un rechazo por política (red, cuota, error interno) no es una detección:
                # se conserva en el conjunto de datos pero se excluye del análisis (criterio VE6).
                registro.update(admitido=None, excluida=True,
                                motivo_exclusion=f"HTTP {estado}: {datos.get('message', '')[:500]}")
        except Exception as e:  # noqa: BLE001
            registro.update(admitido=None, excluida=True, motivo_exclusion=f"{type(e).__name__}: {e}")
            antes = histograma(api)
        print(json.dumps(registro, ensure_ascii=False), flush=True)
        if k % 50 == 0:
            log(f"{k}/{len(repeticiones)}")
    print(json.dumps({"tipo": "fin", "corrida": corrida,
                      "fin": datetime.datetime.now(datetime.timezone.utc).isoformat()}), flush=True)


if __name__ == "__main__":
    main()

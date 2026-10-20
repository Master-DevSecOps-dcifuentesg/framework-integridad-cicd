#!/usr/bin/env python3
"""Análisis estadístico de la Fase 4 (plan de la sección 2.9 del documento).

Uso (dentro del contenedor fijado; ver experiments/analisis/ejecutar.sh):
    python3 analizar.py <directorio con *.jsonl> <directorio de salida>

RQ1  Detección por condición y escenario de ataque: proporción, intervalo de Wilson (bilateral 95 % y cota
     inferior unilateral 95 %) y prueba binomial exacta unilateral frente a 0,95.
     Falsos positivos (A0 en C2/C3): proporción, cota superior unilateral 95 % y binomial frente a 0,01.
     VE3: en C1 los ataques deben admitirse.
RQ2  Latencia de admisión de A0 por condición: p50, p95, p99 con IC bootstrap percentil (10 000 réplicas);
     sobrecosto frente a la línea base C1 del mismo clúster, con IC bootstrap.
     Verificación cruzada: proporción de admisiones cuyo webhook cayó en la cubeta <= 0,5 s del histograma.
RQ3  Latencias C2 vs C3: Mann-Whitney U bilateral y delta de Cliff con IC bootstrap. Detección C2 vs C3 por
     escenario: prueba exacta de Fisher. Corrección de Bonferroni sobre las cuatro comparaciones (α = 0,0125).
     Control de validez: línea base C1 del clúster de C2 frente a la del clúster de C3.
"""
import glob
import json
import math
import os
import sys

import numpy as np
from scipy import stats

ALFA = 0.05
ALFA_BONF = ALFA / 4
B = 10_000
RNG = np.random.default_rng(20261019)
ATAQUES = ["A1", "A2", "A3"]


def wilson(k, n, z):
    if n == 0:
        return (float("nan"), float("nan"))
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def bootstrap(x, f, b=B):
    x = np.asarray(x)
    idx = RNG.integers(0, len(x), size=(b, len(x)))
    return np.array([f(x[i]) for i in idx])


def ic_percentil(x, q):
    vals = bootstrap(x, lambda m: np.percentile(m, q))
    return float(np.percentile(x, q)), float(np.percentile(vals, 2.5)), float(np.percentile(vals, 97.5))


def ic_diferencia_percentil(x, y, q):
    """Diferencia de percentiles x − y, con IC bootstrap remuestreando ambos grupos de forma independiente."""
    x, y = np.asarray(x), np.asarray(y)
    ix = RNG.integers(0, len(x), size=(B, len(x)))
    iy = RNG.integers(0, len(y), size=(B, len(y)))
    d = np.percentile(x[ix], q, axis=1) - np.percentile(y[iy], q, axis=1)
    return (float(np.percentile(x, q) - np.percentile(y, q)), float(np.percentile(d, 2.5)), float(np.percentile(d, 97.5)))


def cliff(x, y):
    u = stats.mannwhitneyu(x, y, alternative="two-sided").statistic
    return 2 * u / (len(x) * len(y)) - 1


def ic_cliff(x, y, b=2000):
    x, y = np.asarray(x), np.asarray(y)
    vals = [cliff(x[RNG.integers(0, len(x), len(x))], y[RNG.integers(0, len(y), len(y))]) for _ in range(b)]
    return float(np.percentile(vals, 2.5)), float(np.percentile(vals, 97.5))


def cargar(directorio):
    regs, meta = [], []
    for f in sorted(glob.glob(os.path.join(directorio, "*.jsonl"))):
        for linea in open(f, encoding="utf-8"):
            if not linea.startswith("{"):
                continue
            r = json.loads(linea)
            if r.get("tipo") == "repeticion":
                regs.append(r)
            elif r.get("tipo") == "metadatos":
                meta.append(r)
    return regs, meta


def grupo(r):
    """Etiqueta de la condición con su clúster: la línea base C1 se distingue por clúster."""
    return f"C1@{r['cluster'].split('-')[0]}" if r["condicion"] == "C1" else r["condicion"]


def main():
    entrada, salida = sys.argv[1], sys.argv[2]
    os.makedirs(salida, exist_ok=True)
    todos, meta = cargar(entrada)
    calentamiento = [r for r in todos if r["warmup"]]
    excluidas = [r for r in todos if not r["warmup"] and r["excluida"]]
    datos = [r for r in todos if not r["warmup"] and not r["excluida"]]
    res = {"corridas": sorted({m["corrida"] for m in meta}), "n_total": len(todos),
           "n_calentamiento": len(calentamiento), "n_excluidas": len(excluidas),
           "motivos_exclusion": sorted({r["motivo_exclusion"] for r in excluidas}), "n_analizadas": len(datos)}

    # ---------------------------------------------------------------- RQ1 y falsos positivos
    rq1, fp, ve3 = [], [], []
    for g in sorted({grupo(r) for r in datos}):
        for esc in ["A0"] + ATAQUES:
            sel = [r for r in datos if grupo(r) == g and r["escenario"] == esc]
            n = len(sel)
            if not n:
                continue
            rech = sum(1 for r in sel if r["admitido"] == 0)
            if g.startswith("C1"):
                ve3.append({"grupo": g, "escenario": esc, "n": n, "admitidos": n - rech, "tasa_admision": (n - rech) / n})
            elif esc == "A0":
                fp.append({"grupo": g, "n": n, "falsos_positivos": rech, "tasa": rech / n,
                           "cota_superior_95_unilateral": wilson(rech, n, 1.6449)[1],
                           "p_binomial_menor_que_0.01": stats.binomtest(rech, n, 0.01, alternative="less").pvalue})
            else:
                variantes = {}
                for v in sorted({r["variante"] for r in sel}):
                    sv = [r for r in sel if r["variante"] == v]
                    variantes[v] = {"n": len(sv), "detectados": sum(1 for r in sv if r["admitido"] == 0)}
                rq1.append({"grupo": g, "escenario": esc, "n": n, "detectados": rech, "tasa": rech / n,
                            "ic95_wilson": wilson(rech, n, 1.96),
                            "cota_inferior_95_unilateral": wilson(rech, n, 1.6449)[0],
                            "p_binomial_mayor_que_0.95": stats.binomtest(rech, n, 0.95, alternative="greater").pvalue,
                            "variantes": variantes})
    res.update(rq1=rq1, falsos_positivos=fp, ve3=ve3)

    # ---------------------------------------------------------------- RQ2
    lat = {g: [r["latencia_ms"] for r in datos if grupo(r) == g and r["escenario"] == "A0" and r["admitido"] == 1]
           for g in sorted({grupo(r) for r in datos})}
    rq2 = {}
    for g, x in lat.items():
        rq2[g] = {"n": len(x), "media": float(np.mean(x)),
                  **{f"p{q}": ic_percentil(x, q) for q in (50, 95, 99)}}
    sobrecosto = {}
    for cond, base in (("C2", "C1@c2"), ("C3", "C1@c3")):
        if cond in lat and base in lat:
            sobrecosto[cond] = {f"p{q}": ic_diferencia_percentil(lat[cond], lat[base], q) for q in (50, 95, 99)}
    # verificación cruzada con el histograma del API server: cubeta del webhook de la condición
    # Solo los webhooks de verificación de imágenes: Kyverno registra además monitor-webhooks.kyverno.svc,
    # que se dispara con su propio latido y puede caer entre dos lecturas del histograma.
    def es_verificador(clave):
        nombre = clave.split("/", 1)[-1]
        return nombre.startswith("ivpol.") or nombre == "policy.sigstore.dev"

    cubetas = {}
    for cond in ("C2", "C3"):
        sel = [r for r in datos if r["condicion"] == cond and r["escenario"] == "A0" and r["admitido"] == 1]
        cotas = []
        for r in sel:
            propios = [v for k, v in r.get("webhooks", {}).items() if es_verificador(k)]
            if propios:
                cotas.append(max(float("inf") if v == "+Inf" else v for v in propios))
        cubetas[cond] = {"n_con_cubeta": len(cotas),
                         "proporcion_hasta_0.5s": (sum(1 for c in cotas if c <= 0.5) / len(cotas)) if cotas else None}
    # control de VE: en C1 no debe invocarse el webhook de verificación
    invocaciones_c1 = sum(1 for r in datos if r["condicion"] == "C1" and any(
        es_verificador(k) for k in r.get("webhooks", {})))
    res.update(rq2=rq2, sobrecosto=sobrecosto, histograma=cubetas, invocaciones_verificador_en_C1=invocaciones_c1)

    # ---------------------------------------------------------------- RQ3
    rq3 = []
    if "C2" in lat and "C3" in lat:
        mw = stats.mannwhitneyu(lat["C2"], lat["C3"], alternative="two-sided")
        rq3.append({"contraste": "latencia A0, C2 vs C3", "prueba": "Mann-Whitney U", "estadistico": float(mw.statistic),
                    "p": float(mw.pvalue), "significativo_bonferroni": bool(mw.pvalue < ALFA_BONF),
                    "delta_cliff": cliff(lat["C2"], lat["C3"]), "ic95_delta": ic_cliff(lat["C2"], lat["C3"])})
    for esc in ATAQUES:
        t = []
        for cond in ("C2", "C3"):
            sel = [r for r in datos if r["condicion"] == cond and r["escenario"] == esc]
            t.append([sum(1 for r in sel if r["admitido"] == 0), sum(1 for r in sel if r["admitido"] == 1)])
        if all(sum(f) for f in t):
            p = stats.fisher_exact(t).pvalue
            rq3.append({"contraste": f"detección {esc}, C2 vs C3", "prueba": "Fisher exacta", "tabla": t,
                        "p": float(p), "significativo_bonferroni": bool(p < ALFA_BONF),
                        "diferencia_proporciones": t[0][0] / sum(t[0]) - t[1][0] / sum(t[1])})
    base = None
    if "C1@c2" in lat and "C1@c3" in lat:
        mw = stats.mannwhitneyu(lat["C1@c2"], lat["C1@c3"], alternative="two-sided")
        base = {"contraste": "línea base C1, clúster C2 vs clúster C3", "p": float(mw.pvalue),
                "delta_cliff": cliff(lat["C1@c2"], lat["C1@c3"]), "ic95_delta": ic_cliff(lat["C1@c2"], lat["C1@c3"])}
    res.update(rq3=rq3, control_lineas_base=base, alfa_bonferroni=ALFA_BONF)

    json.dump(res, open(os.path.join(salida, "resumen.json"), "w"), indent=2, ensure_ascii=False)
    figura(lat, salida)
    informe(res, salida)
    print(open(os.path.join(salida, "informe.md"), encoding="utf-8").read())


def figura(lat, salida):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    estilos = {"C1@c2": ("#9e9e9e", "--"), "C2": ("#1565C0", "-"), "C1@c3": ("#616161", ":"), "C3": ("#E08C00", "-")}
    nombres = {"C1@c2": "C1 (clúster de C2)", "C2": "C2 · Kyverno", "C1@c3": "C1 (clúster de C3)", "C3": "C3 · Policy-Controller"}
    fig, ax = plt.subplots(figsize=(7.5, 4.2), dpi=200)
    for g in ("C1@c2", "C2", "C1@c3", "C3"):
        if g in lat and lat[g]:
            x = np.sort(lat[g]); y = np.arange(1, len(x) + 1) / len(x)
            ax.step(x, y, where="post", color=estilos[g][0], linestyle=estilos[g][1], label=f"{nombres[g]} (n={len(x)})")
    ax.axhline(0.95, color="#B71C1C", linewidth=0.8, alpha=0.6)
    ax.text(ax.get_xlim()[1], 0.95, " p95", va="center", fontsize=8, color="#B71C1C")
    ax.set_xscale("log"); ax.set_xlabel("Latencia de admisión (ms, escala logarítmica)")
    ax.set_ylabel("Proporción acumulada"); ax.grid(alpha=0.3, which="both"); ax.legend(fontsize=8, loc="lower right")
    fig.tight_layout(); fig.savefig(os.path.join(salida, "latencia-ecdf.png")); plt.close(fig)


def informe(res, salida):
    f = lambda v: f"{v:.4f}" if isinstance(v, float) else str(v)
    L = [f"# Resultados — corridas {', '.join(res['corridas'])}", "",
         f"Repeticiones: {res['n_total']} (calentamiento {res['n_calentamiento']}, excluidas {res['n_excluidas']}, "
         f"analizadas {res['n_analizadas']}).", ""]
    if res["motivos_exclusion"]:
        L += ["Motivos de exclusión: " + "; ".join(res["motivos_exclusion"]), ""]
    L += ["## RQ1 — detección", "", "| Grupo | Escenario | n | Detectados | Tasa | IC95 % Wilson | Cota inf. 95 % | p (H1: p>0,95) |",
          "|---|---|---:|---:|---:|---|---:|---:|"]
    for r in res["rq1"]:
        L.append(f"| {r['grupo']} | {r['escenario']} | {r['n']} | {r['detectados']} | {r['tasa']:.3f} | "
                 f"[{r['ic95_wilson'][0]:.3f}, {r['ic95_wilson'][1]:.3f}] | {r['cota_inferior_95_unilateral']:.4f} | "
                 f"{r['p_binomial_mayor_que_0.95']:.4g} |")
    L += ["", "## Falsos positivos (A0)", "", "| Grupo | n | FP | Tasa | Cota sup. 95 % | p (H1: p<0,01) |", "|---|---:|---:|---:|---:|---:|"]
    for r in res["falsos_positivos"]:
        L.append(f"| {r['grupo']} | {r['n']} | {r['falsos_positivos']} | {r['tasa']:.4f} | "
                 f"{r['cota_superior_95_unilateral']:.4f} | {r['p_binomial_menor_que_0.01']:.4g} |")
    L += ["", "## VE3 — condición sin verificación", "", "| Grupo | Escenario | n | Admitidos |", "|---|---|---:|---:|"]
    L += [f"| {r['grupo']} | {r['escenario']} | {r['n']} | {r['admitidos']} |" for r in res["ve3"]]
    L += ["", f"Invocaciones del verificador en C1: {res['invocaciones_verificador_en_C1']} (debe ser 0).", "",
          "## RQ2 — latencia de admisión (A0, ms)", "", "| Grupo | n | Media | p50 [IC95] | p95 [IC95] | p99 [IC95] |", "|---|---:|---:|---|---|---|"]
    for g, r in res["rq2"].items():
        c = lambda q: f"{r[q][0]:.1f} [{r[q][1]:.1f}, {r[q][2]:.1f}]"
        L.append(f"| {g} | {r['n']} | {r['media']:.1f} | {c('p50')} | {c('p95')} | {c('p99')} |")
    L += ["", "Sobrecosto frente a la línea base del mismo clúster (ms):", "", "| Condición | Δp50 [IC95] | Δp95 [IC95] | Δp99 [IC95] |", "|---|---|---|---|"]
    for cond, r in res["sobrecosto"].items():
        c = lambda q: f"{r[q][0]:.1f} [{r[q][1]:.1f}, {r[q][2]:.1f}]"
        L.append(f"| {cond} | {c('p50')} | {c('p95')} | {c('p99')} |")
    L += ["", "Histograma del API server (verificación cruzada): " + "; ".join(
        f"{k}: {v['proporcion_hasta_0.5s']} de {v['n_con_cubeta']} admisiones en la cubeta ≤ 0,5 s" for k, v in res["histograma"].items()), "",
          f"## RQ3 — comparación (α Bonferroni = {res['alfa_bonferroni']})", ""]
    for r in res["rq3"]:
        L.append(f"- **{r['contraste']}** ({r['prueba']}): p = {r['p']:.4g}, significativo: {r['significativo_bonferroni']}"
                 + (f", δ de Cliff = {r['delta_cliff']:.3f} [{r['ic95_delta'][0]:.3f}, {r['ic95_delta'][1]:.3f}]" if "delta_cliff" in r else "")
                 + (f", tabla {r['tabla']}" if "tabla" in r else ""))
    b = res["control_lineas_base"]
    if b:
        L += ["", f"Control de validez — {b['contraste']}: p = {b['p']:.4g}, δ de Cliff = {b['delta_cliff']:.3f} "
                  f"[{b['ic95_delta'][0]:.3f}, {b['ic95_delta'][1]:.3f}]"]
    open(os.path.join(salida, "informe.md"), "w", encoding="utf-8").write("\n".join(L) + "\n")


if __name__ == "__main__":
    main()

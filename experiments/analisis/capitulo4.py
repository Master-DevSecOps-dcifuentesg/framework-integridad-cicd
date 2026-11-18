#!/usr/bin/env python3
"""Figuras y estadísticas complementarias del capítulo 4 del documento.

Uso (dentro del contenedor fijado; ver experiments/analisis/capitulo4.sh):
    python3 capitulo4.py <corrida confirmatoria> <corrida réplica> <directorio de salida>

Complementa a analizar.py, que produce el análisis confirmatorio del plan de la sección 2.9:
  - detección y falsos positivos con su incertidumbre (figura 4-1);
  - distribución de la latencia de A0 frente al umbral de RNF1 (figura 4-2);
  - latencia por escenario, incluidos los rechazos (figura 4-3);
  - estabilidad temporal y réplica con el orden de clústeres invertido (figura 4-4);
  - cubetas del histograma por webhook, mutante y validante (descomposición del sobrecosto);
  - deriva (Spearman latencia–orden), efecto del orden entre corridas, diferencia de proporciones de
    Newcombe para la detección y plantillas distintas de mensajes de rechazo.
"""
import collections
import json
import os
import re
import sys

import numpy as np
from scipy import stats

sys.path.insert(0, os.path.dirname(__file__))
from analizar import cargar, grupo, ic_percentil, wilson  # noqa: E402

import matplotlib  # noqa: E402
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
from matplotlib.ticker import FuncFormatter  # noqa: E402

COLOR = {"C1@c2": "#9e9e9e", "C1@c3": "#616161", "C1": "#8d8d8d", "C2": "#1565C0", "C3": "#E08C00"}
NOMBRE = {"C1@c2": "C1 (clúster de C2)", "C1@c3": "C1 (clúster de C3)", "C1": "C1 · Sin verificación",
          "C2": "C2 · Kyverno", "C3": "C3 · Policy-Controller"}
ESCENARIO = {"A0": "A0 · Legítimo", "A1": "A1 · Reescritura", "A2": "A2 · Suplantación", "A3": "A3 · Adulteración"}


def numero(v, decimales=None):
    """Formato del documento: punto como separador de miles y coma decimal (1.285,2)."""
    t = f"{v:,.{decimales}f}" if decimales is not None else (f"{v:,.0f}" if abs(v) >= 1000 else f"{v:g}")
    return t.replace(",", "§").replace(".", ",").replace("§", ".")


coma = FuncFormatter(lambda v, _: numero(v))
plt.rcParams.update({"font.size": 9, "axes.spines.top": False, "axes.spines.right": False})


def analizables(directorio):
    regs, _ = cargar(directorio)
    return [r for r in regs if not r["warmup"] and not r["excluida"]]


def guardar(fig, salida, nombre):
    fig.tight_layout()
    fig.savefig(os.path.join(salida, nombre), dpi=220)
    plt.close(fig)


def fig_deteccion(d, salida):
    """Tasa de rechazo por grupo y escenario con IC95 % de Wilson; A0 representa los falsos positivos."""
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(7.6, 3.3), gridspec_kw={"width_ratios": [3, 1.25]})
    desp = {"C1": -0.22, "C2": 0.0, "C3": 0.22}
    for g in ("C1", "C2", "C3"):
        for i, esc in enumerate(("A1", "A2", "A3")):
            sel = [r for r in d if r["condicion"] == g and r["escenario"] == esc]
            k, n = sum(1 for r in sel if r["admitido"] == 0), len(sel)
            lo, hi = wilson(k, n, 1.96)
            ax1.errorbar(i + desp[g], k / n, yerr=[[max(0, k / n - lo)], [max(0, hi - k / n)]], fmt="o", color=COLOR[g],
                         capsize=3, label=NOMBRE[g] if i == 0 else None)
    ax1.axhline(0.95, color="#B71C1C", lw=0.8, ls="--")
    ax1.text(-0.42, 0.93, "95 %", color="#B71C1C", va="top", ha="left", fontsize=8)
    ax1.set_xticks(range(3), [ESCENARIO[e] for e in ("A1", "A2", "A3")])
    ax1.set_ylabel("Tasa de detección (rechazo)"); ax1.set_ylim(-0.05, 1.08); ax1.yaxis.set_major_formatter(coma)
    ax1.set_title("Ataques (n = 60 por celda)", fontsize=9); ax1.legend(fontsize=7.5, loc="center right")
    for j, g in enumerate(("C2", "C3")):
        sel = [r for r in d if r["condicion"] == g and r["escenario"] == "A0"]
        k, n = sum(1 for r in sel if r["admitido"] == 0), len(sel)
        hi = wilson(k, n, 1.6449)[1]
        ax2.errorbar(j, 100 * k / n, yerr=[[0], [max(0, 100 * (hi - k / n))]], fmt="o", color=COLOR[g], capsize=3)
    ax2.axhline(1, color="#B71C1C", lw=0.8, ls="--"); ax2.text(1.4, 1, "1 %", color="#B71C1C", va="bottom", ha="right", fontsize=8)
    ax2.set_xticks([0, 1], ["C2", "C3"]); ax2.set_xlim(-0.5, 1.5); ax2.set_ylim(-0.1, 1.5)
    ax2.set_ylabel("Falsos positivos (%)"); ax2.yaxis.set_major_formatter(coma)
    ax2.set_title("A0 legítimo (n = 300)", fontsize=9)
    guardar(fig, salida, "4-1-deteccion.png")


def fig_ecdf(d, salida):
    fig, ax = plt.subplots(figsize=(7.6, 3.8))
    estilo = {"C1@c2": "--", "C1@c3": ":", "C2": "-", "C3": "-"}
    for g in ("C1@c2", "C1@c3", "C2", "C3"):
        x = np.sort([r["latencia_ms"] for r in d if grupo(r) == g and r["escenario"] == "A0"])
        ax.step(x, np.arange(1, len(x) + 1) / len(x), where="post", color=COLOR[g], ls=estilo[g], lw=1.4,
                label=f"{NOMBRE[g]}: p95 = {numero(np.percentile(x, 95), 0)} ms")
    ax.axvline(500, color="#B71C1C", lw=0.9, ls="--"); ax.text(520, 0.04, "umbral RNF1\np95 < 500 ms", color="#B71C1C", fontsize=8)
    ax.axhline(0.95, color="#555", lw=0.6, alpha=0.6); ax.text(9, 0.955, "p95", fontsize=7.5, color="#555", va="bottom")
    ax.set_xscale("log"); ax.xaxis.set_major_formatter(coma); ax.yaxis.set_major_formatter(coma)
    ax.set_xlabel("Latencia de admisión (ms, escala logarítmica)"); ax.set_ylabel("Proporción acumulada")
    ax.grid(alpha=0.25, which="both"); ax.legend(fontsize=8, loc="center left", bbox_to_anchor=(0.0, 0.62))
    guardar(fig, salida, "4-2-latencia-ecdf.png")


def fig_escenarios(d, salida):
    fig, ax = plt.subplots(figsize=(7.6, 3.7))
    grupos = ("C1", "C2", "C3"); ancho = 0.26
    for j, g in enumerate(grupos):
        datos = [[r["latencia_ms"] for r in d if r["condicion"] == g and r["escenario"] == e] for e in ESCENARIO]
        pos = [i + (j - 1) * ancho for i in range(4)]
        b = ax.boxplot(datos, positions=pos, widths=ancho * 0.85, patch_artist=True, showfliers=True,
                       flierprops={"marker": ".", "markersize": 2, "alpha": 0.5, "markeredgecolor": COLOR[g]},
                       medianprops={"color": "black", "lw": 1})
        for caja in b["boxes"]:
            caja.set_facecolor(COLOR[g]); caja.set_alpha(0.75)
        ax.plot([], [], "s", color=COLOR[g], label=NOMBRE[g])
    ax.axhline(500, color="#B71C1C", lw=0.8, ls="--")
    ax.set_yscale("log"); ax.yaxis.set_major_formatter(coma); ax.set_xticks(range(4), list(ESCENARIO.values()))
    ax.set_ylabel("Latencia de admisión (ms, escala log.)"); ax.grid(alpha=0.25, axis="y", which="both")
    ax.legend(fontsize=8, loc="upper center", ncol=3, bbox_to_anchor=(0.5, 1.12), frameon=False)
    guardar(fig, salida, "4-3-latencia-escenarios.png")


def fig_estabilidad(d1, d2, salida):
    fig, axes = plt.subplots(1, 2, figsize=(7.6, 3.3), sharey=False)
    for ax, g in zip(axes, ("C2", "C3")):
        for d, nombre, c in ((d1, "corrida 1 (C2 primero)", COLOR[g]), (d2, "corrida 2 (C3 primero)", "#2E7D32")):
            sel = sorted((r["orden"], r["latencia_ms"]) for r in d if r["condicion"] == g and r["escenario"] == "A0")
            o, l = np.array(sel).T
            ax.plot(o, l, ".", ms=2.5, alpha=0.45, color=c)
            k = 25
            ax.plot(o[k - 1:], np.convolve(l, np.ones(k) / k, mode="valid"), color=c, lw=1.3, label=nombre)
        ax.set_title(NOMBRE[g] + " · A0", fontsize=9); ax.set_xlabel("Orden de ejecución en el clúster")
        ax.yaxis.set_major_formatter(coma); ax.grid(alpha=0.25)
    axes[0].set_ylabel("Latencia de admisión (ms)")
    for ax in axes:
        ax.legend(fontsize=7.5, loc="upper right")
    axes[1].axhline(500, color="#B71C1C", lw=0.8, ls="--")
    guardar(fig, salida, "4-4-estabilidad-replica.png")


def resumen_escenarios(d):
    res = {}
    for g in ("C1@c2", "C1@c3", "C2", "C3"):
        for e in ESCENARIO:
            x = [r["latencia_ms"] for r in d if grupo(r) == g and r["escenario"] == e]
            res[f"{g} {e}"] = {"n": len(x), "p50": float(np.percentile(x, 50)), "p95": float(np.percentile(x, 95)),
                               "max": float(max(x))}
    return res


def cubetas_webhook(d):
    """Distribución de la cota superior de cubeta por webhook de verificación, condición y escenario."""
    res = {}
    for g in ("C2", "C3"):
        for e in ESCENARIO:
            c = collections.Counter()
            for r in d:
                if r["condicion"] == g and r["escenario"] == e:
                    for k, v in r["webhooks"].items():
                        nombre = k.split("/", 1)[-1]
                        if nombre.startswith("ivpol.") or nombre == "policy.sigstore.dev":
                            fase = "mutante" if k.startswith("admit/") else "validante"
                            c[f"{fase} ≤ {v}"] += 1
            res[f"{g} {e}"] = dict(sorted(c.items()))
    return res


def deriva(d):
    res = {}
    for g in ("C1@c2", "C1@c3", "C2", "C3"):
        sel = sorted((r["orden"], r["latencia_ms"]) for r in d if grupo(r) == g and r["escenario"] == "A0")
        o, l = np.array(sel).T
        rho = stats.spearmanr(o, l)
        mitad = len(l) // 2
        res[g] = {"spearman_rho": float(rho.statistic), "p": float(rho.pvalue),
                  "mediana_primera_mitad": float(np.median(l[:mitad])), "mediana_segunda_mitad": float(np.median(l[mitad:]))}
    return res


def replica(d1, d2):
    res = {}
    for g in ("C1@c2", "C1@c3", "C2", "C3"):
        x1 = [r["latencia_ms"] for r in d1 if grupo(r) == g and r["escenario"] == "A0"]
        x2 = [r["latencia_ms"] for r in d2 if grupo(r) == g and r["escenario"] == "A0"]
        mw = stats.mannwhitneyu(x1, x2, alternative="two-sided")
        res[g] = {"p50": [ic_percentil(x1, 50), ic_percentil(x2, 50)], "p95": [ic_percentil(x1, 95), ic_percentil(x2, 95)],
                  "mw_p": float(mw.pvalue), "delta_cliff": float(2 * mw.statistic / (len(x1) * len(x2)) - 1),
                  "dif_medianas_ms": float(np.median(x2) - np.median(x1))}
    # detección combinada de ambas corridas (complementaria; el análisis confirmatorio es la corrida 1)
    comb = {}
    for g in ("C2", "C3"):
        for e in ("A1", "A2", "A3"):
            sel = [r for r in d1 + d2 if r["condicion"] == g and r["escenario"] == e]
            k, n = sum(1 for r in sel if r["admitido"] == 0), len(sel)
            comb[f"{g} {e}"] = {"n": n, "detectados": k, "cota_inferior_95": wilson(k, n, 1.6449)[0],
                                "p_binomial_mayor_que_0.95": float(stats.binomtest(k, n, 0.95, alternative="greater").pvalue)}
        sel = [r for r in d1 + d2 if r["condicion"] == g and r["escenario"] == "A0"]
        k, n = sum(1 for r in sel if r["admitido"] == 0), len(sel)
        comb[f"{g} A0 falsos positivos"] = {"n": n, "fp": k, "cota_superior_95": wilson(k, n, 1.6449)[1]}
    res["combinada"] = comb
    return res


def newcombe(d):
    """Diferencia de proporciones de detección C2 − C3 con el intervalo híbrido de Newcombe (método 10)."""
    res = {}
    for e in ("A1", "A2", "A3"):
        p, ic = [], []
        for g in ("C2", "C3"):
            sel = [r for r in d if r["condicion"] == g and r["escenario"] == e]
            k, n = sum(1 for r in sel if r["admitido"] == 0), len(sel)
            p.append(k / n); ic.append(wilson(k, n, 1.96))
        dif = p[0] - p[1]
        lo = dif - np.hypot(p[0] - ic[0][0], ic[1][1] - p[1])
        hi = dif + np.hypot(ic[0][1] - p[0], p[1] - ic[1][0])
        res[e] = {"diferencia": dif, "ic95": [float(lo), float(hi)]}
    return res


def mensajes(d):
    """Plantillas distintas de mensaje de rechazo por condición y escenario (resúmenes y nombres normalizados)."""
    res = {}
    for g in ("C2", "C3"):
        for e in ("A1", "A2", "A3"):
            c = collections.Counter()
            for r in d:
                if r["condicion"] == g and r["escenario"] == e and r["motivo_rechazo"]:
                    m = r["motivo_rechazo"]
                    m = re.sub(r"sha256:[0-9a-f]{64}", "sha256:…", m)
                    m = re.sub(r"\b[0-9a-f]{64}\b", "…", m)
                    m = re.sub(r'"[a-z0-9]+-a[0-3]-\d{4}-[0-9a-f]{6}"', '"<pod>"', m)
                    m = re.sub(r":(a3m?|a1|intruso)\b", ":<etiqueta>", m)
                    c[m] += 1
            res[f"{g} {e}"] = {"plantillas": len(c), "ejemplo": c.most_common(1)[0][0][:600]}
    return res


def main():
    c1, c2, salida = sys.argv[1:4]
    os.makedirs(salida, exist_ok=True)
    d1, d2 = analizables(c1), analizables(c2)
    fig_deteccion(d1, salida)
    fig_ecdf(d1, salida)
    fig_escenarios(d1, salida)
    fig_estabilidad(d1, d2, salida)
    mutado = {g: sum(1 for r in d1 if r["condicion"] == g and r["escenario"] == "A0" and "@sha256:" in (r["imagen_admitida"] or ""))
              for g in ("C2", "C3")}
    variantes_a3 = {g: dict(collections.Counter(f"{r['variante']} admitido={r['admitido']}"
                                                for r in d1 if r["condicion"] == g and r["escenario"] == "A3"))
                    for g in ("C1", "C2", "C3")}
    res = {"escenarios": resumen_escenarios(d1), "cubetas_webhook": cubetas_webhook(d1),
           "deriva_corrida1": deriva(d1), "deriva_corrida2": deriva(d2), "replica": replica(d1, d2),
           "newcombe": newcombe(d1), "mensajes": mensajes(d1), "a0_mutado_al_resumen": mutado,
           "variantes_a3": variantes_a3}
    json.dump(res, open(os.path.join(salida, "capitulo4.json"), "w"), indent=2, ensure_ascii=False)
    print(json.dumps(res, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    main()

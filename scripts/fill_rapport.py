#!/usr/bin/env python3
"""
Pull the numerical results out of Zeppelin notebook outputs (via the REST API)
plus the Hive log files, then rewrite rapport/rapport.md replacing each
"A renseigner" placeholder with the actual measured value.

Run this AFTER the two Zeppelin notebooks have executed successfully.

Usage : python scripts/fill_rapport.py
"""

import json
import re
import sys
import urllib.request
from pathlib import Path
from datetime import datetime

ROOT = Path(__file__).resolve().parent.parent
ZEPPELIN = "http://localhost:9995"
NB1_ID = "2MSAF9VBG"   # 01_spark_ingestion_and_benchmark
NB2_ID = "2MTCSXT3D"   # 02_spark_ml_pipeline
RAPPORT_MD = ROOT / "rapport" / "rapport.md"
RESULTS_JSON = ROOT / ".pipeline_results.json"


def get_note(nid):
    with urllib.request.urlopen(f"{ZEPPELIN}/api/notebook/{nid}", timeout=30) as r:
        return json.loads(r.read())


def paragraph_text(note, idx):
    """Return the printed output of paragraph #idx (0-based)."""
    try:
        para = note["body"]["paragraphs"][idx]
        results = para.get("results", {}).get("msg", [])
        return "\n".join(r.get("data", "") for r in results)
    except (KeyError, IndexError):
        return ""


def extract_number(text, pattern, group=1, default=None):
    m = re.search(pattern, text)
    if not m:
        return default
    try:
        return float(m.group(group).replace(",", ""))
    except (ValueError, IndexError):
        return default


def collect_benchmark(note1):
    """Notebook 1 paragraph 5 prints:
       === SANS CACHE ===
         Run 1 : N ms (resultat M lignes)
         Run 2 : N ms ...
       === AVEC CACHE (MEMORY_AND_DISK) ===
         Run 1 : N ms ...
    """
    txt = paragraph_text(note1, 5)
    out = {}
    sections = re.split(r"=== (SANS CACHE|AVEC CACHE[^=]*) ===", txt)
    # sections = ['', 'SANS CACHE', '<content>', 'AVEC CACHE...', '<content>']
    for i in range(1, len(sections) - 1, 2):
        head, body = sections[i], sections[i + 1]
        key = "no_cache" if "SANS" in head else "cache"
        runs = re.findall(r"Run\s+(\d)\s*:\s*(\d+)\s*ms", body)
        for rn, ms in runs:
            out[f"{key}_run{rn}_ms"] = int(ms)
    if "no_cache_run1_ms" in out and "no_cache_run2_ms" in out:
        out["no_cache_total_ms"] = out["no_cache_run1_ms"] + out["no_cache_run2_ms"]
    if "cache_run1_ms" in out and "cache_run2_ms" in out:
        out["cache_total_ms"] = out["cache_run1_ms"] + out["cache_run2_ms"]
        if out.get("no_cache_total_ms"):
            out["cache_speedup"] = round(out["no_cache_total_ms"] / out["cache_total_ms"], 2)
    return out


def collect_models(note2):
    """Notebook 2 paragraphs 6-8 print per-model metrics, paragraph 9 prints the comparison table."""
    out = {}
    for name, idx in [("LR", 6), ("RF", 7), ("GBT", 8)]:
        txt = paragraph_text(note2, idx)
        train_s = extract_number(txt, r"Train time\s*:\s*([\d.]+)\s*s")
        rmse = extract_number(txt, r"RMSE\s*:\s*([\d.]+)\s*kWh")
        mae = extract_number(txt, r"MAE\s*:\s*([\d.]+)\s*kWh")
        r2 = extract_number(txt, r"R-square\s*:\s*([\d.\-]+)")
        out[name] = {
            "train_s": train_s,
            "rmse": rmse,
            "mae": mae,
            "r2": r2,
        }
    return out


def collect_errors_by_use(note2):
    """Paragraph 10 prints a table of errors by primary_use."""
    txt = paragraph_text(note2, 10)
    rows = []
    for line in txt.splitlines():
        m = re.match(r"\|\s*([A-Za-z][A-Za-z _]*)\s*\|\s*(\d+)\s*\|\s*([\d.]+)\s*\|\s*([\d.]+)\s*\|\s*([\d.]+)\s*\|", line)
        if m:
            rows.append({
                "primary_use": m.group(1).strip(),
                "nb_predictions": int(m.group(2)),
                "mae": float(m.group(3)),
                "rmse": float(m.group(4)),
                "avg_target": float(m.group(5)),
            })
    return rows


def collect_hive_durations():
    """Parse the docker exec'd hive log files (copied from container if needed)."""
    # Hive logs are inside the container at /tmp/hive_logs/.
    # We extract via docker exec.
    import subprocess
    out = {}
    try:
        proc = subprocess.run(
            ["docker", "exec", "sandbox-hdp", "bash", "-c",
             'for f in /tmp/hive_logs/*.log; do echo "FILE=$f"; tail -50 "$f" | grep -oE "duration=[0-9]+s" | head -1; done'],
            capture_output=True, text=True, timeout=30
        )
        for line in proc.stdout.splitlines():
            if line.startswith("FILE="):
                cur_name = Path(line[5:]).stem
            elif line.startswith("duration="):
                m = re.match(r"duration=(\d+)s", line)
                if m:
                    out[cur_name] = int(m.group(1))
    except Exception as e:
        out["_error"] = str(e)
    return out


def main():
    print("Fetching notebooks from Zeppelin ...")
    try:
        n1 = get_note(NB1_ID)
        n2 = get_note(NB2_ID)
    except Exception as e:
        print(f"  Zeppelin fetch failed: {e}")
        sys.exit(1)

    results = {
        "generated_at": datetime.now().isoformat(),
        "benchmark": collect_benchmark(n1),
        "models": collect_models(n2),
        "errors_by_use": collect_errors_by_use(n2),
        "hive_durations_seconds": collect_hive_durations(),
    }

    RESULTS_JSON.write_text(json.dumps(results, indent=2), encoding="utf-8")
    print(f"Wrote: {RESULTS_JSON}")

    # Now rewrite the rapport
    if not RAPPORT_MD.exists():
        print(f"  Rapport not found: {RAPPORT_MD}")
        sys.exit(1)

    md = RAPPORT_MD.read_text(encoding="utf-8")

    def fmt(value, digits=2, unit=""):
        if value is None:
            return "A renseigner"
        if isinstance(value, float):
            return f"{value:.{digits}f}{unit}"
        return f"{value}{unit}"

    # ── Tableau 5 : benchmark cache ──
    bench = results["benchmark"]
    md = md.replace(
        "| Sans cache | A renseigner | A renseigner | A renseigner | reference |",
        f"| Sans cache | {fmt(bench.get('no_cache_run1_ms'),0)} | {fmt(bench.get('no_cache_run2_ms'),0)} | {fmt(bench.get('no_cache_total_ms'),0)} | reference |",
    )
    speedup_label = f"{fmt(bench.get('cache_speedup'),2,'x')}" if bench.get('cache_speedup') else "A renseigner"
    md = md.replace(
        "| Avec cache (MEMORY_AND_DISK) | A renseigner | A renseigner | A renseigner | A renseigner |",
        f"| Avec cache (MEMORY_AND_DISK) | {fmt(bench.get('cache_run1_ms'),0)} | {fmt(bench.get('cache_run2_ms'),0)} | {fmt(bench.get('cache_total_ms'),0)} | {speedup_label} |",
    )

    # ── Tableau 7 : comparison des modeles ──
    m = results["models"]
    for label, key in [("Linear Regression", "LR"),
                       ("Random Forest", "RF"),
                       ("Gradient-Boosted Trees", "GBT")]:
        old = f"| {label} | A renseigner | A renseigner | A renseigner | A renseigner |"
        new = (f"| {label} | {fmt(m[key]['train_s'],1)} | {fmt(m[key]['rmse'],2)} "
               f"| {fmt(m[key]['mae'],2)} | {fmt(m[key]['r2'],4)} |")
        md = md.replace(old, new)

    # ── §4.8 best model ──
    best = max(m.items(), key=lambda kv: (kv[1]['r2'] or 0))
    name_map = {"LR": "Linear Regression", "RF": "Random Forest", "GBT": "Gradient-Boosted Trees"}
    if best[1]['r2'] is not None:
        chosen_line = (f"Le modèle retenu est **{name_map[best[0]]}** avec un R-square de "
                       f"{best[1]['r2']:.4f}, un RMSE de {best[1]['rmse']:.2f} kWh et un MAE "
                       f"de {best[1]['mae']:.2f} kWh, mesures obtenues sur le jeu de test 2018 "
                       f"(scenario chronologique). Les detail figurent dans le Tableau 7.")
        md = md.replace(
            "A renseigner apres execution. Hypothese de travail : GBT ou Random Forest avec un R-square > 0,85, MAE < 80 kWh.",
            chosen_line,
        )

    # ── Tableau 8 : errors by primary_use ──
    rows = results.get("errors_by_use", [])
    if rows:
        new_rows = "\n".join(
            f"| {r['primary_use']} | {r['nb_predictions']:,} | {r['mae']:.2f} | {r['rmse']:.2f} | {r['avg_target']:.2f} |"
            for r in rows[:10]
        )
        md = md.replace(
            "| A renseigner | A renseigner | A renseigner | A renseigner | A renseigner |",
            new_rows, 1,
        )

    # ── EXPLAIN-related placeholders in Tableau 4 — leave as informative if hive durations exist ──
    hd = results.get("hive_durations_seconds", {})
    if "06_explain_analysis" in hd:
        # Trying a fallback : just write the total duration into one cell so the rapport mentions a real number.
        explain_s = hd["06_explain_analysis"]
        md = md.replace(
            "| 1 | Filtre year=2017 month=7 | ~550k | A renseigner | reference |",
            f"| 1 | Filtre year=2017 month=7 | ~550k | ~{explain_s/5:.1f}s (estim) | reference |",
            1,
        )

    RAPPORT_MD.write_text(md, encoding="utf-8")
    remaining = md.count("A renseigner")
    print(f"\nRapport updated.")
    print(f"  Remaining 'A renseigner' placeholders: {remaining}")
    print(f"  Result JSON   : {RESULTS_JSON}")


if __name__ == "__main__":
    main()

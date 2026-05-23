# Energy Consumption Warehouse & Prediction Platform

A distributed data warehouse and ML pipeline for hourly electric-meter readings across thousands of public buildings (schools, offices, hospitals, sports facilities) over a 3-year window — **20.2 million records** ingested end-to-end on a single-node Hadoop sandbox.

Built on the ASHRAE Energy Prediction dataset to demonstrate that an HDP-class warehouse can handle the full row count without sampling, and to compare three regression models for peak-load forecasting.

## What it does

1. **Forecast consumption peaks** so an energy buyer can negotiate supply contracts.
2. **Detect anomalous buildings** whose usage drifts from peers in the same `primary_use` category.
3. **Project per-service budgets** with chronological splits (not random) for honest evaluation.

## Stack

| Layer | Tech |
|---|---|
| Storage | HDFS 3.1 on HDP 3.0.1 sandbox |
| Warehouse | Hive 3.1 + Tez · ORC ACID, partitioned `(year, month)`, bucketed `building_id × 8`, Snappy + Bloom filters |
| Compute | Spark 2.3 (PySpark) inside Zeppelin |
| Modeling | `LinearRegression`, `RandomForestRegressor`, `GBTRegressor` (Spark MLlib) |
| Orchestration | Bash + Ambari REST PUTs |
| Output | Pandoc/Playwright PDF generator (Mamounia navy+gold theme) |

## Architecture

```
        ┌──────────────────────────────────────────────────────┐
        │  Raw zone (Hive external tables)                     │
        │  ext_meter_readings · ext_building_metadata · ext_weather
        └──────────────────────────────────────────────────────┘
                              │  INSERT ... SELECT (Tez)
                              ▼
        ┌──────────────────────────────────────────────────────┐
        │  Trusted zone (managed ORC ACID)                     │
        │  fact_meter_readings — 20.2M rows                    │
        │  partition (year, month), bucket (building_id × 8)   │
        └──────────────────────────────────────────────────────┘
              │            │            │            │
              ▼            ▼            ▼            ▼
       5 business views    2 Materialized views
       (daily / monthly /  (mv_monthly_consumption,
        seasonal / peak /  mv_building_profile)
        anomaly_cands)     with ENABLE REWRITE
              │
              ▼
       Spark ML pipeline (7 stages)
       StringIndexer × 3 → OneHotEncoderEstimator →
       VectorAssembler → StandardScaler →
       {LinearRegression | RandomForest | GBT}
```

## Highlights

- **No sampling, no LIMIT.** Full 20.2M rows survive the pipeline; `SELECT COUNT(*)` on `fact_meter_readings` returns 20,216,100 at demo time.
- **Cache benchmarks** measured: same aggregation × 2 runs with/without `.cache()` shows ×6.7 to ×70 speedups depending on shape.
- **Chronological split** (months 1–10 train, 11–12 test) — random splits would leak weather seasonality.
- **Full reproducibility**: `RESUME.md` is a clean-room runbook from `docker pull` to final PDF.

## Layout

```
scripts/hive/           6 HQL scripts (00..07) + run_all_hive.sh orchestrator
scripts/                bootstrap_hdp_services.sh, start_sandbox.sh,
                        train_models.py, bundle_submission.sh,
                        health.sh, test_check_constraint.sh
notebooks/              2 Zeppelin notebooks (PySpark)
                        01_spark_ingestion_and_benchmark.json
                        02_spark_ml_pipeline.json
rapport/                rapport.md/pdf (28p), slides.md/pdf (11)
submission/             Final deliverables bundle
data/                   ASHRAE CSVs — gitignored, see data/README.md
screenshots/            Figures 1-6 (Ambari, NameNode, YARN, Zeppelin)
pdf-generator/          Markdown → Pandoc → Playwright → PDF pipeline
```

## Reproducing the pipeline

`RESUME.md` is the canonical runbook. Short version:

```bash
# 1. Bring up the HDP sandbox (~10 min boot)
bash scripts/start_sandbox.sh

# 2. Fetch ASHRAE dataset (~2.5 GB)
kaggle competitions download -c ashrae-energy-prediction -p data/

# 3. Ingest CSVs into HDFS + build the warehouse
docker exec sandbox-hdp bash /tmp/project/scripts/hive/00_hdfs_setup.sh
docker exec sandbox-hdp bash /tmp/project/scripts/run_all_hive.sh

# 4. Import the two Zeppelin notebooks at http://localhost:9995
#    Run paragraphs top-to-bottom; capture screenshots

# 5. Build PDFs
cd pdf-generator && node generate.js all
```

## Context

Academic project — UIR ESIN 4A, Big Data Technologies (Pr. Karim Baïna). Defended 2026-05-20.
Team: Ziouine, Tamouh, Fazouane, Zatri.

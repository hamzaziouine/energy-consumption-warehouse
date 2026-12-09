# Energy Consumption Warehouse & Prediction Platform

A distributed data warehouse and ML pipeline for hourly electric-meter readings across 1,449 public buildings (schools, offices, hospitals, sports facilities) over 2016 (the labelled year) — **20.2 million records** ingested end-to-end on a single-node Hadoop sandbox.

Built on the ASHRAE Energy Prediction dataset to demonstrate that an HDP-class warehouse can handle the full row count without sampling, and to compare three regression baselines for hourly consumption.

## What it does

1. **Compare three regression baselines for hourly consumption** (Linear Regression, Random Forest, GBT in Spark MLlib).
2. **Per-building-type error analysis** (MAE and RMSE by `primary_use`).
3. **Chronological split, not random**: train on January to October 2016, test on November and December.

## Stack

| Layer | Tech |
|---|---|
| Storage | HDFS 3.1 on HDP 3.0.1 sandbox |
| Warehouse | Hive 3.1 + Tez · ORC ACID, partitioned `(year, month)`, bucketed `building_id × 8`, Snappy + Bloom filters |
| Compute | Spark 2.3 (PySpark) inside Zeppelin |
| Modeling | `LinearRegression`, `RandomForestRegressor`, `GBTRegressor` (Spark MLlib) |
| Orchestration | Bash + Ambari REST PUTs |
| Output | Pandoc/Playwright PDF generator |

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

- **Full data in Hive.** All 20.2M rows are loaded into the fact table (per the report). **ML on a 5 % sample**, split by time: 835,017 train rows (Jan-Oct), 169,789 test rows (Nov-Dec).
- **Measured:** `.cache()` gives 1.70x on the benchmark aggregation. Hive timings (about 70x with materialized-view rewrite, about 7x with vectorized ORC) are indicative single-run figures.
- **Chronological split** (months 1–10 train, 11–12 test) — random splits would leak weather seasonality.
- **Reproducible run order**: see [How to run](#how-to-run) below.

## Results

Test set (Nov-Dec 2016, 5 % sample), from [`.pipeline_results.json`](.pipeline_results.json):

| Model | R2 | RMSE | MAE |
|---|---:|---:|---:|
| GBT | 0.139 | 2,487.55 | 381.60 |
| Random Forest | 0.059 | 2,600.26 | 394.76 |
| Linear Regression | 0.036 | 2,631.75 | 447.83 |

R2 is low: no lag features and a 5 % sample on one 8 GB node.

## Layout

```
scripts/hive/           7 HQL scripts (01..07) + HDFS setup script + run_all_hive.sh orchestrator
scripts/                bootstrap_hdp_services.sh, start_sandbox.sh,
                        train_models.py, bundle_submission.sh,
                        health.sh, test_check_constraint.sh
notebooks/              2 Zeppelin notebooks (PySpark)
                        01_spark_ingestion_and_benchmark.json
                        02_spark_ml_pipeline.json
rapport/                rapport.md, slides.md (French)
data/                   ASHRAE CSVs — gitignored, see data/README.md
screenshots/            Figures 1-7 (Ambari, NameNode, YARN, Zeppelin)
pdf-generator/          Markdown → Pandoc → Playwright → PDF pipeline
```

## How to run

1. `docker pull hortonworks/sandbox-hdp:3.0.1` and `docker pull hortonworks/sandbox-proxy:1.0`.
2. Download the ASHRAE CSVs into `data/` (see [`data/README.md`](data/README.md)).
3. `bash scripts/start_sandbox.sh` (first boot only; it recreates the container). To restart an existing sandbox: `docker start sandbox-hdp sandbox-proxy`, then `scripts/bootstrap_hdp_services.sh`.
4. `docker cp` the project into the container (`/tmp/project/`).
5. `scripts/hive/00_hdfs_setup.sh`: load the CSVs into HDFS.
6. `scripts/run_all_hive.sh`: runs `scripts/hive/01..07` in order.
7. In Zeppelin (`http://localhost:9995`), import and run `notebooks/01_spark_ingestion_and_benchmark.json`, then `notebooks/02_spark_ml_pipeline.json`.
8. Optional PDFs: `cd pdf-generator && node generate.js all`.

## Context

Academic project — UIR ESIN 4A, Big Data Technologies. Defended 2026-05-20.
Team: Ziouine, Tamouh, Fazouane, Zatri.

Code is MIT licensed. Reports and slides remain the team's.

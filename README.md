# S8 Big Data — Plateforme Énergie Bâtiments Publics

**UIR ESIN 4A — Big Data Technologies** (Pr. Karim Baïna)

Defended **2026-05-20** · Final demo: `SELECT COUNT(*) FROM energy_warehouse.fact_meter_readings` → **20,216,100** rows.

## Stack
- HDP 3.0.1 sandbox (Hortonworks Docker)
- Hive 3.1.0 + Tez
- Spark 2.3.2 (PySpark)
- Zeppelin 0.8.0
- Dataset: ASHRAE Energy Prediction (Kaggle, ~648 MB)

## Business problem
Direction de la Transition Énergétique gérant milliers de bâtiments publics. 3 objectifs:
1. Prédire pics de consommation → négocier contrats fourniture énergie
2. Détecter dérives anormales (bâtiments hors-norme)
3. Optimiser budgets par service gestionnaire via prévisions fiables

## Architecture
- **Raw zone**: 3 tables externes CSV (meter_readings, building_metadata, weather)
- **Trusted zone**: `fact_meter_readings` ORC ACID, partitionnée `(year, month)`, bucketed `building_id × 8`, Snappy + Bloom filters
- **5 vues métier**: vw_daily, vw_monthly_sqft, vw_seasonal, vw_peak_days, vw_anomaly_candidates
- **2 MVs** avec `ENABLE REWRITE` + REBUILD manuel
- **ML pipeline (7 stages)**: StringIndexer × 3 → OneHotEncoderEstimator → VectorAssembler → StandardScaler → {LinearRegression | RandomForest | GBTRegressor}
- **Split**: chronologique (mois 1-10 train, 11-12 test) — pas random

## Team
- Ziouine Hamza
- Tamouh Omar
- Fazouane Oualid
- Zatri Abderahmane

## Layout
```
scripts/hive/       6 HQL scripts (00..07) + run_all_hive.sh
scripts/            bootstrap_hdp_services.sh, start_sandbox.sh, train_models.py, bundle_submission.sh
notebooks/          2 Zeppelin JSON notebooks (PySpark)
rapport/            rapport.md/pdf (28p), slides.md/pdf (11), cheat_sheet (team-only)
submission/         Final PDFs + code.zip submitted via Google Form
data/               ASHRAE CSVs — gitignored, see data/README.md to fetch
screenshots/        Figures 1-6 embedded in rapport (Ambari, NameNode, YARN, Zeppelin runs)
pdf-generator/      Mamounia-styled Pandoc/Playwright PDF builder
```

## How to reproduce
See `RESUME.md` for the full recovery runbook (Docker, HDP boot, HDFS ingest, Hive scripts, Zeppelin notebooks).

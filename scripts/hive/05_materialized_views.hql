-- =============================================================================
-- SCRIPT 05 : VUES MATERIALISEES + MECANISME REBUILD
-- =============================================================================
-- Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
-- Description : Cree deux vues MATERIALISEES (introduites en Hive 3.0) pour
--               pre-calculer les agregations les plus couteuses et accelerer
--               les tableaux de bord operationnels. Le mecanisme REBUILD est
--               documente avec exemple manuel et job de scheduler.
--
--   Difference Vue Materialisee vs Vue classique :
--     - Vue classique : virtuelle, recalculee a chaque requete
--     - MV : materialisee sur disque (Parquet), recalculee uniquement lors
--            d'un REBUILD explicite, lecture instantanee
--     - Avantage : reduit le temps de requete de minutes a secondes
--     - Inconvenient : donnees potentiellement obsoletes entre 2 REBUILD
--
--   Pre-requis Hive 3.0 pour les MVs :
--     - hive.support.concurrency = true
--     - hive.txn.manager         = org.apache.hadoop.hive.ql.lockmgr.DbTxnManager
--     - hive.compactor.initiator.on = true
--     - Table source en mode transactionnel (deja le cas pour fact_meter_readings)
--
-- Ordre : Apres 04_business_views.hql
-- =============================================================================

USE energy_warehouse;

-- Activation explicite des prerequis pour les MVs
-- Hive 3.1 : la plupart de ces parametres sont restreints a runtime (security whitelist).
-- Ils sont actives par defaut sur HDP 3.0.1 ou configures cluster-wide via Ambari.
-- Les SET commentes ci-dessous sont conserves pour documenter l'intention :
-- SET hive.support.concurrency       = true;
-- SET hive.enforce.bucketing         = true;   -- always-on en Hive 3
SET hive.exec.dynamic.partition.mode = nonstrict;
-- SET hive.txn.manager               = org.apache.hadoop.hive.ql.lockmgr.DbTxnManager;
-- SET hive.compactor.initiator.on    = true;
-- SET hive.compactor.worker.threads  = 1;
-- Active la reecriture automatique des requetes par les MVs (query rewrite)
-- SET hive.materializedview.rewriting = true;

-- =============================================================================
-- MV 1 : mv_monthly_consumption
-- Pre-agrege la consommation totale par (site, primary_use, year, month, meter).
-- Cardinalite : ~16 sites x 16 usages x 36 mois x 4 meters = ~37k lignes max,
-- au lieu de 20M lignes scannees a chaque requete tableau de bord.
-- =============================================================================

DROP MATERIALIZED VIEW IF EXISTS mv_monthly_consumption;

CREATE MATERIALIZED VIEW mv_monthly_consumption
DISABLE REWRITE          -- Activable manuellement plus tard avec ALTER ... ENABLE REWRITE
STORED AS ORC
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY',
    'creator'             = 'Ziouine-Tamouh-Fazouane-Zatri',
    'refresh_strategy'    = 'manual REBUILD nightly'
)
AS
SELECT
    site_id,
    primary_use,
    year,
    month,
    meter,
    COUNT(*)                       AS nb_readings,
    SUM(meter_reading)             AS total_kwh,
    AVG(meter_reading)             AS avg_kwh,
    MIN(meter_reading)             AS min_kwh,
    MAX(meter_reading)             AS max_kwh,
    STDDEV(meter_reading)          AS stddev_kwh,
    COUNT(DISTINCT building_id)    AS nb_distinct_buildings
FROM   fact_meter_readings
WHERE  meter_reading IS NOT NULL
  AND  meter_reading >= 0
GROUP  BY site_id, primary_use, year, month, meter;

-- Activation du query rewrite sur cette MV apres creation
ALTER MATERIALIZED VIEW mv_monthly_consumption ENABLE REWRITE;

-- =============================================================================
-- MV 2 : mv_building_profile
-- Profil mensuel par batiment + jointure avec metadonnees enrichies.
-- Sert de base aux dashboards individuels par batiment.
-- =============================================================================

DROP MATERIALIZED VIEW IF EXISTS mv_building_profile;

CREATE MATERIALIZED VIEW mv_building_profile
DISABLE REWRITE
STORED AS ORC
TBLPROPERTIES (
    'orc.compress' = 'SNAPPY',
    'creator'             = 'Ziouine-Tamouh-Fazouane-Zatri',
    'refresh_strategy'    = 'manual REBUILD weekly'
)
AS
SELECT
    f.building_id,
    f.primary_use,
    f.site_id,
    f.square_feet,
    f.year_built,
    f.year,
    f.month,
    SUM(f.meter_reading)                                       AS monthly_kwh,
    AVG(f.meter_reading)                                       AS avg_hourly_kwh,
    MAX(f.meter_reading)                                       AS peak_hourly_kwh,
    ROUND(SUM(f.meter_reading) / NULLIF(f.square_feet, 0), 4)  AS kwh_per_sqft,
    AVG(f.air_temperature)                                     AS avg_temp,
    AVG(f.wind_speed)                                          AS avg_wind
FROM   fact_meter_readings f
WHERE  f.meter         = 0          -- Electricite uniquement (cas d'usage principal)
  AND  f.meter_reading IS NOT NULL
  AND  f.meter_reading >= 0
  AND  f.square_feet   IS NOT NULL
GROUP  BY f.building_id, f.primary_use, f.site_id, f.square_feet, f.year_built,
          f.year, f.month;

ALTER MATERIALIZED VIEW mv_building_profile ENABLE REWRITE;

-- =============================================================================
-- MECANISME REBUILD : exemples manuels et automatises
-- =============================================================================

-- 1) REBUILD manuel : recalcule toute la MV depuis la source
--    A executer apres chaque INSERT majeur dans fact_meter_readings
ALTER MATERIALIZED VIEW mv_monthly_consumption REBUILD;
ALTER MATERIALIZED VIEW mv_building_profile    REBUILD;

-- 2) Verifier la fraicheur des MVs
SHOW MATERIALIZED VIEWS IN energy_warehouse;

DESCRIBE FORMATTED mv_monthly_consumption;
DESCRIBE FORMATTED mv_building_profile;

-- 3) Detection automatique des MVs obsoletes : Hive 3 trace les modifications
--    de la table source via les WriteId ACID. Si on a fait des INSERT depuis
--    le dernier REBUILD, la MV est consideree "stale" par l'optimiseur et
--    le query rewrite ne s'applique plus.

-- =============================================================================
-- AUTOMATISATION VIA HIVE SCHEDULED QUERIES (Hive 3.1+)
-- =============================================================================
-- En production, on planifie le REBUILD automatique. Apache Hive a introduit
-- HIVE-21884 (Scheduled Queries) en 3.1. Sur HDP 3.0 (Hive 3.0), on utilise
-- DBMS_SCHEDULER equivalent : un job cron sur le client Hive qui lance le
-- script .hql, ou Apache Airflow (bonus du projet).
--
-- Exemple shell pour cron (a deposer dans /etc/cron.d/hive-mv-refresh) :
--   0 2 * * * hive -e "USE energy_warehouse; ALTER MATERIALIZED VIEW mv_monthly_consumption REBUILD;"
--   0 3 * * 0 hive -e "USE energy_warehouse; ALTER MATERIALIZED VIEW mv_building_profile REBUILD;"
--
-- Si Apache Airflow est installe (bonus), le DAG correspondant est dans :
--   project/scripts/airflow/dag_mv_refresh.py
-- =============================================================================

-- =============================================================================
-- TEST QUERY REWRITE
-- =============================================================================
-- Cette requete devrait etre re-routee automatiquement vers mv_monthly_consumption
-- au lieu de scanner fact_meter_readings. Verifie via EXPLAIN dans 06_explain.hql.
SELECT site_id, year, month, SUM(meter_reading) AS total_kwh
FROM   fact_meter_readings
WHERE  meter = 0
  AND  meter_reading IS NOT NULL
GROUP  BY site_id, year, month
ORDER  BY site_id, year, month
LIMIT  20;

-- =============================================================================
-- SCRIPT 06 : ANALYSE DES PLANS D'EXECUTION VIA EXPLAIN
-- =============================================================================
-- Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
-- Description : Production des plans d'execution pour 4 requetes
--               representatives, afin d'illustrer dans le rapport :
--                 - le partition pruning par year/month
--                 - le predicate pushdown sur ORC
--                 - l'effet de la materialized view (query rewrite)
--                 - le vectorized execution sur ORC
--
--   Capture des screenshots pour le rapport :
--     Chaque bloc EXPLAIN doit etre execute dans Hive CLI ou Beeline,
--     puis screenshote dans project/screenshots/hive/ avec un nom explicite
--     (ex: explain_partition_pruning.png, explain_mv_rewrite.png).
--
-- Ordre : Apres 05_materialized_views.hql
-- =============================================================================

USE energy_warehouse;

-- Activation des prerequis session (utiles si scripts executes individuellement)
SET hive.vectorized.execution.enabled        = true;
SET hive.vectorized.execution.reduce.enabled = true;
SET hive.cbo.enable                          = true;
-- SET hive.materializedview.rewriting       = true;  -- Hive 3.1 : restricted runtime param
-- SET hive.cli.print.header                = true;  -- Hive 3.1 : restricted runtime param

-- =============================================================================
-- REQUETE 1 : PARTITION PRUNING
-- Filtre sur year + month -> Hive ne doit scanner que les partitions cibles
-- =============================================================================

-- REQUETE 1 : partition pruning sur (year, month)
-- Attendu : Hive ne lit que la partition year=2016/month=7

EXPLAIN
SELECT building_id, AVG(meter_reading) AS avg_kwh
FROM   fact_meter_readings
WHERE  year  = 2016
  AND  month = 7
  AND  meter = 0
GROUP  BY building_id;

EXPLAIN EXTENDED
SELECT building_id, AVG(meter_reading) AS avg_kwh
FROM   fact_meter_readings
WHERE  year  = 2016
  AND  month = 7
  AND  meter = 0
GROUP  BY building_id;

-- =============================================================================
-- REQUETE 2 : ABSENCE DE PARTITION PRUNING (PIRE CAS POUR COMPARAISON)
-- Sans filtre temporel, Hive doit scanner toutes les partitions
-- =============================================================================

-- REQUETE 2 : scan complet (pas de partition pruning)
-- Attendu : Hive lit toutes les 36 partitions

EXPLAIN
SELECT primary_use, AVG(meter_reading) AS avg_kwh
FROM   fact_meter_readings
WHERE  meter = 0
GROUP  BY primary_use;

-- =============================================================================
-- REQUETE 3 : QUERY REWRITE VIA MATERIALIZED VIEW
-- L'optimiseur doit reecrire automatiquement la requete pour utiliser
-- mv_monthly_consumption au lieu de scanner fact_meter_readings
-- =============================================================================

-- REQUETE 3 : query rewrite vers mv_monthly_consumption
-- Attendu : le plan utilise TableScan sur mv_monthly_consumption

EXPLAIN
SELECT site_id, year, month, SUM(meter_reading) AS total_kwh
FROM   fact_meter_readings
WHERE  meter = 0
  AND  meter_reading IS NOT NULL
GROUP  BY site_id, year, month
ORDER  BY site_id, year, month;

-- Variante EXPLAIN classique (EXPLAIN CBO n'est apparu qu'en Hive 4.0)
EXPLAIN
SELECT site_id, year, month, SUM(meter_reading) AS total_kwh
FROM   fact_meter_readings
WHERE  meter = 0
  AND  meter_reading IS NOT NULL
GROUP  BY site_id, year, month;

-- =============================================================================
-- REQUETE 4 : VECTORIZED EXECUTION SUR ORC
-- Validation que Hive utilise bien Vectorized Reader sur la table ORC
-- =============================================================================

-- REQUETE 4 : vectorized execution
-- Attendu : Execution mode = vectorized

EXPLAIN VECTORIZATION DETAIL
SELECT primary_use, COUNT(*) AS nb, SUM(meter_reading) AS total_kwh
FROM   fact_meter_readings
WHERE  year = 2016
  AND  meter = 0
GROUP  BY primary_use;

-- =============================================================================
-- REQUETE 5 : JOINTURE AVEC METADATA EXTERNE
-- Verifie que le predicate pushdown s'applique meme avec jointure
-- =============================================================================

-- REQUETE 5 : jointure fact + metadata avec predicate pushdown
-- Attendu : predicates pushdown vers ORC, jointure broadcast pour metadata

EXPLAIN
SELECT b.primary_use,
       AVG(f.meter_reading)            AS avg_kwh,
       AVG(f.meter_reading / b.square_feet) AS avg_kwh_per_sqft
FROM   fact_meter_readings  f
JOIN   ext_building_metadata b
    ON f.building_id = b.building_id
WHERE  f.year  = 2016
  AND  f.meter = 0
  AND  b.square_feet > 0
GROUP  BY b.primary_use;

-- =============================================================================
-- METRIQUES DE PERFORMANCE A CAPTURER (chronos a noter dans le rapport)
-- =============================================================================
-- Pour chaque requete, executer en mode timing puis noter :
--   - Wall time (ms ou s)
--   - HDFS bytes read
--   - Records read
--   - Map tasks / Reduce tasks lances
--   - Vectorized execution actif (oui/non)
--
-- Statistiques d'execution disponibles dans :
--   /tmp/<user>/hive.log ou via la Tez UI sur http://sandbox-hdp:8188

-- =============================================================================
-- BONUS : COMPARAISON CSV VS ORC SUR LA MEME REQUETE
-- =============================================================================
-- Cette comparaison justifie le choix ORC dans le rapport

-- Benchmark 1 : meme requete sur table externe CSV (ext_meter_readings)
EXPLAIN
SELECT meter, AVG(meter_reading) AS avg_kwh
FROM   ext_meter_readings
WHERE  YEAR(CAST(`timestamp` AS TIMESTAMP))  = 2017
  AND  MONTH(CAST(`timestamp` AS TIMESTAMP)) = 7
GROUP  BY meter;

-- Benchmark 2 : meme requete sur table managee ORC partitionnee
EXPLAIN
SELECT meter, AVG(meter_reading) AS avg_kwh
FROM   fact_meter_readings
WHERE  year  = 2016
  AND  month = 7
GROUP  BY meter;

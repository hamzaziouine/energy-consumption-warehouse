-- =============================================================================
-- SCRIPT 04 : VUES METIER (BUSINESS VIEWS)
-- =============================================================================
-- Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
-- Description : Cree les vues metier au-dessus de fact_meter_readings pour
--               exposer une couche semantique simple aux analystes
--               energie. Une vue Hive est virtuelle : pas de stockage, pas
--               de pre-calcul. Pour les agregations couteuses, voir
--               05_materialized_views.hql.
-- Ordre : Apres 03_managed_parquet.hql
-- =============================================================================

USE energy_warehouse;

-- =============================================================================
-- VUE 1 : vw_daily_consumption_by_building
-- Agregation au pas journalier par batiment et par type de compteur.
-- Usage : tableaux de bord journaliers, calcul de seasonality.
-- =============================================================================

DROP VIEW IF EXISTS vw_daily_consumption_by_building;

CREATE VIEW vw_daily_consumption_by_building
COMMENT 'Consommation journaliere par batiment et par type de compteur'
AS
SELECT
    building_id,
    primary_use,
    site_id,
    meter,
    DATE(reading_ts)                                AS reading_date,
    year,
    month,
    SUM(meter_reading)                              AS daily_kwh,
    AVG(meter_reading)                              AS avg_hourly_kwh,
    MAX(meter_reading)                              AS peak_hourly_kwh,
    MIN(meter_reading)                              AS min_hourly_kwh,
    COUNT(*)                                        AS nb_readings,
    -- Indice de pic : ratio entre la pointe horaire et la moyenne
    ROUND(MAX(meter_reading) / NULLIF(AVG(meter_reading), 0), 2) AS peak_to_avg_ratio
FROM   fact_meter_readings
WHERE  meter_reading IS NOT NULL
  AND  meter_reading >= 0      -- Filtre les rares valeurs negatives aberrantes
GROUP  BY building_id, primary_use, site_id, meter, DATE(reading_ts), year, month;

-- =============================================================================
-- VUE 2 : vw_monthly_consumption_per_sqft
-- Consommation mensuelle normalisee par la surface (kWh / pied carre).
-- Usage : comparaison cross-batiment a usage different.
-- =============================================================================

DROP VIEW IF EXISTS vw_monthly_consumption_per_sqft;

CREATE VIEW vw_monthly_consumption_per_sqft
COMMENT 'Consommation mensuelle normalisee par la surface du batiment'
AS
SELECT
    building_id,
    primary_use,
    site_id,
    square_feet,
    year,
    month,
    SUM(meter_reading)                                              AS monthly_kwh,
    ROUND(SUM(meter_reading) / NULLIF(square_feet, 0), 4)           AS kwh_per_sqft,
    COUNT(DISTINCT meter)                                           AS nb_meter_types,
    AVG(air_temperature)                                            AS avg_temp_celsius
FROM   fact_meter_readings
WHERE  meter_reading IS NOT NULL
  AND  meter_reading >= 0
  AND  square_feet   IS NOT NULL
  AND  square_feet   > 0
GROUP  BY building_id, primary_use, site_id, square_feet, year, month;

-- =============================================================================
-- VUE 3 : vw_consumption_by_use_and_season
-- Profil saisonnier par type d'usage de batiment.
-- Usage : detecter les anomalies de saisonnalite (ex. ecole consommant
-- en aout, hopital sans pic en hiver).
-- =============================================================================

DROP VIEW IF EXISTS vw_consumption_by_use_and_season;

CREATE VIEW vw_consumption_by_use_and_season
COMMENT 'Consommation moyenne par type d''usage et par saison meteorologique'
AS
SELECT
    primary_use,
    CASE
        WHEN month IN (12, 1, 2)  THEN 'hiver'
        WHEN month IN (3,  4, 5)  THEN 'printemps'
        WHEN month IN (6,  7, 8)  THEN 'ete'
        ELSE                            'automne'
    END                                                  AS saison,
    meter,
    COUNT(DISTINCT building_id)                          AS nb_batiments,
    SUM(meter_reading)                                   AS total_kwh,
    AVG(meter_reading)                                   AS avg_hourly_kwh,
    STDDEV(meter_reading)                                AS stddev_hourly_kwh,
    AVG(air_temperature)                                 AS avg_temp_celsius
FROM   fact_meter_readings
WHERE  meter_reading IS NOT NULL
  AND  meter_reading >= 0
GROUP  BY primary_use,
          CASE
              WHEN month IN (12, 1, 2)  THEN 'hiver'
              WHEN month IN (3,  4, 5)  THEN 'printemps'
              WHEN month IN (6,  7, 8)  THEN 'ete'
              ELSE                            'automne'
          END,
          meter;

-- =============================================================================
-- VUE 4 : vw_peak_consumption_days
-- Identifie pour chaque batiment les 10 jours de plus forte consommation.
-- Usage : detection des pics, planification des achats d'energie.
-- =============================================================================

DROP VIEW IF EXISTS vw_peak_consumption_days;

CREATE VIEW vw_peak_consumption_days
COMMENT 'Top 10 jours de plus forte consommation par batiment (electricite uniquement)'
AS
SELECT *
FROM (
    SELECT
        building_id,
        primary_use,
        DATE(reading_ts)                                       AS reading_date,
        SUM(meter_reading)                                     AS daily_kwh,
        AVG(air_temperature)                                   AS avg_temp,
        RANK() OVER (
            PARTITION BY building_id
            ORDER BY SUM(meter_reading) DESC
        )                                                      AS rank_dans_batiment
    FROM   fact_meter_readings
    WHERE  meter         = 0          -- Electricite uniquement
      AND  meter_reading IS NOT NULL
      AND  meter_reading >= 0
    GROUP  BY building_id, primary_use, DATE(reading_ts)
) ranked
WHERE  rank_dans_batiment <= 10;

-- =============================================================================
-- VUE 5 : vw_anomaly_candidates
-- Detecte les heures de consommation outliers (au-dela de 3 ecarts-types
-- de la moyenne du batiment). Usage : pre-filtrage pour l'analyse RH
-- d'anomalies (dysfonctionnements, gaspillage).
-- =============================================================================

DROP VIEW IF EXISTS vw_anomaly_candidates;

CREATE VIEW vw_anomaly_candidates
COMMENT 'Releves horaires marques comme outliers statistiques au sein du batiment'
AS
WITH building_stats AS (
    SELECT
        building_id,
        meter,
        AVG(meter_reading)    AS mu,
        STDDEV(meter_reading) AS sigma
    FROM   fact_meter_readings
    WHERE  meter_reading IS NOT NULL
      AND  meter_reading >= 0
    GROUP  BY building_id, meter
)
SELECT
    r.building_id,
    r.primary_use,
    r.site_id,
    r.meter,
    r.reading_ts,
    r.meter_reading,
    bs.mu                                                AS building_mean,
    bs.sigma                                             AS building_stddev,
    ROUND((r.meter_reading - bs.mu) / NULLIF(bs.sigma, 0), 2) AS z_score
FROM   fact_meter_readings r
JOIN   building_stats      bs
    ON r.building_id = bs.building_id
   AND r.meter       = bs.meter
WHERE  r.meter_reading IS NOT NULL
  AND  bs.sigma > 0
  AND  ABS((r.meter_reading - bs.mu) / bs.sigma) > 3.0;  -- Outliers au-dela de 3-sigma

-- =============================================================================
-- VERIFICATIONS
-- =============================================================================

SHOW VIEWS IN energy_warehouse;

-- Apercu rapide de chaque vue
SELECT * FROM vw_daily_consumption_by_building     LIMIT 5;
SELECT * FROM vw_monthly_consumption_per_sqft      LIMIT 5;
SELECT * FROM vw_consumption_by_use_and_season     LIMIT 10;
SELECT * FROM vw_peak_consumption_days             LIMIT 5;
SELECT * FROM vw_anomaly_candidates                LIMIT 5;

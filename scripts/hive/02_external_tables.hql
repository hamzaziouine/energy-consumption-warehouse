-- =============================================================================
-- SCRIPT 02 : TABLES EXTERNES SUR LES CSV BRUTS (ZONE RAW)
-- =============================================================================
-- Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
-- Description : Cree trois tables EXTERNES pointant directement vers les CSV
--               ASHRAE deposes sur HDFS dans /data/raw/ashrae/. Les donnees
--               restent au format CSV ; seule la metadonnee est geree par
--               Hive (Schema-on-Read).
--
--   Pourquoi des tables EXTERNES en zone raw :
--     - Decouplage entre donnees physiques et metadonnees Hive
--     - Un DROP TABLE ne supprime QUE les metadonnees, pas les CSV (securite)
--     - Permet a Spark, Pig, MapReduce d'acceder aux memes fichiers sans
--       impact sur Hive
--     - Pattern standard "Bronze layer" dans une architecture medaillon
--
-- Ordre : Apres 01_create_database.hql, avant 03_managed_parquet.hql
-- Prerequis HDFS :
--     hdfs dfs -mkdir -p /data/raw/ashrae
--     hdfs dfs -put meter_readings.csv      /data/raw/ashrae/
--     hdfs dfs -put building_metadata.csv   /data/raw/ashrae/
--     hdfs dfs -put weather_train.csv       /data/raw/ashrae/
--     hdfs dfs -chown -R hive:hadoop /data/raw/ashrae
-- =============================================================================

USE energy_warehouse;

-- =============================================================================
-- TABLE 1 : ext_meter_readings (releves horaires des compteurs, 2016)
-- =============================================================================
-- Volume : 20,2 millions de lignes, ~648 MB en CSV (Kaggle train.csv ; 2017-2018
-- sont dans test.csv non labellise, non utilise pour ce projet supervise)
-- Granularite : 1 ligne = 1 releve horaire pour 1 compteur d'un batiment
-- =============================================================================

DROP TABLE IF EXISTS ext_meter_readings;

CREATE EXTERNAL TABLE ext_meter_readings (
    building_id    INT     COMMENT 'Identifiant unique du batiment, FK vers ext_building_metadata',
    meter          TINYINT COMMENT 'Type de compteur : 0=electricity, 1=chilledwater, 2=steam, 3=hotwater',
    `timestamp`    STRING  COMMENT 'Horodatage du releve au format YYYY-MM-DD HH:MM:SS (UTC)',
    meter_reading  DOUBLE  COMMENT 'Consommation mesuree en kWh (variable cible pour la regression)'
)
COMMENT 'Releves horaires bruts des compteurs energetiques des batiments publics (source ASHRAE)'
ROW FORMAT DELIMITED
    FIELDS TERMINATED BY ','
    LINES  TERMINATED BY '\n'
STORED AS TEXTFILE
LOCATION '/data/raw/ashrae/meter_readings/'
TBLPROPERTIES (
    'skip.header.line.count' = '1',
    'serialization.null.format' = '',
    'creator'  = 'Ziouine-Tamouh-Fazouane-Zatri',
    'source'   = 'ASHRAE Great Energy Predictor III - Kaggle 2019'
);

-- =============================================================================
-- TABLE 2 : ext_building_metadata (caracteristiques des batiments)
-- =============================================================================
-- Volume : ~1449 batiments
-- Granularite : 1 ligne = 1 batiment
-- =============================================================================

DROP TABLE IF EXISTS ext_building_metadata;

CREATE EXTERNAL TABLE ext_building_metadata (
    site_id        INT     COMMENT 'Identifiant du site (campus/ville). 16 sites au total',
    building_id    INT     COMMENT 'Identifiant unique du batiment (PK logique)',
    primary_use    STRING  COMMENT 'Usage principal : Education, Office, Healthcare, Lodging, Public Services, etc.',
    square_feet    INT     COMMENT 'Surface du batiment en pieds carres',
    year_built     INT     COMMENT 'Annee de construction (nullable, ~50% manquants)',
    floor_count    INT     COMMENT 'Nombre d''etages (nullable, ~75% manquants)'
)
COMMENT 'Metadonnees des batiments publics : usage, surface, age, hauteur'
ROW FORMAT DELIMITED
    FIELDS TERMINATED BY ','
    LINES  TERMINATED BY '\n'
STORED AS TEXTFILE
LOCATION '/data/raw/ashrae/building_metadata/'
TBLPROPERTIES (
    'skip.header.line.count' = '1',
    'serialization.null.format' = '',
    'creator' = 'Ziouine-Tamouh-Fazouane-Zatri'
);

-- =============================================================================
-- TABLE 3 : ext_weather (donnees meteorologiques par site)
-- =============================================================================
-- Volume : ~140k lignes
-- Granularite : 1 ligne = 1 mesure meteo horaire pour 1 site
-- =============================================================================

DROP TABLE IF EXISTS ext_weather;

CREATE EXTERNAL TABLE ext_weather (
    site_id              INT     COMMENT 'Identifiant du site (FK vers ext_building_metadata)',
    `timestamp`          STRING  COMMENT 'Horodatage UTC de la mesure meteo',
    air_temperature      DOUBLE  COMMENT 'Temperature de l''air en degres Celsius',
    cloud_coverage       DOUBLE  COMMENT 'Couverture nuageuse (oktas 0-9, nullable)',
    dew_temperature      DOUBLE  COMMENT 'Point de rosee en degres Celsius',
    precip_depth_1_hr    DOUBLE  COMMENT 'Precipitations cumulees sur 1h en mm',
    sea_level_pressure   DOUBLE  COMMENT 'Pression atmospherique au niveau de la mer en hPa',
    wind_direction       DOUBLE  COMMENT 'Direction du vent en degres (0-360)',
    wind_speed           DOUBLE  COMMENT 'Vitesse du vent en m/s'
)
COMMENT 'Releves meteorologiques horaires provenant de stations proches des sites'
ROW FORMAT DELIMITED
    FIELDS TERMINATED BY ','
    LINES  TERMINATED BY '\n'
STORED AS TEXTFILE
LOCATION '/data/raw/ashrae/weather/'
TBLPROPERTIES (
    'skip.header.line.count' = '1',
    'serialization.null.format' = '',
    'creator' = 'Ziouine-Tamouh-Fazouane-Zatri'
);

-- =============================================================================
-- VERIFICATIONS
-- =============================================================================

-- Lister les tables externes creees
SHOW TABLES IN energy_warehouse LIKE 'ext_*';

-- Comptage rapide pour valider l'ingestion HDFS
SELECT 'ext_meter_readings'   AS table_name, COUNT(*) AS nb_lignes FROM ext_meter_readings
UNION ALL
SELECT 'ext_building_metadata',                COUNT(*)            FROM ext_building_metadata
UNION ALL
SELECT 'ext_weather',                          COUNT(*)            FROM ext_weather;

-- Apercu des 5 premieres lignes de chaque table externe
SELECT * FROM ext_meter_readings    LIMIT 5;
SELECT * FROM ext_building_metadata LIMIT 5;
SELECT * FROM ext_weather           LIMIT 5;

-- Verification du caractere EXTERNAL (TABLE_TYPE = 'EXTERNAL_TABLE')
DESCRIBE FORMATTED ext_meter_readings;

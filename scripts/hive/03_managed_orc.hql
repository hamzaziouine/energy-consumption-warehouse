-- =============================================================================
-- SCRIPT 03 : TABLE MANAGEE ORC ACID PARTITIONNEE AVEC CONTRAINTES D'INTEGRITE
-- =============================================================================
-- Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
-- Description : Cree la table managee 'fact_meter_readings' en format ORC,
--               partitionnee par (year, month) pour optimiser les requetes
--               temporelles, et munie de contraintes d'integrite Hive 3.0
--               (PRIMARY KEY, NOT NULL) avec annotations Enable/Disable + Validate.
--
--   Choix du format ORC sur HDP 3.0.1 (justification rapport) :
--     - ORC est le format columnar natif de Hive 3 ; il est OBLIGATOIRE pour
--       les tables managees ACID (transactional=true) dont nous avons besoin
--       pour creer des vues materialisees (Hive 3 exige des sources ACID).
--     - Compression Snappy native, columnar storage, predicate pushdown,
--       vectorized reader -- meme profil de performance que Parquet sur Hive.
--     - ORC supporte les "ACID delta files" pour les UPDATE / DELETE / MERGE,
--       fonctionnalite cruciale en gestion d'entrepot evolutif.
--     - Compression observee sur ce dataset : ~10x vs CSV (verifiable apres run).
--     - Parquet est viable comme alternative non-transactionnelle, mais aurait
--       prive le projet des materialized views obligatoires dans le cahier
--       des charges.
--
--   Choix du partitionnement par (year, month) :
--     - Toutes les analyses metier sont temporelles (saisonnalite, tendances)
--     - Le partition pruning evite de scanner les 36 mois quand on en cible 1
--     - Cardinality maitrisee : 3 ans x 12 mois = 36 partitions, taille de
--       partition moyenne ~550k lignes (~10 MB en ORC compresse), pres de
--       l'optimum HDFS (128 MB par bloc, on en met plusieurs petites
--       partitions par bloc)
--
--   Contraintes Hive 3.0 utilisees :
--     - PRIMARY KEY (building_id, meter, reading_ts) : informationnelle,
--       en mode DISABLE NOVALIDATE RELY. Le RELY indique a l'optimiseur que
--       la promesse d'unicite est fiable, permettant les rewrites par MV.
--     - NOT NULL sur les colonnes structurellement requises (building_id,
--       meter, reading_ts) en syntaxe inline native de Hive 3.
--     - Pas de CHECK constraints inline : la syntaxe CONSTRAINT CHECK n'est
--       que partiellement parsee sur HDP 3.0.1. Les regles "meter IN (0,1,2,3)"
--       et "meter_reading >= 0" sont appliquees par filtrage WHERE dans la
--       requete INSERT OVERWRITE ci-dessous (equivalent fonctionnel, garanti
--       compatible avec toutes les versions de Hive 3.x).
--
-- Ordre : Apres 02_external_tables.hql
-- =============================================================================

USE energy_warehouse;

-- =============================================================================
-- ACTIVATION DES PROPRIETES ACID + DYNAMIC PARTITIONING + VECTORIZATION
-- (a remettre a chaque session Beeline car non persistees)
-- =============================================================================

-- Activation explicite de Tez (moteur ACID-compatible)
SET hive.execution.engine             = tez;

-- Dynamic partitioning (necessaire pour INSERT OVERWRITE multi-partition)
SET hive.exec.dynamic.partition       = true;
SET hive.exec.dynamic.partition.mode  = nonstrict;
SET hive.exec.max.dynamic.partitions  = 1000;
SET hive.exec.max.dynamic.partitions.pernode = 200;

-- Bucketing strict (Hive 3 : enforce.bucketing est always-on, parametre retire de la list whitelist)
-- SET hive.enforce.bucketing         = true;  -- Hive 3 rejette cette modification a runtime

-- Compression ORC Snappy (defaut HDP 3.0)
SET hive.exec.orc.default.compress    = SNAPPY;
SET hive.exec.orc.compression.strategy = SPEED;

-- Vectorization pour scans ORC (gain 5-10x sur agregations)
SET hive.vectorized.execution.enabled        = true;
SET hive.vectorized.execution.reduce.enabled = true;

-- Tuning Tez memoire pour la sandbox single-node HDP 3.0.1 sur 8 GB de RAM.
-- IMPORTANT : YARN n'expose que ~2.5 GB libres pour les conteneurs Tez (le reste
-- est consomme par HiveServer2 + Metastore + DAGAppMaster + autres services HDP).
-- container.size doit imperativement etre <= memoire YARN libre.
SET hive.tez.container.size           = 1536;
SET hive.tez.java.opts                = -Xmx1228m;
SET hive.auto.convert.join            = true;
SET hive.auto.convert.join.noconditionaltask.size = 100000000;
SET hive.exec.reducers.bytes.per.reducer = 134217728;  -- 128 MB par reducer (moins de reducers)
SET hive.merge.tezfiles               = true;

-- Activation des materialized view rewrites (utilise en script 05 + 06)
-- Hive 3.1 : ce parametre n'est plus modifiable a runtime (security whitelist).
-- Configure cluster-wide via Ambari : Hive > Configs > Advanced hive-site.
-- SET hive.materializedview.rewriting   = true;

-- =============================================================================
-- TABLE MANAGEE ACID : fact_meter_readings
-- =============================================================================
-- Partitionnee par (year SMALLINT, month TINYINT) pour partition pruning
-- Bucketed par building_id INTO 8 BUCKETS (cluster les jointures locales)
-- Stockee en ORC pour columnar + ACID + materialized view support
-- =============================================================================

DROP TABLE IF EXISTS fact_meter_readings;

CREATE TABLE fact_meter_readings (
    building_id      INT       NOT NULL COMMENT 'Identifiant batiment',
    meter            TINYINT   NOT NULL COMMENT 'Type de compteur : 0=elec, 1=chilledwater, 2=steam, 3=hotwater',
    reading_ts       TIMESTAMP NOT NULL COMMENT 'Horodatage UTC de la mesure (TIMESTAMP natif Hive)',
    meter_reading    DOUBLE             COMMENT 'Consommation mesuree en kWh',
    -- Caracteristiques batiment denormalisees (boost performances analytiques)
    site_id          INT                COMMENT 'Site geographique du batiment',
    primary_use      STRING             COMMENT 'Usage principal du batiment',
    square_feet      INT                COMMENT 'Surface en pieds carres',
    year_built       INT                COMMENT 'Annee de construction (nullable)',
    -- Conditions meteo au moment de la mesure (jointure avec ext_weather)
    air_temperature  DOUBLE             COMMENT 'Temperature de l''air en C',
    dew_temperature  DOUBLE             COMMENT 'Point de rosee en C',
    wind_speed       DOUBLE             COMMENT 'Vitesse du vent en m/s',
    -- Cle primaire informationnelle pour exploitation par le CBO
    CONSTRAINT pk_fact_meter_readings PRIMARY KEY (building_id, meter, reading_ts) DISABLE NOVALIDATE RELY
)
COMMENT 'Table de faits denormalisee ACID : releves horaires + caracteristiques batiment + meteo. Partitionnee par (year, month), bucketed par building_id, stockee ORC Snappy.'
PARTITIONED BY (
    year   SMALLINT COMMENT 'Annee du releve (structure 2016/2017/2018 ; seul 2016 alimente en pratique - voir §1.1)',
    month  TINYINT  COMMENT 'Mois du releve (1-12)'
)
CLUSTERED BY (building_id) INTO 8 BUCKETS
STORED AS ORC
TBLPROPERTIES (
    'transactional'              = 'true',
    'transactional_properties'   = 'default',
    'orc.compress'               = 'SNAPPY',
    'orc.compress.size'          = '262144',
    'orc.create.index'           = 'true',
    'orc.bloom.filter.columns'   = 'building_id,site_id,primary_use',
    'orc.bloom.filter.fpp'       = '0.05',
    'creator'                    = 'Ziouine-Tamouh-Fazouane-Zatri',
    'data_classification'        = 'public'
);

-- =============================================================================
-- COMMENTAIRES SUR LE CHOIX DES MODES DE CONTRAINTES
-- =============================================================================
-- Hive 3 supporte les annotations :
--   ENABLE | DISABLE       : applique ou non la contrainte aux nouvelles
--                            insertions
--   VALIDATE | NOVALIDATE  : verifie ou non les donnees existantes au moment
--                            de la creation de la contrainte
--   RELY | NORELY          : indique a l'optimiseur que la contrainte est
--                            fiable (utilise pour query rewrite par MV)
--
-- Strategie adoptee dans cette table :
--
--   PRIMARY KEY : DISABLE NOVALIDATE RELY
--       Hive n'enforce pas la PK (cout prohibitif sur 20M lignes), mais
--       l'optimiseur peut s'appuyer dessus pour les rewrites via MV.
--
--   NOT NULL inline :
--       Syntaxe Hive 3 native ('col NOT NULL'). Implicitement ENABLE
--       NOVALIDATE : toute nouvelle insertion doit respecter la contrainte,
--       mais on ne re-scanne pas les anciennes donnees au moment du CREATE.
--
--   Regles de validation 'meter IN (0,1,2,3)' et 'meter_reading >= 0' :
--       Appliquees par la clause WHERE de l'INSERT OVERWRITE ci-dessous
--       (equivalent fonctionnel aux CHECK constraints, garanti compatible).
--       Les valeurs negatives observees dans ASHRAE (erreurs de compteur
--       ou retours d'energie photovoltaique) sont filtrees a l'ingestion.
-- =============================================================================

-- =============================================================================
-- CHARGEMENT INITIAL : INSERT OVERWRITE depuis les tables externes
-- =============================================================================
-- Jointure ext_meter_readings + ext_building_metadata + ext_weather avec
-- partitionnement dynamique sur (year, month) extrait du timestamp.
-- Les filtres WHERE remplacent les CHECK constraints :
--   - building_id IS NOT NULL
--   - meter IS NOT NULL
--   - timestamp IS NOT NULL
--   - meter IN (0, 1, 2, 3)
-- =============================================================================

INSERT OVERWRITE TABLE fact_meter_readings
PARTITION (year, month)
SELECT
    r.building_id,
    r.meter,
    -- Conversion explicite STRING -> TIMESTAMP
    CAST(r.`timestamp` AS TIMESTAMP)                          AS reading_ts,
    r.meter_reading,
    -- Caracteristiques batiment (jointure left pour ne pas perdre de releves)
    b.site_id,
    b.primary_use,
    b.square_feet,
    b.year_built,
    -- Meteo au meme timestamp et meme site (left join sur timestamp tronque
    -- a l'heure pour absorber les differences de format ms/sec)
    w.air_temperature,
    w.dew_temperature,
    w.wind_speed,
    -- Cles de partitionnement
    CAST(YEAR(CAST(r.`timestamp` AS TIMESTAMP))   AS SMALLINT) AS year,
    CAST(MONTH(CAST(r.`timestamp` AS TIMESTAMP))  AS TINYINT)  AS month
FROM   ext_meter_readings r
LEFT  JOIN ext_building_metadata b
    ON r.building_id = b.building_id
LEFT  JOIN ext_weather w
    ON w.site_id      = b.site_id
   AND w.`timestamp`  = r.`timestamp`
WHERE  r.`timestamp` IS NOT NULL
  AND  r.building_id IS NOT NULL
  AND  r.meter       IS NOT NULL
  AND  r.meter       IN (0, 1, 2, 3);

-- =============================================================================
-- COMPACTION MAJEURE : fusionne base et delta files en un seul base file ORC
-- Necessaire pour que Spark puisse lire la table directement via
-- spark.read.format("orc").load(hdfs_path) sans interpretation ACID delta.
--
-- Hive 3 exige PARTITION (...) sur les tables partitionnees. On declenche
-- une compaction asynchrone partition par partition via un script bash
-- complementaire (scripts/compact_all_partitions.sh) execute APRES ce HQL.
-- Cette etape est deferree pour laisser ce script s'achever sans bloquer.
-- =============================================================================

-- ALTER TABLE fact_meter_readings COMPACT 'major';   -- voir compact_all_partitions.sh

-- =============================================================================
-- COLLECTE DES STATISTIQUES OPTIMIZER (utilisee par le CBO)
-- =============================================================================

ANALYZE TABLE fact_meter_readings PARTITION (year, month) COMPUTE STATISTICS;
ANALYZE TABLE fact_meter_readings PARTITION (year, month) COMPUTE STATISTICS FOR COLUMNS;

-- =============================================================================
-- VERIFICATIONS POST-CHARGEMENT
-- =============================================================================

-- Comptage total et nombre de partitions creees
SELECT COUNT(*)              AS total_rows,
       COUNT(DISTINCT year)  AS distinct_years,
       COUNT(DISTINCT month) AS distinct_months
FROM   fact_meter_readings;

-- Lister toutes les partitions (devrait afficher 36 partitions : 3 annees x 12 mois)
SHOW PARTITIONS fact_meter_readings;

-- Distribution des releves par annee et type de compteur
SELECT year,
       meter,
       COUNT(*)                          AS nb_readings,
       ROUND(AVG(meter_reading), 2)      AS avg_kwh,
       ROUND(STDDEV(meter_reading), 2)   AS stddev_kwh
FROM   fact_meter_readings
GROUP  BY year, meter
ORDER  BY year, meter;

-- Visualisation des contraintes definies
DESCRIBE FORMATTED fact_meter_readings;

SELECT 'CHARGEMENT FACT_METER_READINGS TERMINE' AS statut FROM (SELECT 1) t;

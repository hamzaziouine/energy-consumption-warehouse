-- =============================================================================
-- SCRIPT 01 : CREATION DE LA BASE DE DONNEES
-- =============================================================================
-- Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
-- Auteurs : Hamza Ziouine, Omar Tamouh,
--           Oualid Fazouane, Abderahmane Zatri
-- Date   : 2026-05-18
-- Description : Cree la base de donnees Hive 'energy_warehouse' qui hebergera
--               toutes les tables externes (zone raw), la table managee
--               partitionnee en Parquet (zone trusted), ainsi que les vues
--               metier et materialisees.
-- Ordre  : Premier script a executer
-- =============================================================================

-- Suppression idempotente (en cas de re-execution du pipeline)
DROP DATABASE IF EXISTS energy_warehouse CASCADE;

-- Creation de la base de donnees avec localisation HDFS explicite
-- Le repertoire HDFS sera cree automatiquement par Hive
CREATE DATABASE energy_warehouse
    COMMENT 'Entrepot de donnees pour analyse predictive consommation energetique batiments publics (challenge ASHRAE)'
    LOCATION '/user/hive/warehouse/energy_warehouse.db'
    WITH DBPROPERTIES (
        'project'      = 'BigDataTechnologies-2026',
        'team'         = 'Ziouine-Tamouh-Fazouane-Zatri',
        'creation_date'= '2026-05-18',
        'dataset'      = 'ASHRAE Great Energy Predictor III'
    );

-- Selection de la base comme base courante
USE energy_warehouse;

-- Verification
SHOW DATABASES LIKE 'energy_warehouse';
DESCRIBE DATABASE EXTENDED energy_warehouse;

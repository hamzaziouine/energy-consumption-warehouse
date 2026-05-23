#!/bin/bash
# =============================================================================
# SCRIPT 00 : PREPARATION HDFS ET INGESTION DES CSV ASHRAE
# =============================================================================
# Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
# Auteurs : Ziouine, Tamouh, Fazouane, Zatri
# Description : Cree l'arborescence HDFS attendue par les tables externes
#               Hive, normalise les noms de fichiers Kaggle vers nos noms
#               attendus, puis depose les CSV ASHRAE depuis le local FS.
#
# A executer DANS le conteneur sandbox-hdp (apres docker exec -it sandbox-hdp bash)
# Prerequis : les fichiers CSV doivent etre accessibles dans /tmp/ashrae/
#             (montes via -v dans docker run)
#
# Ordre : Premier script a executer, AVANT tout HQL
# =============================================================================

set -e   # arret au premier echec
set -u   # erreur sur variable non definie

LOCAL_DATA_DIR="${LOCAL_DATA_DIR:-/tmp/ashrae}"
HDFS_RAW_DIR="/data/raw/ashrae"

echo "============================================================"
echo " ASHRAE HDFS INGESTION"
echo "============================================================"
echo "Local source : ${LOCAL_DATA_DIR}"
echo "HDFS target  : ${HDFS_RAW_DIR}"
echo ""

# -----------------------------------------------------------------------------
# Etape 0 : normalisation des noms de fichiers Kaggle vs noms attendus
# Le dataset Kaggle livre 'train.csv' pour les releves compteurs ; on le
# renomme en 'meter_readings.csv' pour la coherence du pipeline.
# -----------------------------------------------------------------------------
echo "[0/5] Normalisation des noms de fichiers Kaggle..."
if [ -f "${LOCAL_DATA_DIR}/train.csv" ] && [ ! -f "${LOCAL_DATA_DIR}/meter_readings.csv" ]; then
    echo "  Renommage : train.csv -> meter_readings.csv"
    mv "${LOCAL_DATA_DIR}/train.csv" "${LOCAL_DATA_DIR}/meter_readings.csv"
elif [ -f "${LOCAL_DATA_DIR}/meter_readings.csv" ]; then
    echo "  meter_readings.csv deja present"
else
    echo "  Note : ni train.csv ni meter_readings.csv trouve - verification ci-dessous"
fi

# -----------------------------------------------------------------------------
# Etape 1 : verifier la presence des CSV sur le filesystem local du conteneur
# -----------------------------------------------------------------------------
echo ""
echo "[1/5] Verification des fichiers CSV sur le FS local..."
for f in meter_readings.csv building_metadata.csv weather_train.csv; do
    if [ ! -f "${LOCAL_DATA_DIR}/${f}" ]; then
        echo "  ERREUR : fichier manquant ${LOCAL_DATA_DIR}/${f}"
        echo "  Solution : monter le repertoire avec : docker cp <local>/${f} sandbox-hdp:${LOCAL_DATA_DIR}/"
        exit 1
    fi
    echo "  OK : ${f} ($(du -h ${LOCAL_DATA_DIR}/${f} | cut -f1))"
done

# -----------------------------------------------------------------------------
# Etape 2 : creer l'arborescence HDFS
# -----------------------------------------------------------------------------
echo ""
echo "[2/5] Creation de l'arborescence HDFS..."
hdfs dfs -mkdir -p ${HDFS_RAW_DIR}/meter_readings
hdfs dfs -mkdir -p ${HDFS_RAW_DIR}/building_metadata
hdfs dfs -mkdir -p ${HDFS_RAW_DIR}/weather
echo "  OK"

# -----------------------------------------------------------------------------
# Etape 3 : copier les CSV vers HDFS
# -----------------------------------------------------------------------------
echo ""
echo "[3/5] Copie des CSV vers HDFS (peut prendre plusieurs minutes)..."
hdfs dfs -put -f ${LOCAL_DATA_DIR}/meter_readings.csv      ${HDFS_RAW_DIR}/meter_readings/
hdfs dfs -put -f ${LOCAL_DATA_DIR}/building_metadata.csv   ${HDFS_RAW_DIR}/building_metadata/
hdfs dfs -put -f ${LOCAL_DATA_DIR}/weather_train.csv       ${HDFS_RAW_DIR}/weather/
echo "  OK"

# -----------------------------------------------------------------------------
# Etape 4 : ajuster les permissions pour que Hive puisse lire
# -----------------------------------------------------------------------------
echo ""
echo "[4/5] Ajustement des permissions HDFS..."
hdfs dfs -chmod -R 755 ${HDFS_RAW_DIR}
hdfs dfs -chown -R hive:hadoop ${HDFS_RAW_DIR} || true
echo "  OK"

# -----------------------------------------------------------------------------
# Etape 5 : verification finale + comptage rapide pour controle qualite
# -----------------------------------------------------------------------------
echo ""
echo "[5/5] Verification finale de l'arborescence HDFS..."
hdfs dfs -ls -R ${HDFS_RAW_DIR}

echo ""
echo "Lignes CSV (en-tete inclus, doivent etre ~20M / ~1449 / ~140k) :"
echo "  meter_readings.csv    : $(hdfs dfs -cat ${HDFS_RAW_DIR}/meter_readings/meter_readings.csv | wc -l)"
echo "  building_metadata.csv : $(hdfs dfs -cat ${HDFS_RAW_DIR}/building_metadata/building_metadata.csv | wc -l)"
echo "  weather_train.csv     : $(hdfs dfs -cat ${HDFS_RAW_DIR}/weather/weather_train.csv | wc -l)"

echo ""
echo "============================================================"
echo " INGESTION HDFS TERMINEE AVEC SUCCES"
echo "============================================================"
echo "Prochaine etape : connecter Beeline et executer les scripts HQL :"
echo "  beeline -u jdbc:hive2://localhost:10000 -n hive"
echo "  > !run 01_create_database.hql"
echo "  > !run 02_external_tables.hql"
echo "  > !run 03_managed_orc.hql              -- (renomme depuis 03_managed_parquet)"
echo "  > !run 04_business_views.hql"
echo "  > !run 05_materialized_views.hql"
echo "  > !run 06_explain_analysis.hql"
echo "============================================================"

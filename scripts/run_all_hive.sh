#!/bin/bash
# =============================================================================
# ORCHESTRATEUR FULL PIPELINE HIVE
# =============================================================================
# Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
# Description : Execute dans l'ordre tous les scripts HQL via Beeline, depuis
#               le conteneur sandbox-hdp. A executer apres :
#                 1. start_sandbox.sh (HDP demarre)
#                 2. 00_hdfs_setup.sh (CSV deposes dans HDFS)
#
# Usage : bash run_all_hive.sh
#         OU
#         docker exec sandbox-hdp bash /tmp/hive_scripts/run_all_hive.sh
# =============================================================================

set -e   # arret au premier echec

SCRIPT_DIR="${SCRIPT_DIR:-/tmp/hive_scripts}"
BEELINE_URL="${BEELINE_URL:-jdbc:hive2://localhost:10000}"
BEELINE_USER="${BEELINE_USER:-hive}"
LOG_DIR="${LOG_DIR:-/tmp/hive_logs}"

mkdir -p "${LOG_DIR}"

echo "============================================================"
echo " PIPELINE HIVE - EXECUTION COMPLETE"
echo "============================================================"
echo "Scripts directory : ${SCRIPT_DIR}"
echo "Beeline URL       : ${BEELINE_URL}"
echo "Logs              : ${LOG_DIR}"
echo ""

# Fonction helper pour executer un script HQL avec timing + log
run_hql() {
    local script_name="$1"
    local script_path="${SCRIPT_DIR}/${script_name}"
    local log_path="${LOG_DIR}/${script_name%.hql}.log"

    if [ ! -f "${script_path}" ]; then
        echo "  ERREUR : script manquant ${script_path}"
        exit 1
    fi

    local t_start=$(date +%s)
    echo "----------------------------------------------------------"
    echo " Execution : ${script_name}"
    echo " Debut     : $(date)"
    echo "----------------------------------------------------------"

    beeline -u "${BEELINE_URL}" -n "${BEELINE_USER}" --silent=false \
            -f "${script_path}" 2>&1 | tee "${log_path}"

    local rc=$?
    local t_end=$(date +%s)
    local duration=$((t_end - t_start))

    if [ "${rc}" != "0" ]; then
        echo "  ECHEC : ${script_name} (rc=${rc}, duree ${duration}s). Voir ${log_path}"
        exit ${rc}
    fi

    echo "  OK : ${script_name} en ${duration}s"
    echo ""
}

# Ordre d'execution (strict, dependances scriptees)
run_hql "01_create_database.hql"
run_hql "02_external_tables.hql"
run_hql "03_managed_orc.hql"        # script le plus long (20-40 min sur sandbox)
run_hql "04_business_views.hql"
run_hql "05_materialized_views.hql" # 15-25 min (REBUILD de 2 MVs)
run_hql "06_explain_analysis.hql"   # quelques minutes
run_hql "07_spark_copy.hql"         # 5-10 min : copie non-ACID pour lecture Spark directe

echo "============================================================"
echo " PIPELINE HIVE TERMINE AVEC SUCCES"
echo "============================================================"
echo "Logs detailles : ${LOG_DIR}/"
echo ""
echo "Prochaine etape : ouvrir Zeppelin sur http://localhost:9995"
echo "  et importer les 2 notebooks :"
echo "    project/notebooks/01_spark_ingestion_and_benchmark.json"
echo "    project/notebooks/02_spark_ml_pipeline.json"
echo ""
echo "Capture des screenshots pour le rapport :"
echo "  - Ambari dashboard (services up)        : http://localhost:8080"
echo "  - Beeline EXPLAIN outputs               : voir logs/06_explain_analysis.log"
echo "  - Zeppelin paragraph outputs            : capturer apres execution"
echo "  - Spark UI (Storage tab, RDD cached)    : http://localhost:4040"
echo "  - YARN ResourceManager (jobs lances)    : http://localhost:8088"
echo "============================================================"

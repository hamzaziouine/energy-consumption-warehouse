#!/bin/bash
# =============================================================================
# COMPACTION MAJEURE PARTITION PAR PARTITION
# =============================================================================
# Hive 3 exige PARTITION (year=YYYY, month=MM) sur ALTER TABLE COMPACT pour les
# tables partitionnees. On boucle sur les partitions decouvertes via SHOW
# PARTITIONS.
#
# Usage : bash scripts/compact_all_partitions.sh
#         (a executer DANS le conteneur sandbox-hdp APRES 03_managed_orc.hql)
# =============================================================================

set -e

BEELINE_URL="${BEELINE_URL:-jdbc:hive2://localhost:10000}"
USER_NAME="${BEELINE_USER:-hive}"

echo "============================================================"
echo " COMPACTION MAJEURE — declenchement par partition"
echo "============================================================"

# Recuperer la liste des partitions
PARTS_FILE=$(mktemp)
beeline -u "${BEELINE_URL}" -n "${USER_NAME}" --silent=true --outputformat=tsv2 \
    -e "USE energy_warehouse; SHOW PARTITIONS fact_meter_readings;" > "${PARTS_FILE}" 2>/dev/null

NB=$(grep -c "year=" "${PARTS_FILE}" || echo 0)
echo "Partitions trouvees : ${NB}"
echo

if [ "${NB}" = "0" ]; then
    echo "Aucune partition. Sortie."
    exit 0
fi

# Pour chaque partition, declencher compaction asynchrone
while IFS= read -r part; do
    if [[ "$part" =~ year=([0-9]+)/month=([0-9]+) ]]; then
        year="${BASH_REMATCH[1]}"
        month="${BASH_REMATCH[2]}"
        echo "  → compact partition (year=${year}, month=${month})"
        beeline -u "${BEELINE_URL}" -n "${USER_NAME}" --silent=true \
            -e "USE energy_warehouse; ALTER TABLE fact_meter_readings PARTITION (year=${year}, month=${month}) COMPACT 'major';" 2>&1 | tail -2
    fi
done < "${PARTS_FILE}"

rm -f "${PARTS_FILE}"

echo
echo "Toutes les compactions sont declenchees (asynchrones)."
echo "Verifier l'avancement : SHOW COMPACTIONS;"
echo "Ou via : beeline -e 'SHOW COMPACTIONS;'"

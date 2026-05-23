#!/bin/bash
# =============================================================================
# DEPLOIEMENT HDP 3.0.1 SANDBOX EN DOCKER — minimal port set
# =============================================================================
# Projet : Plateforme d'Analyse Predictive de la Consommation Energetique
# Auteurs : Ziouine, Tamouh, Fazouane, Zatri
#
# Lean port mapping : Windows reserves wide TCP ranges for Hyper-V (e.g.
# 9015-9114, 9215-9314, 50101-50800). We only expose the endpoints we
# actually use for this project.
#
# Pre-requis  : docker pull hortonworks/sandbox-hdp:3.0.1
#               docker pull hortonworks/sandbox-proxy:1.0
#
# Usage       : bash start_sandbox.sh
# =============================================================================

set -e

# =============================================================================
# /!\ DANGER /!\ — CE SCRIPT DETRUIT le conteneur sandbox-hdp existant.
# Apres le premier boot reussi, les 20M+ lignes de fact_meter_readings sont
# dans le volume du conteneur. NE PAS RELANCER ce script — utiliser:
#     docker start sandbox-hdp sandbox-proxy
# puis : bash bootstrap_hdp_services.sh
# Le script start_sandbox.sh n'est utile que pour un PREMIER deploiement.
# =============================================================================
if docker ps -a --format '{{.Names}}' 2>/dev/null | grep -q '^sandbox-hdp$'; then
  echo "ATTENTION : sandbox-hdp existe deja. Pour redemarrer SANS perdre HDFS :"
  echo "    docker start sandbox-hdp sandbox-proxy"
  echo "    bash $(dirname "$0")/bootstrap_hdp_services.sh"
  read -r -p "Vraiment DETRUIRE le conteneur existant et HDFS ? Tapez 'OUI-DETRUIRE' : " confirm
  if [ "$confirm" != "OUI-DETRUIRE" ]; then
    echo "Annule. Aucun changement."
    exit 0
  fi
fi

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo "[1/4] Nettoyage des conteneurs existants..."
docker rm -f sandbox-hdp sandbox-proxy 2>/dev/null || true

echo "[2/4] Creation du reseau Docker hdp-net..."
docker network rm hdp-net 2>/dev/null || true
docker network create --driver bridge hdp-net 2>/dev/null || true

echo "[3/4] Demarrage du conteneur sandbox-hdp..."
echo "      RAM allouee : 8 GB (Docker Desktop limite)"
echo "      Premiere boot : ~5 a 10 minutes pour demarrer les services HDP"

# Essential ports only. Each one is verified to be outside the Windows reserved
# port ranges (`netsh interface ipv4 show excludedportrange protocol=tcp`).
docker run -d --name sandbox-hdp \
    --hostname sandbox-hdp.hortonworks.com \
    --network hdp-net \
    --restart unless-stopped \
    --memory=8g \
    --cpus=4 \
    --privileged \
    -p 2222:22                                 \
    -p 4040:4040                               \
    -p 6080:6080                               \
    -p 8042:8042  -p 8080:8080  -p 8088:8088   \
    -p 8188:8188                               \
    -p 8443:8443                               \
    -p 10000:10000 -p 10001:10001              \
    -p 10015:10015 -p 10016:10016              \
    -p 11000:11000                             \
    -p 18080:18080                             \
    -p 19888:19888                             \
    -p 21000:21000                             \
    -p 50070:50070                             \
    -p 9995:9995                               \
    -v "${PROJECT_DIR}/data":/tmp/ashrae:rw                          \
    -v "${PROJECT_DIR}/scripts/hive":/tmp/hive_scripts:rw            \
    -v "${PROJECT_DIR}/scripts":/tmp/project_scripts:rw              \
    -v "${PROJECT_DIR}/notebooks":/tmp/project_notebooks:rw          \
    hortonworks/sandbox-hdp:3.0.1

echo "[4/4] Demarrage du conteneur sandbox-proxy..."
docker run -d --name sandbox-proxy \
    --network hdp-net \
    --restart unless-stopped \
    -p 81:80 \
    hortonworks/sandbox-proxy:1.0

echo ""
echo "============================================================"
echo " SANDBOX HDP LANCEE"
echo "============================================================"
echo "Patientez 5 a 10 minutes pour que les services Hadoop bootent."
echo ""
echo "Endpoints accessibles :"
echo "  Ambari (admin/admin)         : http://localhost:8080"
echo "  Hive HiveServer2 (Beeline)   : jdbc:hive2://localhost:10000"
echo "  HDFS NameNode UI             : http://localhost:50070"
echo "  YARN ResourceManager UI      : http://localhost:8088"
echo "  Spark History Server         : http://localhost:18080"
echo "  Apache Zeppelin              : http://localhost:9995"
echo "  Apache Ranger                : http://localhost:6080"
echo "  Apache Atlas                 : http://localhost:21000"
echo "  Container shell              : docker exec -it sandbox-hdp bash"
echo "  Direct SSH                   : ssh root@localhost -p 2222"
echo ""
echo "Identifiants par defaut (sandbox HDP 3.0.1) :"
echo "  Ambari Web UI : admin / admin (changement obligatoire au 1er login)"
echo "  Linux root    : root / hadoop  (a changer au 1er login)"
echo "============================================================"
echo ""
echo "Pour suivre le boot des services, lancer :"
echo "  docker logs -f sandbox-hdp"

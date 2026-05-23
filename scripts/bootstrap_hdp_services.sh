#!/bin/bash
# =============================================================================
# RE-BOOTSTRAP HDP SERVICES after Docker Desktop / sandbox container restart
# =============================================================================
# The HDP 3.0.1 sandbox image's systemd is half-broken on Docker Desktop WSL2.
# After every container restart, run this to re-create runtime dirs, start
# D-Bus, PostgreSQL, MySQL, Ambari Server, then trigger HDP services via
# Ambari REST API (raj_ops user — admin/admin is locked out by Spring's
# StandardPasswordEncoder).
#
# Usage : run INSIDE the container via :
#   docker exec sandbox-hdp bash /tmp/project_scripts/bootstrap_hdp_services.sh
# =============================================================================

set -e

echo "[1/6] runtime tmpfs dirs ..."
mkdir -p /run/dbus /run/lock /var/run/postgresql /var/run/mysqld /var/run/mariadb \
         /var/run/hadoop-hdfs /var/run/hadoop-yarn /var/run/hadoop-mapreduce \
         /var/run/hive /var/run/zookeeper /var/run/ambari-server /var/run/ambari-agent
chown postgres:postgres /var/run/postgresql 2>/dev/null || true
chown mysql:mysql /var/run/mysqld /var/run/mariadb 2>/dev/null || true
chown hdfs:hadoop /var/run/hadoop-hdfs 2>/dev/null || true
chown yarn:hadoop /var/run/hadoop-yarn 2>/dev/null || true
chown mapred:hadoop /var/run/hadoop-mapreduce 2>/dev/null || true
chown hive:hadoop /var/run/hive 2>/dev/null || true
chown zookeeper:hadoop /var/run/zookeeper 2>/dev/null || true

echo "[2/6] D-Bus daemon ..."
if ! pgrep -x dbus-daemon >/dev/null 2>&1; then
    /usr/bin/dbus-daemon --system --fork --print-address || true
fi

echo "[3/6] PostgreSQL 9.6 ..."
if ! ss -tln 2>/dev/null | grep -q ':5432'; then
    su - postgres -c "/usr/pgsql-9.6/bin/pg_ctl -D /var/lib/pgsql/9.6/data start -l /var/lib/pgsql/9.6/pg_start.log -w" || true
    sleep 3
fi

echo "[4/6] MySQL 5.7 ..."
if ! ss -tln 2>/dev/null | grep -q ':3306'; then
    su -s /bin/bash mysql -c "/usr/sbin/mysqld --defaults-file=/etc/my.cnf --daemonize" || true
    sleep 5
fi

echo "[5/6] ambari-agent ..."
/etc/init.d/ambari-agent start 2>&1 | tail -3 || true

echo "[6/6] ambari-server ..."
rm -f /var/run/ambari-server/ambari-server.pid 2>/dev/null
ambari-server start 2>&1 | tail -5

echo ""
echo "=========================================================="
echo " Bootstrap done. Waiting up to 60s for Ambari port 8080..."
echo "=========================================================="
for i in $(seq 1 60); do
    if curl -s -u raj_ops:raj_ops -o /dev/null http://localhost:8080/api/v1/clusters 2>/dev/null; then
        echo "  Ambari reachable after ${i}s"
        break
    fi
    sleep 1
done

echo ""
echo "Starting HDP services via Ambari REST (raj_ops) ..."
for svc in ZOOKEEPER HDFS YARN MAPREDUCE2 TEZ HIVE SPARK2 ZEPPELIN; do
    STATE=$(curl -s -u raj_ops:raj_ops "http://localhost:8080/api/v1/clusters/Sandbox/services/${svc}?fields=ServiceInfo/state" 2>/dev/null | \
            grep -oE '"state"\s*:\s*"[^"]+"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/')
    if [ "${STATE}" = "STARTED" ]; then
        echo "  ${svc}: STARTED (skipping)"
    else
        REQID=$(curl -s -u raj_ops:raj_ops -H "X-Requested-By: ambari" -X PUT \
            -d "{\"RequestInfo\":{\"context\":\"Restart ${svc}\"},\"Body\":{\"ServiceInfo\":{\"state\":\"STARTED\"}}}" \
            "http://localhost:8080/api/v1/clusters/Sandbox/services/${svc}" 2>/dev/null | \
            grep -oE '"id"\s*:\s*[0-9]+' | head -1 | grep -oE '[0-9]+')
        echo "  ${svc}: state=${STATE} → starting (request ${REQID})"
    fi
done

echo ""
echo "Use this command to watch progress :"
echo '  curl -s -u raj_ops:raj_ops "http://localhost:8080/api/v1/clusters/Sandbox/requests?fields=Requests/request_status,Requests/request_context,Requests/progress_percent" | python -m json.tool | head -50'

#!/usr/bin/env bash
# health.sh — one-shot HDP sandbox health check.
# Run from host: docker exec sandbox-hdp bash /tmp/project_scripts/health.sh

echo "=== HDP Sandbox health check ==="
echo "Date : $(date -Iseconds)"
echo

echo "[1] Ambari services state (raj_ops/raj_ops)"
for svc in HDFS YARN HIVE SPARK2 ZEPPELIN ZOOKEEPER TEZ MAPREDUCE2; do
  s=$(curl -s -u raj_ops:raj_ops "http://localhost:8080/api/v1/clusters/Sandbox/services/$svc?fields=ServiceInfo/state" 2>/dev/null \
        | grep -oP '"state"\s*:\s*"\K[^"]+')
  printf "  %-12s %s\n" "$svc" "${s:-DOWN}"
done

echo
echo "[2] HiveServer2 listening on :10000"
ss -tln 2>/dev/null | grep -q ":10000" && echo "  HS2  : UP" || echo "  HS2  : DOWN"

echo
echo "[3] Beeline ping (SHOW DATABASES + COUNT(*))"
beeline -u 'jdbc:hive2://localhost:10000' -n hive --silent=true -e \
  'USE energy_warehouse; SELECT COUNT(*) AS rows_loaded FROM fact_meter_readings;' 2>/dev/null \
  | tail -5

echo
echo "[4] Zeppelin reachable on :9995"
curl -s -o /dev/null -w "  Zeppelin HTTP : %{http_code}\n" http://localhost:9995

echo
echo "[5] HDFS NameNode reachable on :50070"
curl -s -o /dev/null -w "  NameNode HTTP : %{http_code}\n" http://localhost:50070

echo
echo "=== verdict ==="
echo "All services should report STARTED, HS2 UP, COUNT(*) = 20216100, HTTP 200."
echo "If anything is RED : re-run bootstrap_hdp_services.sh, then re-test."

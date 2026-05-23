#!/bin/bash
# =============================================================================
# COLLECT RESULTS — extracts numerical findings from the live pipeline
# =============================================================================
# Pulls from :
#   - Hive logs in /tmp/hive_logs/ inside sandbox-hdp
#   - Zeppelin notebook outputs (via JSON dump from REST API)
#   - Spark job metrics (parsed from notebook 1 output)
#
# Output : project/.pipeline_results.json
#
# Usage : bash scripts/collect_results.sh
# =============================================================================

set -e

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${PROJECT_ROOT}/.pipeline_results.json"
CONTAINER="${CONTAINER:-sandbox-hdp}"
ZEPPELIN_URL="${ZEPPELIN_URL:-http://localhost:9995}"

echo "=== Collecting Hive timing from /tmp/hive_logs/ in container ==="
docker exec "${CONTAINER}" bash -c "
ls /tmp/hive_logs/*.log 2>/dev/null | while read f; do
  name=\$(basename \$f .log)
  duration=\$(grep -oP 'Time taken: \K[0-9.]+ seconds' \$f | head -1 | awk '{print \$1}')
  echo \"\$name|\$duration\"
done
" 2>&1 | tee /tmp/hive_durations.txt || true

echo ""
echo "=== Collecting EXPLAIN sample outputs ==="
EXPLAIN_OUT=$(docker exec "${CONTAINER}" bash -c "
if [ -f /tmp/hive_logs/06_explain_analysis.log ]; then
  head -200 /tmp/hive_logs/06_explain_analysis.log | grep -E 'Plan|TableScan|EXPLAIN|partition|stage|reducer' | head -50
fi
" 2>&1 || true)

echo ""
echo "=== Listing Zeppelin notebooks ==="
NOTEBOOKS=$(curl -s "${ZEPPELIN_URL}/api/notebook" 2>&1 | head -100 || true)
echo "${NOTEBOOKS}" | head -20

cat > "${OUT}" <<EOF
{
  "collected_at": "$(date -Iseconds)",
  "hive_durations_seconds": $(awk -F'|' 'BEGIN{print "{"} {if($1 && $2){print "\""$1"\":"$2","}} END{print "\"_marker\":0}"}' /tmp/hive_durations.txt 2>/dev/null || echo '{}'),
  "explain_excerpt": $(printf '%s' "${EXPLAIN_OUT}" | head -c 3000 | python -c "import sys,json; print(json.dumps(sys.stdin.read()))" 2>/dev/null || echo '""'),
  "notebooks_index_excerpt": $(printf '%s' "${NOTEBOOKS}" | head -c 1500 | python -c "import sys,json; print(json.dumps(sys.stdin.read()))" 2>/dev/null || echo '""')
}
EOF

echo ""
echo "Written: ${OUT}"
cat "${OUT}" | head -30

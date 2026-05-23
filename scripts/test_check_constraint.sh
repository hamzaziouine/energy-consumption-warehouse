#!/usr/bin/env bash
# test_check_constraint.sh
#
# Attempts to add a real Hive CHECK constraint to fact_meter_readings,
# captures stdout/stderr and exit code, then writes the verdict to
#   /tmp/hive_logs/check_constraint_test.log
#
# Use case: respond to a jury question "you only have NOT NULL — why no CHECK?"
# Either the CHECK works (success), or HDP 3.0.1 rejects it (proof of
# the platform limitation — useful evidence to annexer to rapport).
#
# Run from host:
#   docker exec sandbox-hdp bash /tmp/project_scripts/test_check_constraint.sh
#
# Prerequisites: sandbox-hdp container UP, Hive services UP, fact_meter_readings
# exists in energy_warehouse database.

set +e   # we WANT to capture failure as evidence

OUT=/tmp/hive_logs/check_constraint_test.log
mkdir -p /tmp/hive_logs

{
  echo "=== Hive CHECK constraint feasibility test on HDP 3.0.1 ==="
  echo "Run date : $(date -Iseconds)"
  echo "Hive ver  : $(hive --version 2>/dev/null | head -1)"
  echo
  echo "--- Attempt 1: ENABLE NOVALIDATE NORELY ---"
  beeline -u "jdbc:hive2://localhost:10000" -n hive --silent=false -e \
    "USE energy_warehouse;
     ALTER TABLE fact_meter_readings
       ADD CONSTRAINT chk_meter_range
       CHECK (meter IN (0,1,2,3))
       ENABLE NOVALIDATE NORELY;" 2>&1
  rc1=$?
  echo "[exit code: $rc1]"
  echo

  echo "--- Attempt 2: DISABLE NOVALIDATE NORELY (less strict) ---"
  beeline -u "jdbc:hive2://localhost:10000" -n hive --silent=false -e \
    "USE energy_warehouse;
     ALTER TABLE fact_meter_readings
       ADD CONSTRAINT chk_meter_reading_nonneg
       CHECK (meter_reading >= 0)
       DISABLE NOVALIDATE NORELY;" 2>&1
  rc2=$?
  echo "[exit code: $rc2]"
  echo

  echo "--- Verification: list current constraints ---"
  beeline -u "jdbc:hive2://localhost:10000" -n hive --silent=true -e \
    "USE energy_warehouse;
     DESCRIBE EXTENDED fact_meter_readings;" 2>&1 | grep -i -E "constraint|check"
  echo

  echo "=== Verdict ==="
  if [ $rc1 -eq 0 ] || [ $rc2 -eq 0 ]; then
    echo "RESULT: CHECK constraint(s) ACCEPTED by HDP 3.0.1."
    echo "Action: update rapport §2.8 — keep CHECK if accepted, retire 'CHECK emulated via WHERE' caveat."
  else
    echo "RESULT: CHECK constraint REJECTED by HDP 3.0.1 (both attempts failed)."
    echo "Action: annexer ce log au rapport comme preuve de la limitation HDP 3.0.1."
    echo "Defense: 'Le code 'CONSTRAINT … CHECK …' n'est pas pleinement supporté par les patches HDP 3.0.1 disponibles en sandbox publique.'"
  fi
  echo "Log saved : $OUT"
} | tee "$OUT"

echo
echo "Cat the log : docker exec sandbox-hdp cat $OUT"
echo "Copy to host: docker cp sandbox-hdp:$OUT ."

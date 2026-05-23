#!/bin/bash
# =============================================================================
# BUNDLE SUBMISSION — produces 3 files for the Google Form
# =============================================================================
#   - code.zip     : entire project/ minus data CSVs, logs, node_modules,
#                    pdf-generator HTML intermediates, pull logs
#   - rapport.pdf  : copied to submission/
#   - slides.pdf   : copied to submission/
#
# Usage : bash scripts/bundle_submission.sh
# =============================================================================

set -e

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SUBMISSION_DIR="${PROJECT_ROOT}/submission"
CODE_ZIP="${SUBMISSION_DIR}/code.zip"

TEAM_TAG="Ziouine-Tamouh-Fazouane-Zatri"

echo "=========================================================="
echo " BUNDLING SUBMISSION"
echo "=========================================================="
echo "Project root  : ${PROJECT_ROOT}"
echo "Submission dir: ${SUBMISSION_DIR}"
echo ""

mkdir -p "${SUBMISSION_DIR}"

# Remove any old artefacts so we start clean
rm -f "${CODE_ZIP}" "${SUBMISSION_DIR}/rapport.pdf" "${SUBMISSION_DIR}/slides.pdf"

# Verify PDFs exist
if [ ! -f "${PROJECT_ROOT}/rapport/rapport.pdf" ]; then
    echo "ERROR : rapport.pdf missing. Run 'cd pdf-generator && node generate.js rapport' first."
    exit 1
fi
if [ ! -f "${PROJECT_ROOT}/rapport/slides.pdf" ]; then
    echo "ERROR : slides.pdf missing. Run 'cd pdf-generator && node generate.js slides' first."
    exit 1
fi

# Copy PDFs to submission/
cp "${PROJECT_ROOT}/rapport/rapport.pdf" "${SUBMISSION_DIR}/${TEAM_TAG}_rapport.pdf"
cp "${PROJECT_ROOT}/rapport/slides.pdf"  "${SUBMISSION_DIR}/${TEAM_TAG}_slides.pdf"

# Build code.zip
# Use a temp dir to avoid polluting the live project dir.
TMP_DIR="$(mktemp -d 2>/dev/null || mktemp -d -t bigdata)"
trap "rm -rf '${TMP_DIR}'" EXIT

cp -r "${PROJECT_ROOT}" "${TMP_DIR}/project"

# =============================================================================
# Exclude heavy + ephemeral + team-internal content from the zip
# =============================================================================
# 1. Heavy data
rm -rf "${TMP_DIR}/project/data"
rm -rf "${TMP_DIR}/project/submission"

# 2. PDF generation tooling (internal — prof only sees the rendered PDFs)
rm -rf "${TMP_DIR}/project/pdf-generator"

# 3. Internal tooling scripts NOT meant for the prof
#    Keep only the scripts that actually run the project pipeline.
rm -f "${TMP_DIR}/project/scripts/bundle_submission.sh"     # self
rm -f "${TMP_DIR}/project/scripts/collect_results.sh"       # internal
rm -f "${TMP_DIR}/project/scripts/fill_rapport.py"          # internal

# 4. Team-internal docs
rm -f "${TMP_DIR}/project/rapport/cheat_sheet.md"           # team-only soutenance prep

# 5. Local state + dotfiles
find "${TMP_DIR}/project" -name '.omc' -type d -exec rm -rf {} + 2>/dev/null
find "${TMP_DIR}/project" -name '.hdp_pull*' -delete 2>/dev/null
find "${TMP_DIR}/project" -name '.spark_setting*' -delete 2>/dev/null
find "${TMP_DIR}/project" -name '.nb_ids.env' -delete 2>/dev/null
find "${TMP_DIR}/project" -name '.pipeline_results.json' -delete 2>/dev/null

# 6. Path-mangled junk dirs created by MSYS Git Bash on the dev machine
find "${TMP_DIR}/project" -type d -name '*;C' -exec rm -rf {} + 2>/dev/null
find "${TMP_DIR}/project" -type d -name '*;rw' -exec rm -rf {} + 2>/dev/null

# 7. Empty leftover dirs (e.g. project/scripts/spark/ which we never populated)
find "${TMP_DIR}/project" -type d -empty -delete 2>/dev/null

# Place a minimal data/ stub with the README so reviewers know where to put CSVs
mkdir -p "${TMP_DIR}/project/data"
cp "${PROJECT_ROOT}/data/README.md" "${TMP_DIR}/project/data/README.md" 2>/dev/null || true

cd "${TMP_DIR}"
zip -r -q "${CODE_ZIP}" project/

cd "${PROJECT_ROOT}"

echo ""
echo "=== Submission package ==="
ls -lh "${SUBMISSION_DIR}/"

echo ""
echo "=== code.zip top-level contents ==="
unzip -l "${CODE_ZIP}" | head -30

echo ""
echo "Submit these 3 files to https://bit.ly/UIR-ESIN-4A-BigDataTech-Submission2026 :"
echo "  - $(basename "${CODE_ZIP}")"
echo "  - ${TEAM_TAG}_rapport.pdf"
echo "  - ${TEAM_TAG}_slides.pdf"

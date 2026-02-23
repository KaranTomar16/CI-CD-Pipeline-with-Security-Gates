#!/bin/bash
# ============================================================
# scripts/health-check.sh — Retry health check endpoint
# Usage: bash scripts/health-check.sh <URL> [MAX_RETRIES] [SLEEP_SECS]
# Returns: 0 on success, 1 on failure (used by CI and deploy scripts)
# ============================================================

set -euo pipefail

URL="${1:?Usage: health-check.sh <url> [max_retries] [sleep_secs]}"
MAX_RETRIES="${2:-12}"
SLEEP_SECS="${3:-5}"

echo "Health Check: ${URL}"
echo "Max Retries : ${MAX_RETRIES}"
echo "Sleep (sec) : ${SLEEP_SECS}"
echo "─────────────────────────────────────"

attempt=0
success=false

while [ "$attempt" -lt "$MAX_RETRIES" ]; do
  attempt=$((attempt + 1))
  echo -n "[$(date -u +%H:%M:%S)] Attempt ${attempt}/${MAX_RETRIES} — "

  HTTP_CODE=$(curl -s -o /tmp/health_response.json \
                   -w "%{http_code}" \
                   --connect-timeout 5 \
                   --max-time 10 \
                   "${URL}" 2>/dev/null || echo "000")

  if [ "$HTTP_CODE" = "200" ]; then
    STATUS=$(cat /tmp/health_response.json | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    print(d.get('status', 'unknown'))
except:
    print('ok')
" 2>/dev/null || echo "ok")
    echo "✅ HTTP ${HTTP_CODE} — status: ${STATUS}"
    success=true
    break
  else
    echo "❌ HTTP ${HTTP_CODE} — retrying in ${SLEEP_SECS}s..."
    sleep "${SLEEP_SECS}"
  fi
done

if [ "$success" = true ]; then
  echo "─────────────────────────────────────"
  echo "✅ Health check PASSED after ${attempt} attempt(s)"
  exit 0
else
  echo "─────────────────────────────────────"
  echo "❌ Health check FAILED after ${MAX_RETRIES} attempts"
  exit 1
fi

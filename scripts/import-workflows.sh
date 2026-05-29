#!/usr/bin/env bash
#
# Import all workflow JSON files into a running n8n instance.
#
# Usage:
#   ./scripts/import-workflows.sh                  # uses defaults
#   N8N_API_KEY=your-key ./scripts/import-workflows.sh
#
# Prerequisites:
#   - n8n must be running (docker compose up)
#   - An API key must be created in n8n:
#     Settings → API → Create API Key
#   - curl and jq must be installed

set -euo pipefail

N8N_BASE_URL="${N8N_BASE_URL:-http://localhost:5678}"
API_URL="${N8N_BASE_URL}/api/v1"

if [ -z "${N8N_API_KEY:-}" ]; then
  echo "Error: N8N_API_KEY is not set."
  echo "Create an API key in n8n: Settings → API → Create API Key"
  echo "Then run: N8N_API_KEY=your-key $0"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

imported=0
failed=0
skipped=0

echo "Importing workflows from: $REPO_ROOT"
echo "Target n8n instance:      $N8N_BASE_URL"
echo "---"

while IFS= read -r -d '' workflow_file; do
  rel_path="${workflow_file#"$REPO_ROOT"/}"
  name=$(jq -r '.name // "Unnamed"' "$workflow_file" 2>/dev/null)

  if [ "$name" = "null" ] || [ -z "$name" ]; then
    name="Unnamed"
  fi

  echo -n "Importing: $name ($rel_path) ... "

  response=$(curl -s -w "\n%{http_code}" \
    -X POST "$API_URL/workflows" \
    -H "X-N8N-API-KEY: $N8N_API_KEY" \
    -H "Content-Type: application/json" \
    -d @"$workflow_file" 2>&1) || true

  http_code=$(echo "$response" | tail -n1)
  body=$(echo "$response" | sed '$d')

  if [ "$http_code" = "200" ] || [ "$http_code" = "201" ]; then
    echo "OK"
    imported=$((imported + 1))
  elif echo "$body" | jq -e '.message' 2>/dev/null | grep -qi "duplicate\|already exists"; then
    echo "SKIPPED (already exists)"
    skipped=$((skipped + 1))
  else
    echo "FAILED (HTTP $http_code)"
    failed=$((failed + 1))
  fi
done < <(find "$REPO_ROOT" -name "workflow.json" -print0 | sort -z)

echo "---"
echo "Done. Imported: $imported | Skipped: $skipped | Failed: $failed"

#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <app-name>" >&2
  echo "Example: $0 billing-api" >&2
  exit 1
fi

APP_NAME="$1"

if [[ ! "$APP_NAME" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]]; then
  echo "Error: app name must be a valid DNS label (lowercase alphanumeric and hyphens, e.g. 'billing-api')." >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TEMPLATE="${REPO_ROOT}/templates/app-values.template.yaml"
TARGET_DIR="${REPO_ROOT}/apps/${APP_NAME}"
TARGET_FILE="${TARGET_DIR}/values.yaml"

if [[ -e "${TARGET_FILE}" ]]; then
  echo "Error: ${TARGET_FILE} already exists." >&2
  exit 1
fi

mkdir -p "${TARGET_DIR}"
sed "s/__APP_NAME__/${APP_NAME}/g" "${TEMPLATE}" > "${TARGET_FILE}"

echo "Created ${TARGET_FILE}"
echo "Next steps:"
echo "  1. Edit ${TARGET_FILE} (set image.repository, image.tag, ingress, secrets)"
echo "  2. Preview locally: helm template ${APP_NAME} charts/app -f cluster/values-cluster.yaml -f apps/${APP_NAME}/values.yaml"
echo "  3. Commit and push to main -> ArgoCD will automatically deploy '${APP_NAME}'"

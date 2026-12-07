#!/usr/bin/env bash
# Build the dashboard image, push it to the Snowflake image repository, upload the
# service spec and create-or-upgrade the SPCS service.
#
# Requires: docker, Snowflake CLI (`snow`) with a working connection.
#   SNOW_CONNECTION  name of the connection in ~/.snowflake/config.toml (default: your default)
#   IMAGE_TAG        image tag to deploy (default: timestamp)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONN_ARGS=()
[[ -n "${SNOW_CONNECTION:-}" ]] && CONN_ARGS=(--connection "$SNOW_CONNECTION")
ROLE=MEDALLION_APP_ROLE
IMAGE_NAME=medallion-dashboard
IMAGE_TAG="${IMAGE_TAG:-$(date +%Y%m%d-%H%M%S)}"

snow_sql() { snow sql ${CONN_ARGS[@]+"${CONN_ARGS[@]}"} --role "$ROLE" --warehouse MEDALLION_WH -q "$1"; }

# Encrypted private key: snow reads the passphrase from PRIVATE_KEY_PASSPHRASE.
# Prompt for it (hidden) if it isn't already set, and export it so every snow call sees it.
if [[ -z "${PRIVATE_KEY_PASSPHRASE:-}" && -t 0 ]]; then
  read -rsp "Private key passphrase: " PRIVATE_KEY_PASSPHRASE; echo
  export PRIVATE_KEY_PASSPHRASE
fi

echo "==> Checking Snowflake connection"
if ! CONN_OUT=$(snow connection test ${CONN_ARGS[@]+"${CONN_ARGS[@]}"} 2>&1); then
  echo "$CONN_OUT" >&2
  echo "Snowflake connection failed (SNOW_CONNECTION=${SNOW_CONNECTION:-<default>})" >&2
  exit 1
fi

echo "==> Resolving image repository URL"
REPO_URL=$(snow sql ${CONN_ARGS[@]+"${CONN_ARGS[@]}"} --role "$ROLE" --format json \
  -q "SHOW IMAGE REPOSITORIES IN SCHEMA MEDALLION_DB.APP" \
  | python3 -c 'import json,sys; rows=json.load(sys.stdin); rows=rows[-1] if rows and isinstance(rows[0], list) else rows; print([r for r in rows if r["name"]=="IMAGES"][0]["repository_url"])')
REGISTRY="${REPO_URL%%/*}"
IMAGE="$REPO_URL/$IMAGE_NAME:$IMAGE_TAG"
echo "    $IMAGE"

echo "==> Logging docker in to $REGISTRY"
snow spcs image-registry login ${CONN_ARGS[@]+"${CONN_ARGS[@]}"} --role "$ROLE"

echo "==> Building (linux/amd64 - SPCS requires it, even on Apple Silicon)"
docker build --platform linux/amd64 -t "$IMAGE" "$ROOT/app"

echo "==> Pushing"
docker push "$IMAGE"

echo "==> Rendering + uploading service spec"
BUILD_DIR="$ROOT/build"; mkdir -p "$BUILD_DIR"
sed "s/\${IMAGE_TAG}/$IMAGE_TAG/g" "$ROOT/app/spec/service_spec.template.yaml" > "$BUILD_DIR/service_spec.yaml"
snow stage copy ${CONN_ARGS[@]+"${CONN_ARGS[@]}"} --role "$ROLE" "$BUILD_DIR/service_spec.yaml" @MEDALLION_DB.APP.SPECS --overwrite

echo "==> Creating or upgrading the service"
EXISTS=$(snow sql ${CONN_ARGS[@]+"${CONN_ARGS[@]}"} --role "$ROLE" --format json \
  -q "SHOW SERVICES LIKE 'DASHBOARD_SVC' IN SCHEMA MEDALLION_DB.APP" \
  | python3 -c 'import json,sys; rows=json.load(sys.stdin); rows=rows[-1] if rows and isinstance(rows[0], list) else rows; print(len(rows))')
if [[ "$EXISTS" == "0" ]]; then
  snow_sql "CREATE SERVICE MEDALLION_DB.APP.DASHBOARD_SVC
              IN COMPUTE POOL MEDALLION_POOL
              FROM @MEDALLION_DB.APP.SPECS SPECIFICATION_FILE = 'service_spec.yaml'
              QUERY_WAREHOUSE = MEDALLION_WH MIN_INSTANCES = 1 MAX_INSTANCES = 1;"
  snow_sql "GRANT SERVICE ROLE MEDALLION_DB.APP.DASHBOARD_SVC!ALL_ENDPOINTS_USAGE TO ROLE MEDALLION_VIEWER;"
else
  snow_sql "ALTER SERVICE MEDALLION_DB.APP.DASHBOARD_SVC FROM @MEDALLION_DB.APP.SPECS SPECIFICATION_FILE = 'service_spec.yaml';"
fi

echo "==> Done. Status / URL (the endpoint can take a few minutes to provision):"
snow_sql "SELECT SYSTEM\$GET_SERVICE_STATUS('MEDALLION_DB.APP.DASHBOARD_SVC');"
snow_sql "SHOW ENDPOINTS IN SERVICE MEDALLION_DB.APP.DASHBOARD_SVC;"

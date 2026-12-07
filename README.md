# Medallion on Snowflake: dbt + React/FastAPI on Snowpark Container Services

Everything runs inside Snowflake:

```
 dbt/seeds/*.csv ──dbt seed──▶ RAW ──▶ BRONZE ──▶ SILVER ──▶ GOLD ◀── SELECT ── FastAPI ─┐
 (dummy messy data)            landing  as-is +   cleaned,   marts                (SPCS)    │ same
                                        audit     typed,                                     │ container
                                        cols      de-duped                       React UI ◀─┘
          └──────────── dbt Projects on Snowflake (EXECUTE DBT PROJECT, nightly TASK) ───┘
```

| Layer  | Schema | Models | What happens |
|--------|--------|--------|--------------|
| Raw    | `RAW`    | `raw_customers`, `raw_products`, `raw_orders`, `raw_order_items` (seeds) | All-text landing data. In production this is COPY INTO / Snowpipe. |
| Bronze | `BRONZE` | `brz_*` (incremental, append-only) | Values untouched + `_ingested_at_ts`, `_row_hash`, `_source_relation`, `_dbt_invocation_id`, `_bronze_loaded_at`. |
| Silver | `SILVER` | `slv_customers`, `slv_products`, `slv_orders`, `slv_order_items` | Dedupe (latest ingest wins), CDC collapse, type casting, country/segment/status standardization, quarantine of orphan orders and invalid quantities. 20+ tests. |
| Gold   | `GOLD`   | `fct_orders`, `fct_order_lines`, `dim_customers`, `dim_products`, `agg_daily_sales`, `pipeline_layer_stats` | Business-ready facts, dimensions and aggregates. **The only schema the web app can read.** |

The dummy data (`data/generate_dummy_data.py`, deterministic) is deliberately messy: duplicate re-ingests, `"usa"/"U.S."/"United States"`, three date formats, `"$86.75"`, `"10%"` vs `"0.1"`, `0`/`-1` quantities, null customer IDs. That gives Silver real cleaning work to do. It covers about 800 customers, 52 products and 8,000 orders from Jan 2025 to Nov 2026.

## Repo layout

```
data/generate_dummy_data.py      # regenerates dbt/seeds/*.csv
dbt/                             # dbt project (works locally AND as a Snowflake DBT PROJECT)
  dbt_project.yml  profiles.yml
  seeds/  macros/  models/{bronze,silver,gold}/
app/
  backend/      FastAPI (reads GOLD only; serves the built UI)
  frontend/     React + Vite + Recharts
  Dockerfile    multi-stage: node build → python:3.11-slim
  spec/service_spec.template.yaml   SPCS service spec
snowflake/
  01_setup.sql       roles, warehouse, DB/schemas, compute pool, image repo (ACCOUNTADMIN)
  02_dbt.sql         run dbt in Snowflake + nightly task
  03_service.sql     create/inspect the service, grant access
  99_cost_control.sql suspend / resume / teardown
scripts/deploy.sh    build → push → upload spec → create/upgrade service
Makefile             shortcuts for all of the above
```

---

## Deployment guide

### 0. Prerequisites

- A Snowflake account where **Snowpark Container Services** is available (most commercial AWS/Azure/GCP regions; trial accounts have limits on compute pools). You need `ACCOUNTADMIN` once, for setup.
- **Docker Desktop** (images must be built for `linux/amd64`. The script handles this on Apple Silicon.)
- **Snowflake CLI** ≥ 3.x: `brew install snowflake-cli` (or `pipx install snowflake-cli`)
- Configure a CLI connection, then test it:
  ```bash
  snow connection add            # account = <orgname>-<accountname>, your user, auth method
  snow connection test
  ```
  If you have several connections, `export SNOW_CONNECTION=<name>` and every `make` target and the deploy script will use it.

### 1. Create the Snowflake objects (once)

```bash
make setup         # = snow sql --role ACCOUNTADMIN -f snowflake/01_setup.sql
```

This creates:
- roles `MEDALLION_ADMIN` (dbt / data owner), `MEDALLION_APP_ROLE` (service owner, GOLD read-only) and `MEDALLION_VIEWER` (dashboard users), all granted to you
- warehouse `MEDALLION_WH` (XS, 60s auto-suspend)
- `MEDALLION_DB` with schemas `RAW`, `BRONZE`, `SILVER`, `GOLD`, `OPS`, `APP`
- compute pool `MEDALLION_POOL` (`CPU_X64_XS`, 1 node), image repository `MEDALLION_DB.APP.IMAGES` and stage `MEDALLION_DB.APP.SPECS`

You can also paste the file into a Snowsight SQL worksheet instead.

### 2. Deploy and run dbt inside Snowflake

```bash
make dbt-deploy    # snow dbt deploy MEDALLION_DBT --source dbt --database MEDALLION_DB --schema OPS ...
make dbt-build     # EXECUTE DBT PROJECT MEDALLION_DB.OPS.MEDALLION_DBT ARGS='build --target prod'
```

`dbt build` loads the seeds into RAW, then builds bronze, silver and gold and runs every test. Then open `snowflake/02_dbt.sql` in Snowsight and run the rest: the sanity queries, plus the `DBT_NIGHTLY_BUILD` task (06:00 UTC).

**Snowsight-only alternative:** go to *Projects → Workspaces → Create → From Git repository* (or upload the `dbt/` folder). Open the workspace, pick profile `prod`, click **Run → Build**, then **Deploy** it as `MEDALLION_DB.OPS.MEDALLION_DBT`.

**Local dbt Core alternative:** `pip install dbt-snowflake`, export `SNOWFLAKE_ACCOUNT/USER/PASSWORD` (or `SNOWFLAKE_AUTHENTICATOR=externalbrowser`), then `cd dbt && dbt build --profiles-dir .`.

> The project deliberately has **no `packages.yml`**. Running `dbt deps` inside Snowflake needs an external access integration, and nothing here needs one.

### 3. Build, push and start the web app

```bash
make deploy        # = ./scripts/deploy.sh
```

The script:
1. looks up the repository URL (`<org>-<acct>.registry.snowflakecomputing.com/medallion_db/app/images`)
2. runs `snow spcs image-registry login` so Docker can push
3. runs `docker build --platform linux/amd64`, then `docker push` with a timestamp tag
4. renders `service_spec.yaml` with that tag and uploads it to `@MEDALLION_DB.APP.SPECS`
5. on the first run, `CREATE SERVICE … QUERY_WAREHOUSE = MEDALLION_WH` and grants `ALL_ENDPOINTS_USAGE` to `MEDALLION_VIEWER`. On later runs, `ALTER SERVICE … FROM @SPECS` (rolling upgrade).

The first start pulls the image and provisions the endpoint, which takes about 3–5 minutes:

```bash
make status        # wait for "status":"READY"
make url           # ingress_url column → open https://<ingress_url> in a browser
make logs          # container stdout/stderr
```

You log in with your Snowflake credentials. SPCS ingress authenticates the user and passes the name to the app in the `Sf-Context-Current-User` header (shown top-right in the dashboard).

**Manual equivalent** (no script):
```bash
snow spcs image-registry login
REPO=$(snow spcs image-registry url)/medallion_db/app/images
docker build --platform linux/amd64 -t $REPO/medallion-dashboard:v1 app
docker push $REPO/medallion-dashboard:v1
sed 's/${IMAGE_TAG}/v1/' app/spec/service_spec.template.yaml > build/service_spec.yaml
snow stage copy build/service_spec.yaml @MEDALLION_DB.APP.SPECS --overwrite --role MEDALLION_APP_ROLE
# then run snowflake/03_service.sql
```

### 4. Give other people access

```sql
USE ROLE ACCOUNTADMIN;
GRANT ROLE MEDALLION_VIEWER TO USER some_analyst;
```

If a user gets a 403 or a login loop at the URL, make sure the role holding the service role is their **default role**, or set `ALTER USER some_analyst SET DEFAULT_SECONDARY_ROLES = ('ALL');`.

### 5. Day-2 operations

| Task | Command |
|------|---------|
| Ship a code change | `make deploy` (new tag → `ALTER SERVICE`) |
| Change dbt models | `make dbt-deploy && make dbt-build` (the nightly task picks it up automatically after deploy) |
| Regenerate dummy data | `make data`, then `make dbt-deploy`, then run `build --full-refresh` once (bronze is append-only) |
| Pause spend | run `snowflake/99_cost_control.sql`. **A compute pool bills while it is active or idle.** |
| Check what the app sees | `SELECT * FROM MEDALLION_DB.GOLD.PIPELINE_LAYER_STATS;` |

---

## How the app authenticates (no secrets in the image)

- **Inside SPCS:** Snowflake mounts an OAuth token at `/snowflake/session/token` and injects `SNOWFLAKE_HOST`/`SNOWFLAKE_ACCOUNT`. `app/backend/db.py` connects with `authenticator="oauth"` **as the service's owner role** (`MEDALLION_APP_ROLE`), which can only `SELECT` from GOLD. It re-reads the token on every reconnect because Snowflake rotates it.
- **Locally:** set `SNOWFLAKE_CONNECTION_NAME` (an entry in `~/.snowflake/connections.toml`) or the `SNOWFLAKE_*` vars from `.env.example`.

API queries are anchored to the **latest order date in the data**, not today, so the demo never looks stale. Results are cached for 120 s (`CACHE_TTL_SECONDS`), because GOLD only changes when dbt runs.

## Local development

```bash
# terminal 1: API against your Snowflake (reads GOLD)
cp .env.example .env   # fill in, then: set -a; source .env; set +a
make local-api         # http://localhost:8080/docs

# terminal 2: hot-reloading UI
make local-ui          # http://localhost:5173 (proxies /api → :8080)

# or the exact production image:
make docker-local
```

## API

| Endpoint | Source |
|----------|--------|
| `GET /api/health` | readiness probe (no Snowflake call) |
| `GET /api/me`, `GET /api/meta` | ingress user, data range, last dbt refresh |
| `GET /api/kpis?days=90` | `fct_orders`, current vs previous period |
| `GET /api/sales/trend?days=` | `agg_daily_sales` (daily ≤120d, else weekly) |
| `GET /api/sales/channels`, `/countries`, `/categories` | `agg_daily_sales`, `fct_orders`, `fct_order_lines` |
| `GET /api/products/top?days=&limit=` | `fct_order_lines` |
| `GET /api/orders/status`, `/api/orders/recent` | `fct_orders` |
| `GET /api/customers/tiers` | `dim_customers` |
| `GET /api/pipeline` | `pipeline_layer_stats` |

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `exec format error` in service logs | The image was built for arm64. Rebuild with `--platform linux/amd64`. |
| Service stuck `PENDING` | `DESCRIBE COMPUTE POOL MEDALLION_POOL;`. The pool may still be `STARTING`, or it is suspended (`ALTER COMPUTE POOL … RESUME`). |
| API returns `Object 'MEDALLION_DB.GOLD.FCT_ORDERS' does not exist or not authorized` | dbt hasn't built gold yet (step 2), or the future grants from `01_setup.sql` weren't applied. Run `GRANT SELECT ON ALL TABLES IN SCHEMA MEDALLION_DB.GOLD TO ROLE MEDALLION_APP_ROLE;`. |
| `No active warehouse` | `QUERY_WAREHOUSE` was missing on the service, or `MEDALLION_APP_ROLE` lacks `USAGE` on `MEDALLION_WH`. |
| `CREATE SERVICE` fails on the public endpoint | `GRANT BIND SERVICE ENDPOINT ON ACCOUNT TO ROLE MEDALLION_APP_ROLE;` |
| Empty `ingress_url` | It's still provisioning. Wait 1–3 minutes after `READY`. |

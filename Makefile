# Convenience targets. Set SNOW_CONNECTION=<name> to pick a Snowflake CLI connection.
CONN := $(if $(SNOW_CONNECTION),--connection $(SNOW_CONNECTION),)

.PHONY: data setup dbt-deploy dbt-build deploy status logs url local-api local-ui docker-local

data:            ## regenerate the dummy raw CSVs into dbt/seeds
	python3 data/generate_dummy_data.py

setup:           ## one-time account objects (needs ACCOUNTADMIN)
	snow sql $(CONN) --role ACCOUNTADMIN -f snowflake/01_setup.sql

dbt-deploy:      ## upload dbt/ as a DBT PROJECT object in MEDALLION_DB.OPS
	snow dbt deploy MEDALLION_DBT $(CONN) --source dbt --database MEDALLION_DB --schema OPS --role MEDALLION_ADMIN --warehouse MEDALLION_WH

dbt-build:       ## run dbt build inside Snowflake
	snow sql $(CONN) --role MEDALLION_ADMIN --warehouse MEDALLION_WH \
	  -q "EXECUTE DBT PROJECT MEDALLION_DB.OPS.MEDALLION_DBT ARGS = 'build --target prod'"

deploy:          ## build + push image, create/upgrade the SPCS service
	./scripts/deploy.sh

status:
	snow sql $(CONN) --role MEDALLION_APP_ROLE -q "SELECT SYSTEM\$$GET_SERVICE_STATUS('MEDALLION_DB.APP.DASHBOARD_SVC')"

logs:
	snow sql $(CONN) --role MEDALLION_APP_ROLE -q "SELECT SYSTEM\$$GET_SERVICE_LOGS('MEDALLION_DB.APP.DASHBOARD_SVC', 0, 'dashboard', 200)"

url:
	snow sql $(CONN) --role MEDALLION_APP_ROLE -q "SHOW ENDPOINTS IN SERVICE MEDALLION_DB.APP.DASHBOARD_SVC"

local-api:       ## run FastAPI locally against Snowflake (uses SNOWFLAKE_CONNECTION_NAME or SNOWFLAKE_* vars)
	cd app && pip install -q -r backend/requirements.txt && uvicorn backend.main:app --reload --port 8080

local-ui:        ## Vite dev server on :5173, proxying /api to :8080
	cd app/frontend && npm install && npm run dev

docker-local:    ## run the production image locally
	docker build -t medallion-dashboard:local app
	docker run --rm -p 8080:8080 --env-file .env medallion-dashboard:local

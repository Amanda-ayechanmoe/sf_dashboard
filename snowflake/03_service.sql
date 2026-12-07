-- ============================================================================
--  03_service.sql  -  create / inspect the dashboard service.
--  Prerequisites: image pushed to MEDALLION_DB.APP.IMAGES and the rendered
--  spec uploaded to @MEDALLION_DB.APP.SPECS (scripts/deploy.sh does both).
-- ============================================================================
USE ROLE MEDALLION_APP_ROLE;
USE WAREHOUSE MEDALLION_WH;
USE SCHEMA MEDALLION_DB.APP;

-- create (first time)
CREATE SERVICE IF NOT EXISTS DASHBOARD_SVC
    IN COMPUTE POOL MEDALLION_POOL
    FROM @SPECS
    SPECIFICATION_FILE = 'service_spec.yaml'
    QUERY_WAREHOUSE = MEDALLION_WH
    MIN_INSTANCES = 1
    MAX_INSTANCES = 1
    COMMENT = 'Medallion sales dashboard (React + FastAPI)';

-- upgrade (after pushing a new image + uploading a new spec)
-- ALTER SERVICE DASHBOARD_SVC FROM @SPECS SPECIFICATION_FILE = 'service_spec.yaml';

-- status: wait for READY (first start pulls the image; a few minutes)
SELECT SYSTEM$GET_SERVICE_STATUS('DASHBOARD_SVC');
SHOW SERVICE CONTAINERS IN SERVICE DASHBOARD_SVC;

-- the public URL (ingress_url column) - open it in a browser with https://
SHOW ENDPOINTS IN SERVICE DASHBOARD_SVC;

-- logs from the container
SELECT SYSTEM$GET_SERVICE_LOGS('DASHBOARD_SVC', 0, 'dashboard', 200);

-- let dashboard users in
GRANT SERVICE ROLE MEDALLION_DB.APP.DASHBOARD_SVC!ALL_ENDPOINTS_USAGE TO ROLE MEDALLION_VIEWER;
-- e.g. GRANT ROLE MEDALLION_VIEWER TO USER some_analyst;

-- ============================================================================
--  02_dbt.sql  -  run the dbt project INSIDE Snowflake (dbt Projects on Snowflake)
--  Prerequisite: the project object exists. Create it with ONE of:
--    a) Snowflake CLI (from repo root):
--         snow dbt deploy MEDALLION_DBT --source dbt --database MEDALLION_DB --schema OPS --role MEDALLION_ADMIN
--    b) Snowsight > Projects > Workspaces > "From Git repository" (or upload the
--       dbt/ folder), open dbt_project.yml, then "Deploy" to MEDALLION_DB.OPS.
-- ============================================================================
USE ROLE MEDALLION_ADMIN;
USE WAREHOUSE MEDALLION_WH;
USE SCHEMA MEDALLION_DB.OPS;

SHOW DBT PROJECTS IN SCHEMA MEDALLION_DB.OPS;

-- First full build: seeds (RAW) -> bronze -> silver -> gold, with all tests.
EXECUTE DBT PROJECT MEDALLION_DB.OPS.MEDALLION_DBT ARGS = 'build --target prod';

-- Sanity checks
SELECT layer, model_name, row_count FROM MEDALLION_DB.GOLD.PIPELINE_LAYER_STATS ORDER BY 1, 2;
SELECT order_month, SUM(net_revenue) AS revenue
FROM MEDALLION_DB.GOLD.FCT_ORDERS GROUP BY 1 ORDER BY 1;

-- Nightly refresh at 06:00 UTC. Seeds are excluded: in production RAW is fed by
-- COPY INTO / Snowpipe and bronze picks up new rows incrementally.
CREATE OR REPLACE TASK MEDALLION_DB.OPS.DBT_NIGHTLY_BUILD
    WAREHOUSE = MEDALLION_WH
    SCHEDULE = 'USING CRON 0 6 * * * UTC'
AS
    EXECUTE DBT PROJECT MEDALLION_DB.OPS.MEDALLION_DBT ARGS = 'build --exclude resource_type:seed --target prod';

ALTER TASK MEDALLION_DB.OPS.DBT_NIGHTLY_BUILD RESUME;
-- EXECUTE TASK MEDALLION_DB.OPS.DBT_NIGHTLY_BUILD;   -- run it now, on demand

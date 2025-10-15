
--****SNOWFLAKE Script for DBT or any other ETL Tools************

-- ---------------------------------------------------
-- Step 1: Create Database
-- ---------------------------------------------------
CREATE DATABASE DEMO;

-- Use schema
USE SCHEMA DEMO.PUBLIC;

-- ---------------------------------------------------
-- Step 2: Create Internal Stage
-- ---------------------------------------------------

CREATE OR REPLACE STAGE mystage_json
  FILE_FORMAT = (TYPE = JSON);

-- ---------------------------------------------------
-- Step 3: Upload JSON Files into Snowflake internal  Stage using SnowSQL
-- --------------------------------------------------- 
  
PUT file://C:\Users\anvi\OneDrive\Documents\Resume\Prasant\Documents\Source\* 
    @mystage_json 
    AUTO_COMPRESS = TRUE;
-- ---------------------------------------------------
-- Step 4: Create JSON File Format
-- (STRIP_OUTER_ARRAY ensures each object in a JSON array
-- is treated as a separate row)
-- ---------------------------------------------------
CREATE OR REPLACE FILE FORMAT my_json_format
  TYPE = JSON
  STRIP_OUTER_ARRAY = TRUE;

-- ---------------------------------------------------
-- Step 5: Verify Files in Stage
-- (Assumes files already uploaded to @mystage_json)
-- ---------------------------------------------------
LIST @mystage_json;

-- ---------------------------------------------------
-- Step 6: Create Target Table
-- (Single VARIANT column to hold semi-structured JSON)
-- ---------------------------------------------------
CREATE OR REPLACE TABLE raw_ctgov_studies (
    data VARIANT
);

-- ---------------------------------------------------
-- Step 7: Load Data into Table
-- (force = true reloads data if already loaded)
-- ---------------------------------------------------
COPY INTO raw_ctgov_studies
FROM @mystage_json
FILE_FORMAT = my_json_format;

-- ---------------------------------------------------
-- Step 8: Quick Data Check
-- ---------------------------------------------------
SELECT * 
FROM raw_ctgov_studies
LIMIT 10;

-- Optional: Truncate table if needed
-- TRUNCATE TABLE raw_ctgov_studies;

-- ---------------------------------------------------
-- Step 9: Extract JSON Fields
-- Example: Access nested attributes inside protocolSection
-- ---------------------------------------------------

-- Get protocolSection as a whole
SELECT 
    DATA:"protocolSection"::VARIANT AS protocol_section
FROM raw_ctgov_studies
LIMIT 10;

-- ---------------------------------------------------
-- Step 10: Create Data Mart table "dw_raw_ctgov_studies"  by select  nctId not null values (Not null Constraint)
-- ---------------------------------------------------

CREATE OR REPLACE TABLE dw_raw_ctgov_studies AS
SELECT DISTINCT
    -- Unique trial identifier
    DATA:"protocolSection"."identificationModule"."nctId"::STRING       AS nctId,    
    -- Flattened phase values (Phase 2, Phase 3, etc.)
    phase.value::STRING                                                  AS phases,    
    -- Sponsor classification (e.g., Industry, NIH, Other)
    DATA:"protocolSection"."sponsorCollaboratorsModule"."leadSponsor"."class"::STRING AS sponsor_class,    
    -- Latest status of the trial (Recruiting, Completed, etc.)
    DATA:"protocolSection"."statusModule"."overallStatus"::STRING        AS latest_overall_status,    
    -- Date when results were first submitted
    DATA:"protocolSection"."statusModule"."resultsFirstSubmitDate"::STRING AS resultsFirstSubmitDate
FROM raw_ctgov_studies,
     -- Flatten the phases array so each element becomes a separate row
     LATERAL FLATTEN(input => DATA:"protocolSection"."designModule"."phases") AS phase
-- Ensure only valid records with NCT ID are included
WHERE DATA:"protocolSection"."identificationModule"."nctId"::STRING IS NOT NULL;

--********************************
-- Data Modelling Analytics Query

-- =========================================================
-- Step 1: Count of Trials That Ended Early
-- (TERMINATED, WITHDRAWN, SUSPENDED)
-- =========================================================
SELECT 
    latest_overall_status AS Trial_ended_Early, 
    COUNT(*) AS Cnt
FROM dw_raw_ctgov_studies
WHERE latest_overall_status IN ('TERMINATED', 'WITHDRAWN', 'SUSPENDED')
GROUP BY latest_overall_status;


-- =========================================================
-- Step 2: Count of Closed Trials
-- (COMPLETED trials only)
-- =========================================================
SELECT 
    latest_overall_status AS Closed_Trials, 
    COUNT(*) AS Cnt
FROM dw_raw_ctgov_studies
WHERE latest_overall_status = 'COMPLETED'
GROUP BY latest_overall_status;


-- =========================================================
-- Step 3: Portion (Percentage) of Early Stopped Trials
-- Using CTE for clarity
-- =========================================================
WITH Cte_stopped_trial AS (
    SELECT 
        '1' AS id, 
        COUNT(*) AS stopped_trial_Cnt
    FROM dw_raw_ctgov_studies
    WHERE latest_overall_status IN ('TERMINATED', 'WITHDRAWN', 'SUSPENDED')
),
Cte_total_cnt AS (
    SELECT 
        '1' AS id, 
        COUNT(*) AS total_cnt
    FROM dw_raw_ctgov_studies
)
SELECT 
    'Early_stopped-trials' AS Metric,
    ROUND((stopped_trial_Cnt / total_cnt) * 100, 2) AS stopped_percentage
FROM Cte_stopped_trial A
INNER JOIN Cte_total_cnt B
    ON A.id = B.id;

-- ==



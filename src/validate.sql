-- =============================================
-- DATA VALIDATION AND QUALITY CHECKS
-- LiveOnNY OPO Analytics Project
-- =============================================
-- Purpose: Comprehensive data quality validation rules
-- Author: Allen Xu
-- Date: 2026-01-21
-- Target Platform: SQL Server (T-SQL compatible)
--
-- Validation Categories:
-- 1. Null/Missing Value Checks
-- 2. Duplicate Key Checks
-- 3. Range and Business Rule Checks
-- 4. Referential Integrity Checks
-- 5. Temporal Consistency Checks
-- 6. Cross-Table Reconciliation Checks
-- =============================================

USE LiveOnNY_OPO_Analytics;
GO

-- =============================================
-- VALIDATION RULE DEFINITIONS
-- =============================================
-- Populate the Data Quality Rules table

-- Clear existing rules (for re-runability)
TRUNCATE TABLE stg.Data_Quality_Rules;
GO

-- Rule 1: Check for NULL in critical business key fields
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('NULL_CHECK_Overview_National_Year', 'Year should not be NULL in Overview_National', 'stg.Overview_National', 'Year', 'NULL_CHECK',
 'SELECT COUNT(*) FROM stg.Overview_National WHERE Year IS NULL', 'CRITICAL'),

('NULL_CHECK_Overview_National_Organ', 'Organ should not be NULL in Overview_National', 'stg.Overview_National', 'Organ', 'NULL_CHECK',
 'SELECT COUNT(*) FROM stg.Overview_National WHERE Organ IS NULL', 'CRITICAL'),

('NULL_CHECK_OPO_POTR_Year', 'Year should not be NULL in OPO_POTR', 'stg.OPO_POTR', 'Year', 'NULL_CHECK',
 'SELECT COUNT(*) FROM stg.OPO_POTR WHERE Year IS NULL', 'CRITICAL'),

('NULL_CHECK_OPO_POTR_OPO', 'OPO Name should not be NULL in OPO_POTR', 'stg.OPO_POTR', 'OPO_Name_State', 'NULL_CHECK',
 'SELECT COUNT(*) FROM stg.OPO_POTR WHERE OPO_Name_State IS NULL', 'CRITICAL');
GO

-- Rule 2: Check for negative values in count fields
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('RANGE_CHECK_Deceased_Donors_Negative', 'Deceased donors count should not be negative', 'stg.Overview_National', 'Deceased_Organ_Donors_Recovered', 'RANGE_CHECK',
 'SELECT COUNT(*) FROM stg.Overview_National WHERE Deceased_Organ_Donors_Recovered < 0', 'CRITICAL'),

('RANGE_CHECK_Living_Donors_Negative', 'Living donors count should not be negative', 'stg.Overview_National', 'Living_Organ_Donors_Recovered', 'RANGE_CHECK',
 'SELECT COUNT(*) FROM stg.Overview_National WHERE Living_Organ_Donors_Recovered < 0', 'CRITICAL'),

('RANGE_CHECK_Transplants_Negative', 'Transplant counts should not be negative', 'stg.Overview_National', 'Deceased_Donor_Transplant_Recipients', 'RANGE_CHECK',
 'SELECT COUNT(*) FROM stg.Overview_National WHERE Deceased_Donor_Transplant_Recipients < 0 OR Living_Donor_Transplant_Recipients < 0', 'CRITICAL');
GO

-- Rule 3: Check for invalid percentage values (0-100 range)
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('RANGE_CHECK_POTR_Invalid', 'POTR should be between 0 and 100', 'stg.OPO_POTR', 'Procured_Organ_Transplant_Rate', 'RANGE_CHECK',
 'SELECT COUNT(*) FROM stg.OPO_POTR WHERE Procured_Organ_Transplant_Rate < 0 OR Procured_Organ_Transplant_Rate > 100', 'CRITICAL'),

('RANGE_CHECK_Graft_Survival_Invalid', 'Graft survival percentage should be between 0 and 100', 'stg.OTC_Outcome_Measures', 'Pct_Functioning_Graft_30_Days', 'RANGE_CHECK',
 'SELECT COUNT(*) FROM stg.OTC_Outcome_Measures WHERE Pct_Functioning_Graft_30_Days < 0 OR Pct_Functioning_Graft_30_Days > 100 OR Pct_Functioning_Graft_1_Year < 0 OR Pct_Functioning_Graft_1_Year > 100', 'CRITICAL'),

('RANGE_CHECK_Patient_Survival_Invalid', 'Patient survival percentage should be between 0 and 100', 'stg.OTC_Outcome_Measures', 'Pct_Patients_Alive_30_Days', 'RANGE_CHECK',
 'SELECT COUNT(*) FROM stg.OTC_Outcome_Measures WHERE Pct_Patients_Alive_30_Days < 0 OR Pct_Patients_Alive_30_Days > 100 OR Pct_Patients_Alive_1_Year < 0 OR Pct_Patients_Alive_1_Year > 100', 'CRITICAL');
GO

-- Rule 4: Check for duplicate primary keys
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('DUPLICATE_CHECK_Overview_National', 'No duplicate Year-Organ combinations in Overview_National', 'stg.Overview_National', 'Year, Organ', 'DUPLICATE_CHECK',
 'SELECT COUNT(*) FROM (SELECT Year, Organ, COUNT(*) as cnt FROM stg.Overview_National GROUP BY Year, Organ HAVING COUNT(*) > 1) AS dupes', 'CRITICAL'),

('DUPLICATE_CHECK_OPO_POTR', 'No duplicate Year-OPO-Organ combinations in OPO_POTR', 'stg.OPO_POTR', 'Year, OPO_Name_State, Organ', 'DUPLICATE_CHECK',
 'SELECT COUNT(*) FROM (SELECT Year, OPO_Name_State, Organ, COUNT(*) as cnt FROM stg.OPO_POTR GROUP BY Year, OPO_Name_State, Organ HAVING COUNT(*) > 1) AS dupes', 'CRITICAL'),

('DUPLICATE_CHECK_OTC_Outcomes', 'No duplicate Center-Type-Organ combinations in OTC_Outcome_Measures', 'stg.OTC_Outcome_Measures', 'OTC_Name_State, Type, Organ_Transplanted', 'DUPLICATE_CHECK',
 'SELECT COUNT(*) FROM (SELECT OTC_Name_State, Type, Organ_Transplanted, COUNT(*) as cnt FROM stg.OTC_Outcome_Measures GROUP BY OTC_Name_State, Type, Organ_Transplanted HAVING COUNT(*) > 1) AS dupes', 'CRITICAL');
GO

-- Rule 5: Business logic checks - registrations should >= candidates
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('BUSINESS_RULE_Registrations_GT_Candidates', 'Registrations should be >= Candidates (one candidate can have multiple registrations)', 'stg.Overview_National', 'Registrations_Added, Candidates_Added', 'BUSINESS_RULE',
 'SELECT COUNT(*) FROM stg.Overview_National WHERE Registrations_Added < Candidates_Added', 'WARNING');
GO

-- Rule 6: Temporal consistency - Year should be within expected range
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('TEMPORAL_CHECK_Year_Range_National', 'Year should be between 2020 and current year', 'stg.Overview_National', 'Year', 'RANGE_CHECK',
 'SELECT COUNT(*) FROM stg.Overview_National WHERE Year < 2020 OR Year > YEAR(GETDATE())', 'CRITICAL'),

('TEMPORAL_CHECK_Year_Range_OPO', 'Year should be between 2020 and current year', 'stg.OPO_POTR', 'Year', 'RANGE_CHECK',
 'SELECT COUNT(*) FROM stg.OPO_POTR WHERE Year < 2020 OR Year > YEAR(GETDATE())', 'CRITICAL');
GO

-- Rule 7: Data completeness checks
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('COMPLETENESS_CHECK_Overview_National', 'Check data completeness for Overview_National critical fields', 'stg.Overview_National', 'multiple', 'COMPLETENESS_CHECK',
 'SELECT (SELECT COUNT(*) FROM stg.Overview_National WHERE Deceased_Organ_Donors_Recovered IS NULL) + (SELECT COUNT(*) FROM stg.Overview_National WHERE Deceased_Donor_Transplant_Recipients IS NULL)', 'WARNING');
GO

-- Rule 8: Cross-table reconciliation - National totals should match sum of state-level
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('RECONCILIATION_National_vs_State_Transplants', 'National transplant totals should approximately match sum of state totals (within 5% tolerance)', 'stg.Overview_National, stg.Overview_State', 'multiple', 'RECONCILIATION',
 'SELECT CASE WHEN ABS(national_total - state_total) / NULLIF(national_total, 0) > 0.05 THEN 1 ELSE 0 END FROM (SELECT SUM(Deceased_Donor_Transplant_Recipients) as national_total FROM stg.Overview_National WHERE Organ = ''All'') n CROSS JOIN (SELECT SUM(Counts) as state_total FROM stg.Overview_State WHERE Statistics_Type = ''Number of deceased donor organ transplant recipients'' AND Organ = ''All'') s', 'WARNING');
GO

-- Rule 9: Referential integrity - State codes should be valid US state codes
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('REFERENTIAL_CHECK_State_Codes', 'State codes should be valid 2-letter US state codes', 'stg.Overview_State', 'State_Of_Residence_Code', 'REFERENTIAL_INTEGRITY',
 'SELECT COUNT(*) FROM stg.Overview_State WHERE LEN(State_Of_Residence_Code) <> 2 OR State_Of_Residence_Code NOT LIKE ''[A-Z][A-Z]''', 'CRITICAL');
GO

-- Rule 10: Format checks - County FIPS should be 5 digits
INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
VALUES
('FORMAT_CHECK_County_FIPS', 'County FIPS should be exactly 5 digits', 'stg.OPO_Service_Area_County', 'County_FIPS', 'FORMAT_CHECK',
 'SELECT COUNT(*) FROM stg.OPO_Service_Area_County WHERE LEN(County_FIPS) <> 5 OR County_FIPS NOT LIKE ''[0-9][0-9][0-9][0-9][0-9]''', 'CRITICAL');
GO

PRINT 'Data Quality Rules loaded: ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO

-- =============================================
-- VALIDATION EXECUTION PROCEDURE
-- =============================================
-- Procedure to execute all active validation rules and log exceptions

IF OBJECT_ID('stg.usp_Execute_Data_Quality_Checks', 'P') IS NOT NULL
    DROP PROCEDURE stg.usp_Execute_Data_Quality_Checks;
GO

CREATE PROCEDURE stg.usp_Execute_Data_Quality_Checks
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @rule_id INT;
    DECLARE @rule_name VARCHAR(100);
    DECLARE @rule_sql VARCHAR(MAX);
    DECLARE @table_name VARCHAR(100);
    DECLARE @severity VARCHAR(20);
    DECLARE @violation_count INT;
    DECLARE @execution_sql NVARCHAR(MAX);

    DECLARE rule_cursor CURSOR FOR
        SELECT rule_id, rule_name, rule_sql, table_name, severity
        FROM stg.Data_Quality_Rules
        WHERE is_active = 1
        ORDER BY severity DESC, rule_id; -- Execute CRITICAL rules first

    OPEN rule_cursor;
    FETCH NEXT FROM rule_cursor INTO @rule_id, @rule_name, @rule_sql, @table_name, @severity;

    PRINT '=== Data Quality Validation Report ===';
    PRINT 'Execution Time: ' + CONVERT(VARCHAR(30), GETDATE(), 120);
    PRINT '';

    WHILE @@FETCH_STATUS = 0
    BEGIN
        -- Execute the validation rule
        SET @execution_sql = N'SELECT @count_out = (' + @rule_sql + N')';

        BEGIN TRY
            EXEC sp_executesql @execution_sql, N'@count_out INT OUTPUT', @count_out = @violation_count OUTPUT;

            -- Log result
            IF @violation_count > 0
            BEGIN
                PRINT '[' + @severity + '] ' + @rule_name + ': ' + CAST(@violation_count AS VARCHAR(10)) + ' violations found in ' + @table_name;

                -- Insert into exceptions table
                INSERT INTO stg.Data_Quality_Exceptions (rule_id, table_name, primary_key_values, exception_detail)
                VALUES (@rule_id, @table_name, 'Multiple records', CAST(@violation_count AS VARCHAR(10)) + ' records violated rule: ' + @rule_name);
            END
            ELSE
            BEGIN
                PRINT '[PASS] ' + @rule_name + ': No violations';
            END
        END TRY
        BEGIN CATCH
            PRINT '[ERROR] ' + @rule_name + ': Failed to execute - ' + ERROR_MESSAGE();
        END CATCH

        FETCH NEXT FROM rule_cursor INTO @rule_id, @rule_name, @rule_sql, @table_name, @severity;
    END

    CLOSE rule_cursor;
    DEALLOCATE rule_cursor;

    PRINT '';
    PRINT '=== Validation Complete ===';
END
GO

-- =============================================
-- DETAILED VALIDATION QUERIES
-- =============================================
-- These queries can be run individually for detailed analysis

-- Validation Query 1: Overview of data completeness by table
PRINT '=== DATA COMPLETENESS SUMMARY ===';
GO

SELECT
    'Overview_National' AS table_name,
    COUNT(*) AS total_rows,
    SUM(CASE WHEN Year IS NULL THEN 1 ELSE 0 END) AS null_year,
    SUM(CASE WHEN Organ IS NULL THEN 1 ELSE 0 END) AS null_organ,
    SUM(CASE WHEN Deceased_Organ_Donors_Recovered IS NULL THEN 1 ELSE 0 END) AS null_deceased_donors,
    SUM(CASE WHEN Deceased_Donor_Transplant_Recipients IS NULL THEN 1 ELSE 0 END) AS null_deceased_transplants
FROM stg.Overview_National;
GO

-- Validation Query 2: Year coverage check
PRINT '=== YEAR COVERAGE CHECK ===';
GO

SELECT
    'Overview_National' AS table_name,
    MIN(Year) AS min_year,
    MAX(Year) AS max_year,
    COUNT(DISTINCT Year) AS distinct_years
FROM stg.Overview_National

UNION ALL

SELECT
    'OPO_POTR' AS table_name,
    MIN(Year) AS min_year,
    MAX(Year) AS max_year,
    COUNT(DISTINCT Year) AS distinct_years
FROM stg.OPO_POTR;
GO

-- Validation Query 3: Organ type consistency check
PRINT '=== ORGAN TYPE CONSISTENCY ===';
GO

SELECT DISTINCT Organ, COUNT(*) AS record_count
FROM stg.Overview_National
GROUP BY Organ
ORDER BY Organ;
GO

-- Validation Query 4: State code validation
PRINT '=== STATE CODE VALIDATION ===';
GO

SELECT State_Of_Residence_Code, State_Of_Residence_Name, COUNT(*) AS record_count
FROM stg.Overview_State
WHERE LEN(State_Of_Residence_Code) <> 2
GROUP BY State_Of_Residence_Code, State_Of_Residence_Name;
GO

-- Validation Query 5: POTR range check details
PRINT '=== POTR RANGE CHECK DETAILS ===';
GO

SELECT
    Year,
    OPO_Name_State,
    Organ,
    Procured_Organ_Transplant_Rate,
    CASE
        WHEN Procured_Organ_Transplant_Rate < 50 THEN 'LOW (<50%)'
        WHEN Procured_Organ_Transplant_Rate BETWEEN 50 AND 85 THEN 'MEDIUM (50-85%)'
        WHEN Procured_Organ_Transplant_Rate > 85 THEN 'HIGH (>85%)'
        ELSE 'NULL'
    END AS potr_category
FROM stg.OPO_POTR
WHERE Procured_Organ_Transplant_Rate IS NOT NULL
ORDER BY Procured_Organ_Transplant_Rate;
GO

-- Validation Query 6: Outcome measures range check
PRINT '=== OUTCOME MEASURES VALIDATION ===';
GO

SELECT
    OTC_Name_State,
    Organ_Transplanted,
    Pct_Functioning_Graft_30_Days,
    Pct_Functioning_Graft_1_Year,
    Pct_Patients_Alive_30_Days,
    Pct_Patients_Alive_1_Year,
    CASE
        WHEN Pct_Patients_Alive_30_Days < 95 THEN 'CONCERN'
        WHEN Pct_Patients_Alive_1_Year < 90 THEN 'CONCERN'
        ELSE 'OK'
    END AS quality_flag
FROM stg.OTC_Outcome_Measures
WHERE Pct_Patients_Alive_30_Days IS NOT NULL
ORDER BY Pct_Patients_Alive_30_Days;
GO

-- Validation Query 7: Waitlist mortality rate calculation and validation
PRINT '=== WAITLIST MORTALITY VALIDATION ===';
GO

SELECT
    Transplant_Center_State,
    Organ_Type,
    Died AS died_on_waitlist,
    (Transferred_To_Another_Center + Received_Living_Donor_Transplant +
     Received_Deceased_Donor_Transplant + Died + Received_Transplant_Elsewhere +
     Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons) AS total_removals,
    CASE
        WHEN (Transferred_To_Another_Center + Received_Living_Donor_Transplant +
              Received_Deceased_Donor_Transplant + Died + Received_Transplant_Elsewhere +
              Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons) > 0
        THEN CAST(Died AS FLOAT) /
             (Transferred_To_Another_Center + Received_Living_Donor_Transplant +
              Received_Deceased_Donor_Transplant + Died + Received_Transplant_Elsewhere +
              Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons) * 100
        ELSE NULL
    END AS waitlist_mortality_rate_pct
FROM stg.Waitlist_OTC_Removal_Reasons
WHERE Died > 0
ORDER BY waitlist_mortality_rate_pct DESC;
GO

-- =============================================
-- RECONCILIATION REPORT
-- =============================================
-- Compare national totals to sum of state-level data

PRINT '=== NATIONAL VS STATE RECONCILIATION ===';
GO

SELECT
    n.Year,
    n.Organ,
    n.Deceased_Donor_Transplant_Recipients AS national_deceased_transplants,
    s.state_deceased_transplants,
    ABS(n.Deceased_Donor_Transplant_Recipients - ISNULL(s.state_deceased_transplants, 0)) AS difference,
    CASE
        WHEN n.Deceased_Donor_Transplant_Recipients > 0 THEN
            CAST(ABS(n.Deceased_Donor_Transplant_Recipients - ISNULL(s.state_deceased_transplants, 0)) AS FLOAT) /
            n.Deceased_Donor_Transplant_Recipients * 100
        ELSE NULL
    END AS pct_difference
FROM stg.Overview_National n
LEFT JOIN (
    SELECT
        Year,
        Organ,
        SUM(Counts) AS state_deceased_transplants
    FROM stg.Overview_State
    WHERE Statistics_Type = 'Number of deceased donor organ transplant recipients'
    GROUP BY Year, Organ
) s ON n.Year = s.Year AND n.Organ = s.Organ
ORDER BY n.Year, n.Organ;
GO

-- =============================================
-- EXECUTION INSTRUCTION
-- =============================================
-- To run all validations, execute:
-- EXEC stg.usp_Execute_Data_Quality_Checks;
-- =============================================

PRINT '';
PRINT 'Data validation script loaded successfully.';
PRINT 'To execute all validation rules, run: EXEC stg.usp_Execute_Data_Quality_Checks;';
GO

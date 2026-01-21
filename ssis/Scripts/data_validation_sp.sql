-- =============================================
-- DATA VALIDATION STORED PROCEDURE
-- =============================================
-- Purpose: Execute all data quality rules and log exceptions
-- Called by: Validate_Data.dtsx
-- Author: Allen Xu
-- Date: 2026-01-21
-- =============================================

USE LiveOnNY_OPO_Analytics;
GO

-- =============================================
-- STEP 1: Seed Data Quality Rules
-- =============================================
-- This ensures all validation rules are defined in the reference table

CREATE OR ALTER PROCEDURE stg.usp_Seed_Data_Quality_Rules
AS
BEGIN
    SET NOCOUNT ON;
    
    -- Only insert if rules don't exist
    IF NOT EXISTS (SELECT 1 FROM stg.Data_Quality_Rules)
    BEGIN
        -- NULL CHECK RULES (CRITICAL)
        INSERT INTO stg.Data_Quality_Rules (rule_name, rule_description, table_name, column_name, rule_type, rule_sql, severity)
        VALUES 
        ('NULL_CHECK_Overview_National_Year', 'Year cannot be NULL', 'stg.Overview_National', 'Year', 'NULL_CHECK', 'SELECT * FROM stg.Overview_National WHERE Year IS NULL', 'CRITICAL'),
        ('NULL_CHECK_Overview_National_Organ', 'Organ cannot be NULL', 'stg.Overview_National', 'Organ', 'NULL_CHECK', 'SELECT * FROM stg.Overview_National WHERE Organ IS NULL OR Organ = ''''', 'CRITICAL'),
        ('NULL_CHECK_OPO_POTR_Year', 'Year cannot be NULL', 'stg.OPO_POTR', 'Year', 'NULL_CHECK', 'SELECT * FROM stg.OPO_POTR WHERE Year IS NULL', 'CRITICAL'),
        ('NULL_CHECK_OPO_POTR_OPO', 'OPO Name cannot be NULL', 'stg.OPO_POTR', 'OPO_Name_State', 'NULL_CHECK', 'SELECT * FROM stg.OPO_POTR WHERE OPO_Name_State IS NULL', 'CRITICAL'),
        ('NULL_CHECK_OTC_Outcomes_Center', 'Center cannot be NULL', 'stg.OTC_Outcome_Measures', 'OTC_Name_State', 'NULL_CHECK', 'SELECT * FROM stg.OTC_Outcome_Measures WHERE OTC_Name_State IS NULL', 'CRITICAL'),
        
        -- RANGE CHECK RULES (WARNING)
        ('RANGE_CHECK_Year_Valid', 'Year must be between 2000 and 2030', 'stg.Overview_National', 'Year', 'RANGE_CHECK', 'SELECT * FROM stg.Overview_National WHERE Year < 2000 OR Year > 2030', 'WARNING'),
        ('RANGE_CHECK_POTR_Rate', 'POTR Rate must be 0-100%', 'stg.OPO_POTR', 'Procured_Organ_Transplant_Rate', 'RANGE_CHECK', 'SELECT * FROM stg.OPO_POTR WHERE Procured_Organ_Transplant_Rate < 0 OR Procured_Organ_Transplant_Rate > 100', 'WARNING'),
        ('RANGE_CHECK_Survival_30Day', '30-day survival rate must be 0-100%', 'stg.OTC_Outcome_Measures', 'Pct_Patients_Alive_30_Days', 'RANGE_CHECK', 'SELECT * FROM stg.OTC_Outcome_Measures WHERE Pct_Patients_Alive_30_Days < 0 OR Pct_Patients_Alive_30_Days > 100', 'WARNING'),
        ('RANGE_CHECK_Survival_1Year', '1-year survival rate must be 0-100%', 'stg.OTC_Outcome_Measures', 'Pct_Patients_Alive_1_Year', 'RANGE_CHECK', 'SELECT * FROM stg.OTC_Outcome_Measures WHERE Pct_Patients_Alive_1_Year < 0 OR Pct_Patients_Alive_1_Year > 100', 'WARNING'),
        
        -- BUSINESS RULE CHECKS (INFO/WARNING)
        ('BIZ_RULE_Registrations_GTE_Candidates', 'Registrations should be >= Candidates (a person can register multiple times)', 'stg.Overview_National', NULL, 'BUSINESS_RULE', 'SELECT * FROM stg.Overview_National WHERE Registrations_Added < Candidates_Added', 'INFO'),
        ('BIZ_RULE_30Day_GTE_1Year_Survival', '30-day survival should be >= 1-year survival', 'stg.OTC_Outcome_Measures', NULL, 'BUSINESS_RULE', 'SELECT * FROM stg.OTC_Outcome_Measures WHERE Pct_Patients_Alive_30_Days < Pct_Patients_Alive_1_Year AND Pct_Patients_Alive_30_Days IS NOT NULL AND Pct_Patients_Alive_1_Year IS NOT NULL', 'WARNING'),
        
        -- DUPLICATE CHECK RULES (CRITICAL)
        ('DUP_CHECK_Overview_National', 'No duplicate Year+Organ combinations', 'stg.Overview_National', NULL, 'DUPLICATE_CHECK', 'SELECT Year, Organ, COUNT(*) AS cnt FROM stg.Overview_National GROUP BY Year, Organ HAVING COUNT(*) > 1', 'CRITICAL'),
        ('DUP_CHECK_OPO_POTR', 'No duplicate Year+OPO+Organ combinations', 'stg.OPO_POTR', NULL, 'DUPLICATE_CHECK', 'SELECT Year, OPO_Name_State, Organ, COUNT(*) AS cnt FROM stg.OPO_POTR GROUP BY Year, OPO_Name_State, Organ HAVING COUNT(*) > 1', 'CRITICAL'),
        
        -- REFERENTIAL INTEGRITY (WARNING for staging)
        ('REF_INT_Valid_Organ', 'Organ should be a known value', 'stg.OPO_POTR', 'Organ', 'REFERENTIAL_INTEGRITY', 'SELECT DISTINCT Organ FROM stg.OPO_POTR WHERE Organ NOT IN (''Heart'', ''Kidney'', ''Liver'', ''Lung'', ''Pancreas'', ''Kidney-Pancreas'', ''All'')', 'WARNING'),
        ('REF_INT_Valid_State', 'State code should be valid 2-letter code', 'stg.Overview_State', 'State_Of_Residence_Code', 'REFERENTIAL_INTEGRITY', 'SELECT DISTINCT State_Of_Residence_Code FROM stg.Overview_State WHERE LEN(State_Of_Residence_Code) != 2', 'WARNING');
        
        PRINT 'Data quality rules seeded: ' + CAST(@@ROWCOUNT AS VARCHAR) + ' rules created';
    END
    ELSE
    BEGIN
        PRINT 'Data quality rules already exist. Skipping seed.';
    END
END;
GO

-- Seed the rules
EXEC stg.usp_Seed_Data_Quality_Rules;
GO

-- =============================================
-- STEP 2: Main Validation Stored Procedure
-- =============================================

CREATE OR ALTER PROCEDURE stg.usp_Execute_Data_Quality_Checks
    @LoadID INT = NULL,
    @FailOnCritical BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    
    -- If no LoadID provided, use current timestamp as reference
    DECLARE @LoadStartTime DATETIME2 = ISNULL(
        (SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID),
        DATEADD(MINUTE, -5, GETDATE())
    );
    
    DECLARE @RuleID INT;
    DECLARE @RuleName VARCHAR(100);
    DECLARE @RuleSQL VARCHAR(MAX);
    DECLARE @TableName VARCHAR(100);
    DECLARE @Severity VARCHAR(20);
    DECLARE @ExceptionCount INT;
    DECLARE @TotalCritical INT = 0;
    DECLARE @TotalWarning INT = 0;
    DECLARE @TotalInfo INT = 0;
    DECLARE @TotalRulesExecuted INT = 0;
    
    PRINT '======================================';
    PRINT 'DATA QUALITY VALIDATION REPORT';
    PRINT 'Execution Time: ' + CONVERT(VARCHAR, GETDATE(), 120);
    PRINT '======================================';
    PRINT '';
    
    -- Cursor through all active rules
    DECLARE rule_cursor CURSOR FOR
    SELECT rule_id, rule_name, rule_sql, table_name, severity
    FROM stg.Data_Quality_Rules
    WHERE is_active = 1
    ORDER BY 
        CASE severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END,
        rule_name;
    
    OPEN rule_cursor;
    FETCH NEXT FROM rule_cursor INTO @RuleID, @RuleName, @RuleSQL, @TableName, @Severity;
    
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @TotalRulesExecuted = @TotalRulesExecuted + 1;
        
        BEGIN TRY
            -- Execute the validation rule and capture violations
            -- For simple rules, use dynamic SQL to count violations
            DECLARE @CountSQL NVARCHAR(MAX);
            
            -- Check if rule is a duplicate check (returns grouped data)
            IF CHARINDEX('GROUP BY', @RuleSQL) > 0
            BEGIN
                SET @CountSQL = 'SELECT @cnt = COUNT(*) FROM (' + @RuleSQL + ') AS dups';
            END
            ELSE
            BEGIN
                SET @CountSQL = 'SELECT @cnt = COUNT(*) FROM (' + @RuleSQL + ') AS violations';
            END
            
            EXEC sp_executesql @CountSQL, N'@cnt INT OUTPUT', @cnt = @ExceptionCount OUTPUT;
            
            -- Log result
            IF @ExceptionCount = 0
            BEGIN
                PRINT '[PASS] ' + @RuleName + ': No violations';
            END
            ELSE
            BEGIN
                -- Log exceptions to the exception table
                DECLARE @InsertSQL NVARCHAR(MAX);
                
                -- For duplicate checks
                IF CHARINDEX('GROUP BY', @RuleSQL) > 0
                BEGIN
                    -- Insert summary record for duplicates
                    INSERT INTO stg.Data_Quality_Exceptions (
                        rule_id, table_name, primary_key_values, exception_detail
                    )
                    SELECT 
                        @RuleID,
                        @TableName,
                        'DUPLICATE_GROUP',
                        'Found ' + CAST(@ExceptionCount AS VARCHAR) + ' duplicate group(s)';
                END
                ELSE
                BEGIN
                    -- For row-level checks, we'll log a summary
                    INSERT INTO stg.Data_Quality_Exceptions (
                        rule_id, table_name, primary_key_values, exception_detail
                    )
                    VALUES (
                        @RuleID,
                        @TableName,
                        'BATCH_VIOLATION',
                        'Found ' + CAST(@ExceptionCount AS VARCHAR) + ' row(s) violating rule'
                    );
                END
                
                -- Print with appropriate severity icon
                IF @Severity = 'CRITICAL'
                BEGIN
                    PRINT '[FAIL] ' + @RuleName + ': ' + CAST(@ExceptionCount AS VARCHAR) + ' violation(s) - CRITICAL';
                    SET @TotalCritical = @TotalCritical + @ExceptionCount;
                END
                ELSE IF @Severity = 'WARNING'
                BEGIN
                    PRINT '[WARN] ' + @RuleName + ': ' + CAST(@ExceptionCount AS VARCHAR) + ' violation(s)';
                    SET @TotalWarning = @TotalWarning + @ExceptionCount;
                END
                ELSE
                BEGIN
                    PRINT '[INFO] ' + @RuleName + ': ' + CAST(@ExceptionCount AS VARCHAR) + ' violation(s)';
                    SET @TotalInfo = @TotalInfo + @ExceptionCount;
                END
            END
        END TRY
        BEGIN CATCH
            PRINT '[ERROR] ' + @RuleName + ': Rule execution failed - ' + ERROR_MESSAGE();
        END CATCH
        
        FETCH NEXT FROM rule_cursor INTO @RuleID, @RuleName, @RuleSQL, @TableName, @Severity;
    END
    
    CLOSE rule_cursor;
    DEALLOCATE rule_cursor;
    
    -- Summary
    PRINT '';
    PRINT '======================================';
    PRINT 'VALIDATION SUMMARY';
    PRINT '======================================';
    PRINT 'Rules Executed: ' + CAST(@TotalRulesExecuted AS VARCHAR);
    PRINT 'Critical Failures: ' + CAST(@TotalCritical AS VARCHAR);
    PRINT 'Warnings: ' + CAST(@TotalWarning AS VARCHAR);
    PRINT 'Info: ' + CAST(@TotalInfo AS VARCHAR);
    PRINT '';
    
    -- Determine overall pass/fail
    IF @TotalCritical > 0 AND @FailOnCritical = 1
    BEGIN
        PRINT 'STATUS: FAILED - Critical data quality issues detected';
        RAISERROR('Data quality validation failed: %d critical errors found', 16, 1, @TotalCritical);
    END
    ELSE IF @TotalCritical > 0
    BEGIN
        PRINT 'STATUS: PASSED WITH WARNINGS - Critical issues exist but FailOnCritical=0';
    END
    ELSE
    BEGIN
        PRINT 'STATUS: PASSED';
    END
    
    PRINT '======================================';
    
    -- Return summary for SSIS to capture
    SELECT 
        @TotalRulesExecuted AS TotalRulesExecuted,
        @TotalCritical AS CriticalFailures,
        @TotalWarning AS WarningCount,
        @TotalInfo AS InfoCount,
        @TotalRulesExecuted - @TotalCritical - @TotalWarning - @TotalInfo AS PassedCount,
        CASE 
            WHEN @TotalCritical > 0 AND @FailOnCritical = 1 THEN 'FAILED'
            WHEN @TotalCritical > 0 THEN 'PASSED_WITH_WARNINGS'
            ELSE 'PASSED'
        END AS ValidationStatus;
END;
GO

-- =============================================
-- STEP 3: Quick Validation Check (for debugging)
-- =============================================

CREATE OR ALTER PROCEDURE stg.usp_Quick_Validation_Check
AS
BEGIN
    SET NOCOUNT ON;
    
    PRINT 'Quick validation check for debugging...';
    PRINT '';
    
    -- Check row counts
    SELECT 'stg.Overview_National' AS table_name, COUNT(*) AS row_count FROM stg.Overview_National
    UNION ALL SELECT 'stg.OPO_POTR', COUNT(*) FROM stg.OPO_POTR
    UNION ALL SELECT 'stg.OTC_Outcome_Measures', COUNT(*) FROM stg.OTC_Outcome_Measures;
    
    -- Check for obvious issues
    PRINT '';
    PRINT 'Sample NULL checks:';
    SELECT 'Overview_National NULL Years' AS check_name, COUNT(*) AS issues FROM stg.Overview_National WHERE Year IS NULL;
    SELECT 'OPO_POTR NULL OPOs' AS check_name, COUNT(*) AS issues FROM stg.OPO_POTR WHERE OPO_Name_State IS NULL;
    
    -- Check for data quality exceptions
    PRINT '';
    PRINT 'Recent DQ Exceptions:';
    SELECT TOP 10
        r.rule_name,
        r.severity,
        e.primary_key_values,
        e.exception_detail,
        e.exception_timestamp
    FROM stg.Data_Quality_Exceptions e
    JOIN stg.Data_Quality_Rules r ON e.rule_id = r.rule_id
    ORDER BY e.exception_timestamp DESC;
END;
GO

PRINT 'Data validation stored procedures created successfully';
GO

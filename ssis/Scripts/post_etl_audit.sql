-- =============================================
-- POST-ETL AUDIT SCRIPT
-- =============================================
-- Purpose: Update load history and generate execution summary
-- Called by: Master_Control.dtsx (SQL Task - Post Execute)
-- Author: Allen Xu
-- Date: 2026-01-21
-- =============================================

USE LiveOnNY_OPO_Analytics;
GO

-- =============================================
-- STORED PROCEDURE: Update Load Completion
-- =============================================
CREATE OR ALTER PROCEDURE stg.usp_Complete_ETL_Load
    @LoadID INT,
    @FinalStatus VARCHAR(20) = 'SUCCESS',
    @ErrorMessage VARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    DECLARE @RowCounts TABLE (
        table_name VARCHAR(100),
        row_count INT
    );
    
    -- Collect row counts from all staging tables
    INSERT INTO @RowCounts (table_name, row_count)
    SELECT 'stg.Overview_National', COUNT(*) FROM stg.Overview_National
    UNION ALL
    SELECT 'stg.Overview_State', COUNT(*) FROM stg.Overview_State
    UNION ALL
    SELECT 'stg.Donor_Demographics', COUNT(*) FROM stg.Donor_Demographics
    UNION ALL
    SELECT 'stg.OPO_POTR', COUNT(*) FROM stg.OPO_POTR
    UNION ALL
    SELECT 'stg.OPO_Service_Area_County', COUNT(*) FROM stg.OPO_Service_Area_County
    UNION ALL
    SELECT 'stg.Waitlist_Candidate_Registration', COUNT(*) FROM stg.Waitlist_Candidate_Registration
    UNION ALL
    SELECT 'stg.Waitlist_OTC_Transplant_Rate', COUNT(*) FROM stg.Waitlist_OTC_Transplant_Rate
    UNION ALL
    SELECT 'stg.Waitlist_OTC_Removal_Reasons', COUNT(*) FROM stg.Waitlist_OTC_Removal_Reasons
    UNION ALL
    SELECT 'stg.Recipient_Demographics', COUNT(*) FROM stg.Recipient_Demographics
    UNION ALL
    SELECT 'stg.OTC_Transplants_Demographics', COUNT(*) FROM stg.OTC_Transplants_Demographics
    UNION ALL
    SELECT 'stg.OTC_Outcome_Measures', COUNT(*) FROM stg.OTC_Outcome_Measures;
    
    -- Calculate totals
    DECLARE @TotalRowsInserted INT = (SELECT SUM(row_count) FROM @RowCounts);
    DECLARE @TablesLoaded INT = (SELECT COUNT(*) FROM @RowCounts WHERE row_count > 0);
    
    -- Get error/rejection counts
    DECLARE @RowsRejected INT = (
        SELECT COUNT(*) FROM stg.ETL_Error_Rows 
        WHERE error_timestamp >= (
            SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID
        )
    );
    
    DECLARE @DQExceptions INT = (
        SELECT COUNT(*) FROM stg.Data_Quality_Exceptions 
        WHERE exception_timestamp >= (
            SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID
        )
    );
    
    -- Update the master load history record
    UPDATE stg.Load_History
    SET 
        load_end_timestamp = GETDATE(),
        rows_inserted = @TotalRowsInserted,
        rows_rejected = @RowsRejected,
        load_status = @FinalStatus,
        error_message = @ErrorMessage
    WHERE load_id = @LoadID;
    
    -- Insert detail records for each table
    INSERT INTO stg.Load_History (
        table_name,
        source_file,
        load_start_timestamp,
        load_end_timestamp,
        rows_inserted,
        load_status,
        executed_by
    )
    SELECT 
        table_name,
        (SELECT source_file FROM stg.Load_History WHERE load_id = @LoadID),
        (SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID),
        GETDATE(),
        row_count,
        @FinalStatus,
        SYSTEM_USER
    FROM @RowCounts
    WHERE row_count > 0;
    
    -- Return summary
    SELECT 
        @LoadID AS load_id,
        @TotalRowsInserted AS total_rows_inserted,
        @TablesLoaded AS tables_loaded,
        @RowsRejected AS rows_rejected,
        @DQExceptions AS dq_exceptions,
        @FinalStatus AS final_status,
        DATEDIFF(SECOND, 
            (SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID),
            GETDATE()
        ) AS execution_seconds;
END;
GO

-- =============================================
-- VIEW: ETL Execution Summary
-- =============================================
CREATE OR ALTER VIEW stg.vw_ETL_Execution_Summary
AS
SELECT 
    load_id,
    table_name,
    source_file,
    load_start_timestamp,
    load_end_timestamp,
    DATEDIFF(SECOND, load_start_timestamp, load_end_timestamp) AS duration_seconds,
    rows_read,
    rows_inserted,
    rows_updated,
    rows_rejected,
    load_status,
    CASE 
        WHEN load_status = 'SUCCESS' THEN '✓'
        WHEN load_status = 'FAILED' THEN '✗'
        WHEN load_status IN ('COMPLETED_WITH_ERRORS', 'COMPLETED_WITH_WARNINGS') THEN '⚠'
        ELSE '○'
    END AS status_icon,
    error_message,
    executed_by
FROM stg.Load_History;
GO

-- =============================================
-- STORED PROCEDURE: Get Recent ETL Runs
-- =============================================
CREATE OR ALTER PROCEDURE stg.usp_Get_Recent_ETL_Runs
    @DaysBack INT = 7
AS
BEGIN
    SET NOCOUNT ON;
    
    SELECT 
        load_id,
        table_name,
        load_start_timestamp,
        load_end_timestamp,
        DATEDIFF(SECOND, load_start_timestamp, load_end_timestamp) AS duration_seconds,
        rows_inserted,
        rows_rejected,
        load_status,
        executed_by
    FROM stg.Load_History
    WHERE load_start_timestamp >= DATEADD(DAY, -@DaysBack, GETDATE())
      AND table_name = 'MASTER_ETL_RUN'
    ORDER BY load_start_timestamp DESC;
END;
GO

-- =============================================
-- STORED PROCEDURE: Generate Load Report
-- =============================================
CREATE OR ALTER PROCEDURE stg.usp_Generate_Load_Report
    @LoadID INT
AS
BEGIN
    SET NOCOUNT ON;
    
    PRINT '======================================';
    PRINT 'ETL EXECUTION REPORT';
    PRINT '======================================';
    PRINT '';
    
    -- Master record
    SELECT 
        'EXECUTION SUMMARY' AS section,
        load_id,
        load_start_timestamp AS start_time,
        load_end_timestamp AS end_time,
        DATEDIFF(SECOND, load_start_timestamp, load_end_timestamp) AS duration_seconds,
        load_status,
        executed_by
    FROM stg.Load_History
    WHERE load_id = @LoadID;
    
    -- Table details
    SELECT 
        'TABLE DETAILS' AS section,
        table_name,
        rows_inserted,
        rows_rejected,
        load_status
    FROM stg.Load_History
    WHERE load_start_timestamp >= (
        SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID
    )
    AND load_id != @LoadID
    ORDER BY table_name;
    
    -- Data quality summary
    SELECT 
        'DATA QUALITY SUMMARY' AS section,
        r.severity,
        COUNT(e.exception_id) AS exception_count
    FROM stg.Data_Quality_Rules r
    LEFT JOIN stg.Data_Quality_Exceptions e 
        ON r.rule_id = e.rule_id
        AND e.exception_timestamp >= (
            SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID
        )
    WHERE r.is_active = 1
    GROUP BY r.severity
    ORDER BY 
        CASE r.severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END;
    
    -- Error details (if any)
    IF EXISTS (
        SELECT 1 FROM stg.ETL_Error_Rows 
        WHERE error_timestamp >= (
            SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID
        )
    )
    BEGIN
        SELECT 
            'ERROR DETAILS' AS section,
            package_name,
            dataflow_task_name,
            error_code,
            error_description,
            error_timestamp
        FROM stg.ETL_Error_Rows
        WHERE error_timestamp >= (
            SELECT load_start_timestamp FROM stg.Load_History WHERE load_id = @LoadID
        )
        ORDER BY error_timestamp;
    END
END;
GO

PRINT 'Post-ETL audit objects created successfully';
GO

-- =============================================
-- ERROR HANDLING OBJECTS
-- =============================================
-- Purpose: Tables and procedures for ETL error management
-- Author: Allen Xu
-- Date: 2026-01-21
-- =============================================

USE LiveOnNY_OPO_Analytics;
GO

-- =============================================
-- ERROR ROWS TABLE
-- =============================================
-- Captures rows that fail during SSIS Data Flow

IF OBJECT_ID('stg.ETL_Error_Rows', 'U') IS NOT NULL
    DROP TABLE stg.ETL_Error_Rows;
GO

CREATE TABLE stg.ETL_Error_Rows (
    error_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    
    -- Context: Which package/task generated the error
    package_name NVARCHAR(100) NOT NULL,
    dataflow_task_name NVARCHAR(100) NOT NULL,
    source_table NVARCHAR(100) NULL,
    
    -- SSIS Error Info
    error_code INT NULL,
    error_column INT NULL,
    error_column_name NVARCHAR(100) NULL,
    error_description NVARCHAR(4000) NULL,
    
    -- The actual data that failed (serialized)
    -- Key columns from the row
    Year_Value NVARCHAR(50) NULL,
    Organ_Value NVARCHAR(100) NULL,
    OPO_Name_Value NVARCHAR(200) NULL,
    Center_Name_Value NVARCHAR(200) NULL,
    
    -- Full row as JSON for investigation
    raw_row_data NVARCHAR(MAX) NULL,
    
    -- Timestamps
    error_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    
    -- Resolution tracking
    is_resolved BIT NOT NULL DEFAULT 0,
    resolved_by NVARCHAR(100) NULL,
    resolved_date DATETIME2 NULL,
    resolution_notes NVARCHAR(MAX) NULL
);
GO

CREATE NONCLUSTERED INDEX IX_ETL_Error_Rows_Timestamp 
    ON stg.ETL_Error_Rows (error_timestamp DESC);
    
CREATE NONCLUSTERED INDEX IX_ETL_Error_Rows_Package 
    ON stg.ETL_Error_Rows (package_name, dataflow_task_name);
    
CREATE NONCLUSTERED INDEX IX_ETL_Error_Rows_Unresolved 
    ON stg.ETL_Error_Rows (is_resolved) WHERE is_resolved = 0;
GO

-- =============================================
-- STORED PROCEDURE: Log Error Row from SSIS
-- =============================================
-- Called by SSIS Script Component in error output path

CREATE OR ALTER PROCEDURE stg.usp_Log_ETL_Error_Row
    @PackageName NVARCHAR(100),
    @DataFlowTaskName NVARCHAR(100),
    @SourceTable NVARCHAR(100) = NULL,
    @ErrorCode INT = NULL,
    @ErrorColumn INT = NULL,
    @ErrorColumnName NVARCHAR(100) = NULL,
    @ErrorDescription NVARCHAR(4000) = NULL,
    @YearValue NVARCHAR(50) = NULL,
    @OrganValue NVARCHAR(100) = NULL,
    @OPONameValue NVARCHAR(200) = NULL,
    @CenterNameValue NVARCHAR(200) = NULL,
    @RawRowData NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    INSERT INTO stg.ETL_Error_Rows (
        package_name,
        dataflow_task_name,
        source_table,
        error_code,
        error_column,
        error_column_name,
        error_description,
        Year_Value,
        Organ_Value,
        OPO_Name_Value,
        Center_Name_Value,
        raw_row_data
    )
    VALUES (
        @PackageName,
        @DataFlowTaskName,
        @SourceTable,
        @ErrorCode,
        @ErrorColumn,
        @ErrorColumnName,
        @ErrorDescription,
        @YearValue,
        @OrganValue,
        @OPONameValue,
        @CenterNameValue,
        @RawRowData
    );
    
    RETURN @@IDENTITY;
END;
GO

-- =============================================
-- STORED PROCEDURE: Get Unresolved Errors
-- =============================================

CREATE OR ALTER PROCEDURE stg.usp_Get_Unresolved_Errors
    @DaysBack INT = 7
AS
BEGIN
    SET NOCOUNT ON;
    
    SELECT 
        error_id,
        package_name,
        dataflow_task_name,
        source_table,
        error_code,
        error_column_name,
        error_description,
        Year_Value,
        Organ_Value,
        OPO_Name_Value,
        Center_Name_Value,
        error_timestamp
    FROM stg.ETL_Error_Rows
    WHERE is_resolved = 0
      AND error_timestamp >= DATEADD(DAY, -@DaysBack, GETDATE())
    ORDER BY error_timestamp DESC;
END;
GO

-- =============================================
-- STORED PROCEDURE: Resolve Error
-- =============================================

CREATE OR ALTER PROCEDURE stg.usp_Resolve_Error
    @ErrorID BIGINT,
    @ResolvedBy NVARCHAR(100),
    @ResolutionNotes NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    
    UPDATE stg.ETL_Error_Rows
    SET 
        is_resolved = 1,
        resolved_by = @ResolvedBy,
        resolved_date = GETDATE(),
        resolution_notes = @ResolutionNotes
    WHERE error_id = @ErrorID;
    
    IF @@ROWCOUNT = 0
        RAISERROR('Error ID %d not found', 16, 1, @ErrorID);
    ELSE
        PRINT 'Error ' + CAST(@ErrorID AS VARCHAR) + ' resolved successfully';
END;
GO

-- =============================================
-- VIEW: Error Summary Dashboard
-- =============================================

CREATE OR ALTER VIEW stg.vw_ETL_Error_Summary
AS
SELECT 
    package_name,
    dataflow_task_name,
    source_table,
    CAST(error_timestamp AS DATE) AS error_date,
    COUNT(*) AS error_count,
    SUM(CASE WHEN is_resolved = 1 THEN 1 ELSE 0 END) AS resolved_count,
    SUM(CASE WHEN is_resolved = 0 THEN 1 ELSE 0 END) AS unresolved_count,
    MIN(error_timestamp) AS first_error,
    MAX(error_timestamp) AS last_error
FROM stg.ETL_Error_Rows
GROUP BY 
    package_name,
    dataflow_task_name,
    source_table,
    CAST(error_timestamp AS DATE);
GO

-- =============================================
-- SAMPLE ERROR CODE REFERENCE
-- =============================================
-- Common SSIS error codes for reference

CREATE OR ALTER VIEW stg.vw_SSIS_Error_Code_Reference
AS
SELECT * FROM (VALUES
    (-1071607685, 'DTS_E_OLEDBDESTINATIONADAPTERSTATIC_UNAVAILABLE', 'The OLE DB provider was unable to perform the insert'),
    (-1071607686, 'DTS_E_OABORTSESSION', 'Session aborted - could not connect to database'),
    (-1071607680, 'DTS_E_OLEDBRECORD', 'An OLE DB record is available with more information'),
    (-2147217900, 'DB_E_INTEGRITYVIOLATION', 'Integrity constraint violation (duplicate key, FK violation)'),
    (-2147217887, 'DB_E_DATAOVERFLOW', 'Data overflow - value too large for column'),
    (-1071628276, 'DTS_E_INDUCEDTRANSFORMFAILUREONERROR', 'Row was directed to error output'),
    (-1071607734, 'DTS_E_FLATFILESOURCEADAPTERSTATIC_DELABORNERROR', 'Flat file parsing error'),
    (-1071607735, 'DTS_E_FLATFILESOURCEADAPTERSTATIC_UNEXPECTED', 'Unexpected data in flat file'),
    (-1071628331, 'DTS_E_DATACONVERSIONFAILED', 'Data conversion failed')
) AS ErrorCodes(error_code, error_name, description);
GO

-- =============================================
-- STORED PROCEDURE: Error Analysis Report
-- =============================================

CREATE OR ALTER PROCEDURE stg.usp_Error_Analysis_Report
    @DaysBack INT = 30
AS
BEGIN
    SET NOCOUNT ON;
    
    PRINT '======================================';
    PRINT 'ETL ERROR ANALYSIS REPORT';
    PRINT 'Period: Last ' + CAST(@DaysBack AS VARCHAR) + ' days';
    PRINT '======================================';
    PRINT '';
    
    -- Summary by package
    PRINT 'Errors by Package:';
    SELECT 
        package_name,
        COUNT(*) AS total_errors,
        SUM(CASE WHEN is_resolved = 0 THEN 1 ELSE 0 END) AS unresolved
    FROM stg.ETL_Error_Rows
    WHERE error_timestamp >= DATEADD(DAY, -@DaysBack, GETDATE())
    GROUP BY package_name
    ORDER BY total_errors DESC;
    
    -- Summary by error type
    PRINT '';
    PRINT 'Errors by Type:';
    SELECT 
        ISNULL(error_description, 'Unknown') AS error_type,
        COUNT(*) AS occurrences,
        MIN(error_timestamp) AS first_seen,
        MAX(error_timestamp) AS last_seen
    FROM stg.ETL_Error_Rows
    WHERE error_timestamp >= DATEADD(DAY, -@DaysBack, GETDATE())
    GROUP BY error_description
    ORDER BY occurrences DESC;
    
    -- Trend by day
    PRINT '';
    PRINT 'Daily Error Trend:';
    SELECT 
        CAST(error_timestamp AS DATE) AS error_date,
        COUNT(*) AS error_count
    FROM stg.ETL_Error_Rows
    WHERE error_timestamp >= DATEADD(DAY, -@DaysBack, GETDATE())
    GROUP BY CAST(error_timestamp AS DATE)
    ORDER BY error_date;
    
    -- Most common failing data patterns
    PRINT '';
    PRINT 'Common Failing Data Patterns:';
    SELECT TOP 10
        Organ_Value,
        OPO_Name_Value,
        COUNT(*) AS failure_count
    FROM stg.ETL_Error_Rows
    WHERE error_timestamp >= DATEADD(DAY, -@DaysBack, GETDATE())
      AND (Organ_Value IS NOT NULL OR OPO_Name_Value IS NOT NULL)
    GROUP BY Organ_Value, OPO_Name_Value
    ORDER BY failure_count DESC;
END;
GO

PRINT 'Error handling objects created successfully';
GO

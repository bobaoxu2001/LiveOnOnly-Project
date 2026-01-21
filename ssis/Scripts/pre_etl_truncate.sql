-- =============================================
-- PRE-ETL TRUNCATE SCRIPT
-- =============================================
-- Purpose: Clear staging tables before fresh load
-- Called by: Master_Control.dtsx (SQL Task)
-- Author: Allen Xu
-- Date: 2026-01-21
-- =============================================

USE LiveOnNY_OPO_Analytics;
GO

-- =============================================
-- TRUNCATE ALL STAGING TABLES
-- =============================================
-- Note: TRUNCATE is faster than DELETE and resets identity columns
-- Safe because staging tables have no foreign key references TO them

PRINT 'Starting staging table truncation...';
PRINT 'Timestamp: ' + CONVERT(VARCHAR, GETDATE(), 120);

-- Core staging tables
TRUNCATE TABLE stg.Overview_National;
PRINT '  ✓ stg.Overview_National truncated';

TRUNCATE TABLE stg.Overview_State;
PRINT '  ✓ stg.Overview_State truncated';

TRUNCATE TABLE stg.Donor_Demographics;
PRINT '  ✓ stg.Donor_Demographics truncated';

TRUNCATE TABLE stg.OPO_POTR;
PRINT '  ✓ stg.OPO_POTR truncated';

TRUNCATE TABLE stg.OPO_Service_Area_County;
PRINT '  ✓ stg.OPO_Service_Area_County truncated';

TRUNCATE TABLE stg.Waitlist_Candidate_Registration;
PRINT '  ✓ stg.Waitlist_Candidate_Registration truncated';

TRUNCATE TABLE stg.Waitlist_OTC_Transplant_Rate;
PRINT '  ✓ stg.Waitlist_OTC_Transplant_Rate truncated';

TRUNCATE TABLE stg.Waitlist_OTC_Removal_Reasons;
PRINT '  ✓ stg.Waitlist_OTC_Removal_Reasons truncated';

TRUNCATE TABLE stg.Recipient_Demographics;
PRINT '  ✓ stg.Recipient_Demographics truncated';

TRUNCATE TABLE stg.OTC_Transplants_Demographics;
PRINT '  ✓ stg.OTC_Transplants_Demographics truncated';

TRUNCATE TABLE stg.OTC_Outcome_Measures;
PRINT '  ✓ stg.OTC_Outcome_Measures truncated';

-- =============================================
-- CLEANUP OLD AUDIT DATA (RETENTION POLICY)
-- =============================================
-- Keep last 30 days of error rows
-- Keep last 90 days of DQ exceptions

DECLARE @ErrorRowsDeleted INT;
DECLARE @DQExceptionsDeleted INT;

DELETE FROM stg.ETL_Error_Rows 
WHERE error_timestamp < DATEADD(DAY, -30, GETDATE());
SET @ErrorRowsDeleted = @@ROWCOUNT;

DELETE FROM stg.Data_Quality_Exceptions 
WHERE exception_timestamp < DATEADD(DAY, -90, GETDATE())
  AND resolution_status = 'RESOLVED';  -- Keep unresolved exceptions
SET @DQExceptionsDeleted = @@ROWCOUNT;

PRINT '';
PRINT 'Audit cleanup completed:';
PRINT '  - Error rows deleted (>30 days old): ' + CAST(@ErrorRowsDeleted AS VARCHAR);
PRINT '  - DQ exceptions deleted (>90 days old, resolved): ' + CAST(@DQExceptionsDeleted AS VARCHAR);

-- =============================================
-- SUMMARY
-- =============================================
PRINT '';
PRINT '======================================';
PRINT 'Pre-ETL truncation completed successfully';
PRINT 'Tables truncated: 11';
PRINT 'Timestamp: ' + CONVERT(VARCHAR, GETDATE(), 120);
PRINT '======================================';
GO

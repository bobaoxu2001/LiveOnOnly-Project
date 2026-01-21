# Master_Control.dtsx - Package Design

## Overview

**Purpose:** Orchestrate full ETL pipeline execution  
**Pattern:** Sequential execution with error handling  
**Execution Time:** ~2 minutes (total)

---

## Control Flow Diagram

```
┌────────────────────────────────────────────────────────────────────────┐
│                        MASTER_CONTROL.dtsx                             │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│  ┌──────────────────────────────────────────────────────────────────┐ │
│  │ [Expression Task: Set Execution Context]                         │ │
│  │   • @ExecutionID = GETDATE() formatted                           │ │
│  │   • @LoadDate = Current date                                     │ │
│  └──────────────────────────────────────────────────────────────────┘ │
│                              │                                         │
│                              ▼                                         │
│  ┌──────────────────────────────────────────────────────────────────┐ │
│  │ [SQL Task: Initialize Load History]                              │ │
│  │   INSERT INTO stg.Load_History (status = 'STARTED')             │ │
│  └──────────────────────────────────────────────────────────────────┘ │
│                              │                                         │
│                              ▼                                         │
│  ┌──────────────────────────────────────────────────────────────────┐ │
│  │ [SQL Task: Truncate Staging Tables]                              │ │
│  │   TRUNCATE TABLE stg.Overview_National; ...                      │ │
│  └──────────────────────────────────────────────────────────────────┘ │
│                              │                                         │
│                    ┌─────────┴─────────┐                               │
│                    │  On Success       │                               │
│                    ▼                   ▼                               │
│  ┌─────────────────────────────────────────────────────────────────┐  │
│  │ [Execute Package Task: Load_Staging.dtsx]                       │  │
│  │   • Pass @SourceFilePath parameter                              │  │
│  │   • Pass @LoadID for correlation                                │  │
│  └─────────────────────────────────────────────────────────────────┘  │
│                              │                                         │
│                    ┌─────────┴─────────┐                               │
│                    │  On Success       │                               │
│                    ▼                   ▼                               │
│  ┌─────────────────────────────────────────────────────────────────┐  │
│  │ [Execute Package Task: Validate_Data.dtsx]                      │  │
│  │   • Pass @LoadID                                                │  │
│  │   • Pass @FailOnCriticalError                                   │  │
│  └─────────────────────────────────────────────────────────────────┘  │
│                              │                                         │
│              ┌───────────────┴───────────────┐                         │
│              │                               │                         │
│       [On Success]                    [On Failure]                     │
│              │                               │                         │
│              ▼                               ▼                         │
│  ┌────────────────────────┐    ┌────────────────────────────────────┐ │
│  │ [Execute Package:      │    │ [SQL Task: Log Validation Failure] │ │
│  │  Load_Warehouse.dtsx]  │    │ [Send Mail Task: Alert Team]       │ │
│  └────────────────────────┘    │ [Fail Package]                     │ │
│              │                 └────────────────────────────────────┘ │
│              ▼                                                         │
│  ┌──────────────────────────────────────────────────────────────────┐ │
│  │ [SQL Task: Finalize Load History]                                │ │
│  │   UPDATE stg.Load_History SET status = 'SUCCESS'                │ │
│  └──────────────────────────────────────────────────────────────────┘ │
│                              │                                         │
│                              ▼                                         │
│                          [END]                                         │
│                                                                        │
└────────────────────────────────────────────────────────────────────────┘
```

---

## Package Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `SourceFilePath` | String | `C:\Projects\LiveOnNY_OPO_Analytics\data\raw\` | CSV source folder |
| `ServerName` | String | `localhost` | SQL Server instance |
| `DatabaseName` | String | `LiveOnNY_OPO_Analytics` | Target database |
| `EnableAuditLogging` | Boolean | `True` | Write to audit tables |
| `FailOnCriticalError` | Boolean | `False` | Stop on validation failure |
| `SendEmailOnFailure` | Boolean | `True` | Email alert on failure |
| `AlertEmailRecipients` | String | `data-team@example.com` | Alert recipients |

---

## Package Variables

| Variable | Type | Value/Expression | Purpose |
|----------|------|-----------------|---------|
| `ExecutionID` | String | `GETDATE() format` | Unique run identifier |
| `LoadID` | Int32 | From SQL INSERT | Load_History primary key |
| `LoadStartTime` | DateTime | `GETDATE()` | Execution start |
| `TotalRowsProcessed` | Int32 | 0 | Running total |
| `ValidationPassed` | Boolean | True | Validation result |

---

## Task Details

### Task 1: Expression Task - Set Execution Context

**Purpose:** Initialize variables for correlation and logging

**Expressions:**
```
@[User::ExecutionID] = (DT_WSTR,50)(DT_DBDATE)GETDATE() + "_" + 
                       RIGHT("0" + (DT_WSTR,2)DATEPART("hh", GETDATE()), 2) +
                       RIGHT("0" + (DT_WSTR,2)DATEPART("mi", GETDATE()), 2)
// Result: "2026-01-21_1430"

@[User::LoadStartTime] = GETDATE()
```

### Task 2: SQL Task - Initialize Load History

**Purpose:** Create audit record for this ETL run

**SQL:**
```sql
INSERT INTO stg.Load_History (
    table_name,
    source_file,
    load_start_timestamp,
    load_status,
    executed_by
)
OUTPUT INSERTED.load_id
VALUES (
    'MASTER_ETL_RUN',
    ?,  -- @SourceFilePath
    GETDATE(),
    'STARTED',
    SYSTEM_USER
);
```

**Parameter Mapping:**
| Parameter | Variable | Direction |
|-----------|----------|-----------|
| @SourceFilePath | User::SourceFilePath | Input |
| INSERTED.load_id | User::LoadID | Output |

### Task 3: SQL Task - Truncate Staging Tables

**Purpose:** Clear staging tables for fresh load (idempotent design)

**SQL:**
```sql
-- Truncate all staging tables
TRUNCATE TABLE stg.Overview_National;
TRUNCATE TABLE stg.Overview_State;
TRUNCATE TABLE stg.Donor_Demographics;
TRUNCATE TABLE stg.OPO_POTR;
TRUNCATE TABLE stg.OPO_Service_Area_County;
TRUNCATE TABLE stg.Waitlist_Candidate_Registration;
TRUNCATE TABLE stg.Waitlist_OTC_Transplant_Rate;
TRUNCATE TABLE stg.Waitlist_OTC_Removal_Reasons;
TRUNCATE TABLE stg.Recipient_Demographics;
TRUNCATE TABLE stg.OTC_Transplants_Demographics;
TRUNCATE TABLE stg.OTC_Outcome_Measures;

-- Clear old error rows (keep last 30 days)
DELETE FROM stg.ETL_Error_Rows 
WHERE error_timestamp < DATEADD(DAY, -30, GETDATE());

-- Clear old DQ exceptions (keep last 90 days)
DELETE FROM stg.Data_Quality_Exceptions 
WHERE exception_timestamp < DATEADD(DAY, -90, GETDATE());

PRINT 'Staging tables truncated successfully';
```

### Task 4: Execute Package - Load_Staging.dtsx

**Purpose:** Load CSV files into staging tables

**Configuration:**
| Property | Value |
|----------|-------|
| Package path | `Load_Staging.dtsx` |
| Reference type | Project reference |
| Execute out of process | False |

**Parameter Bindings:**
| Child Parameter | Parent Variable/Parameter |
|-----------------|--------------------------|
| SourceFilePath | $Project::SourceFilePath |
| LoadID | @[User::LoadID] |

### Task 5: Execute Package - Validate_Data.dtsx

**Purpose:** Run data quality checks

**Configuration:**
| Property | Value |
|----------|-------|
| Package path | `Validate_Data.dtsx` |
| Reference type | Project reference |

**Parameter Bindings:**
| Child Parameter | Parent Variable/Parameter |
|-----------------|--------------------------|
| LoadID | @[User::LoadID] |
| FailOnCriticalError | $Project::FailOnCriticalError |

### Task 6: Execute Package - Load_Warehouse.dtsx

**Purpose:** Transform staging to warehouse

**Precedence Constraint:** Only execute if Validate_Data succeeds

**Configuration:**
| Property | Value |
|----------|-------|
| Package path | `Load_Warehouse.dtsx` |
| Reference type | Project reference |

**Parameter Bindings:**
| Child Parameter | Parent Variable/Parameter |
|-----------------|--------------------------|
| LoadID | @[User::LoadID] |

### Task 7: SQL Task - Finalize Load History

**Purpose:** Update audit record with completion status

**SQL:**
```sql
UPDATE stg.Load_History
SET 
    load_end_timestamp = GETDATE(),
    load_status = 'SUCCESS',
    rows_inserted = (
        SELECT SUM(row_count) 
        FROM (
            SELECT COUNT(*) AS row_count FROM stg.Overview_National
            UNION ALL
            SELECT COUNT(*) FROM stg.OPO_POTR
            UNION ALL
            SELECT COUNT(*) FROM stg.OTC_Outcome_Measures
            -- ... other tables
        ) counts
    )
WHERE load_id = ?;
```

---

## Event Handlers

### OnError (Package Level)

**Purpose:** Log errors and send alerts

```
┌─────────────────────────────────────────────────────────────┐
│                    OnError Event Handler                    │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  [SQL Task: Log Error to Load_History]                      │
│      UPDATE stg.Load_History                                │
│      SET load_status = 'FAILED',                           │
│          error_message = @[System::ErrorDescription]        │
│      WHERE load_id = @[User::LoadID];                       │
│           │                                                 │
│           ▼                                                 │
│  [Expression Task: Check if Email Enabled]                  │
│      @SendEmail = @[User::SendEmailOnFailure]               │
│           │                                                 │
│    ┌──────┴──────┐                                          │
│    │ True        │ False                                    │
│    ▼             ▼                                          │
│  [Send Mail]  [Skip]                                        │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

**Error Log SQL:**
```sql
UPDATE stg.Load_History
SET 
    load_end_timestamp = GETDATE(),
    load_status = 'FAILED',
    error_message = CONCAT(
        'Source: ', ?, CHAR(13),  -- @[System::SourceName]
        'Error: ', ?, CHAR(13),   -- @[System::ErrorDescription]
        'Code: ', ?               -- @[System::ErrorCode]
    )
WHERE load_id = ?;  -- @[User::LoadID]
```

### OnPostExecute (Package Level)

**Purpose:** Log successful completion metrics

```sql
-- Log final metrics
INSERT INTO stg.Load_History (
    table_name,
    load_start_timestamp,
    load_end_timestamp,
    rows_read,
    load_status
)
SELECT 
    'ETL_SUMMARY',
    @LoadStartTime,
    GETDATE(),
    SUM(rows_inserted),
    'SUMMARY'
FROM stg.Load_History
WHERE load_id = @LoadID;
```

---

## Precedence Constraints

| From Task | To Task | Constraint | Expression |
|-----------|---------|------------|------------|
| Set Execution Context | Initialize Load History | Success | - |
| Initialize Load History | Truncate Staging | Success | - |
| Truncate Staging | Load_Staging | Success | - |
| Load_Staging | Validate_Data | Success | - |
| Validate_Data | Load_Warehouse | Success | - |
| Validate_Data | Log Validation Failure | Failure | - |
| Load_Warehouse | Finalize Load History | Success | - |

**Expression-Based Constraint Example:**
```
// Skip warehouse load if validation found critical errors but FailOnCritical is False
@[User::ValidationPassed] == True || @[$Project::FailOnCriticalError] == False
```

---

## Connection Managers

### LocalDB (OLE DB)
```xml
<ConnectionManager>
    <Name>LocalDB</Name>
    <ConnectionString>
        Data Source=localhost;
        Initial Catalog=LiveOnNY_OPO_Analytics;
        Provider=SQLNCLI11.1;
        Integrated Security=SSPI;
    </ConnectionString>
</ConnectionManager>
```

### SMTP (for email alerts)
```xml
<ConnectionManager>
    <Name>SMTP_Server</Name>
    <SmtpServer>smtp.company.com</SmtpServer>
    <UseWindowsAuthentication>True</UseWindowsAuthentication>
    <EnableSsl>True</EnableSsl>
</ConnectionManager>
```

---

## Logging Configuration

### SSIS Logging (recommended)
| Event | Log To | Details |
|-------|--------|---------|
| OnPreExecute | SSIS Log | Package/task start |
| OnPostExecute | SSIS Log | Package/task end |
| OnError | SSIS Log + Custom Table | Error details |
| OnWarning | SSIS Log | Warnings |
| OnTaskFailed | SSIS Log + Email | Task failures |

### Custom Logging to SQL Server
```sql
-- Enable SSISDB logging (if deployed to catalog)
EXEC [SSISDB].[catalog].[set_execution_parameter_value]
    @execution_id = @ExecutionID,
    @object_type = 50,  -- Execution
    @parameter_name = N'LOGGING_LEVEL',
    @parameter_value = 3;  -- Performance (detailed)
```

---

## Deployment Checklist

- [ ] All child packages exist and are valid
- [ ] Connection managers configured for target environment
- [ ] Project parameters have appropriate defaults
- [ ] Event handlers configured for error notification
- [ ] Logging enabled for troubleshooting
- [ ] Source file path parameter matches actual data location
- [ ] Email settings configured (if alerts enabled)
- [ ] Load_History table exists with correct schema

---

## Execution Examples

### Manual Execution (Visual Studio)
1. Open `Master_Control.dtsx`
2. Set parameter values in Properties window
3. Press F5 or click Start Debugging
4. Monitor Progress tab for execution status

### Command Line (dtexec)
```cmd
dtexec /FILE "C:\SSIS\LiveOnNY_ETL\Master_Control.dtsx" 
       /SET \Package.Variables[User::SourceFilePath].Value;"C:\Data\raw\"
       /REPORTING EWCDI
```

### SQL Server Agent Job
```sql
EXEC msdb.dbo.sp_add_job @job_name = N'LiveOnNY_Daily_ETL';

EXEC msdb.dbo.sp_add_jobstep 
    @job_name = N'LiveOnNY_Daily_ETL',
    @step_name = N'Run Master ETL Package',
    @subsystem = N'SSIS',
    @command = N'/ISSERVER "\SSISDB\LiveOnNY\LiveOnNY_ETL\Master_Control.dtsx" 
                 /SERVER localhost 
                 /Par "SourceFilePath";"C:\Data\raw\"
                 /Par "FailOnCriticalError";False';

-- Schedule daily at 2 AM
EXEC msdb.dbo.sp_add_schedule
    @schedule_name = N'Daily_2AM',
    @freq_type = 4,  -- Daily
    @freq_interval = 1,
    @active_start_time = 020000;  -- 2:00 AM
```

---

## Testing Checklist

- [ ] Package executes successfully end-to-end
- [ ] Load_History records created with correct status
- [ ] OnError handler fires on intentional failure
- [ ] Email notification sent (if enabled)
- [ ] All child packages receive parameters correctly
- [ ] Truncate works without errors (no FK violations)
- [ ] Idempotent: Can re-run without issues

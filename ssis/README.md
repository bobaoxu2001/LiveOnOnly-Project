# SSIS ETL Package Documentation

## LiveOnNY OPO Analytics - Integration Services Project

**Package Type:** SQL Server Integration Services (SSIS) 2022  
**Target Database:** SQL Server 2022 Developer Edition  
**Data Source:** HRSA Organ Donation and Transplantation Data

---

## 📦 Package Overview

This SSIS solution contains **4 packages** that implement a complete ETL pipeline for healthcare analytics:

| Package | Purpose | Runtime |
|---------|---------|---------|
| `Master_Control.dtsx` | Orchestration - executes all packages in sequence | ~2 min |
| `Load_Staging.dtsx` | Load CSV files → Staging tables | ~1 min |
| `Validate_Data.dtsx` | Data quality checks, error routing | ~30 sec |
| `Load_Warehouse.dtsx` | Transform staging → Star schema | ~30 sec |

---

## 🔄 Data Flow Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    MASTER_CONTROL.dtsx                          │
│  ┌──────────┐    ┌──────────┐    ┌──────────┐    ┌──────────┐  │
│  │  Truncate │───▶│  Load    │───▶│ Validate │───▶│  Load    │  │
│  │  Staging  │    │ Staging  │    │  Data    │    │ Warehouse│  │
│  └──────────┘    └──────────┘    └──────────┘    └──────────┘  │
└─────────────────────────────────────────────────────────────────┘
         │                │               │               │
         ▼                ▼               ▼               ▼
   [Execute SQL]   [Load_Staging]  [Validate_Data] [Load_Warehouse]
                     .dtsx            .dtsx           .dtsx
```

---

## 📁 Project Structure

```
ssis/
├── README.md                           # This file
├── LiveOnNY_ETL/                       # Visual Studio SSIS Project
│   ├── LiveOnNY_ETL.dtproj             # Project definition
│   ├── LiveOnNY_ETL.dtproj.user        # User settings
│   ├── Project.params                  # Project parameters
│   ├── Master_Control.dtsx             # Master orchestration package
│   ├── Load_Staging.dtsx               # CSV → Staging ETL
│   ├── Validate_Data.dtsx              # Data quality validation
│   ├── Load_Warehouse.dtsx             # Staging → Warehouse ETL
│   └── Connection Managers/
│       ├── LocalDB.conmgr              # SQL Server connection
│       └── FlatFileSource.conmgr       # CSV file connection
├── PackageDesigns/                     # Package documentation
│   ├── Master_Control_Design.md
│   ├── Load_Staging_Design.md
│   ├── Validate_Data_Design.md
│   └── Load_Warehouse_Design.md
└── Scripts/                            # Supporting SQL scripts
    ├── pre_etl_truncate.sql
    ├── post_etl_audit.sql
    └── error_handling.sql
```

---

## 🎯 Design Principles

### 1. Governance First
- Every row traceable to source file and load timestamp
- Audit logging for every ETL execution
- Error rows preserved for investigation

### 2. Fail Fast, Fail Loud
- Data quality checks BEFORE warehouse load
- Bad rows redirected to error tables (not silently dropped)
- Email notification on failure (configurable)

### 3. Idempotent Design
- Full truncate-and-reload pattern
- Safe to re-run without data duplication
- Supports easy recovery from failures

### 4. Enterprise Patterns
- Separate staging and warehouse schemas
- Connection managers for environment portability
- Project parameters for configuration

---

## ⚙️ Configuration

### Project Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `SourceFilePath` | String | `C:\Data\raw\` | CSV source folder |
| `ServerName` | String | `localhost` | SQL Server instance |
| `DatabaseName` | String | `LiveOnNY_OPO_Analytics` | Target database |
| `EnableAuditLogging` | Boolean | `True` | Write to audit tables |
| `FailOnDataQualityError` | Boolean | `False` | Stop on validation failure |

### Connection Managers

| Name | Type | Target |
|------|------|--------|
| `LocalDB` | OLE DB | SQL Server database |
| `FlatFile_Overview_National` | Flat File | National overview CSV |
| `FlatFile_OPO_POTR` | Flat File | OPO POTR CSV |
| `FlatFile_OTC_Outcomes` | Flat File | OTC outcomes CSV |

---

## 📊 Package Details

### Package 1: Master_Control.dtsx

**Purpose:** Orchestrate full ETL execution

**Control Flow:**
```
[Start] 
    │
    ▼
[Execute SQL: Truncate Staging] ──On Success──▶ [Execute Package: Load_Staging]
                                                           │
                                                           ▼
                                              [Execute Package: Validate_Data]
                                                           │
                                 ┌─────────────────────────┴─────────────────────────┐
                                 │                                                   │
                        [On Success]                                       [On Failure]
                                 │                                                   │
                                 ▼                                                   ▼
                    [Execute Package: Load_Warehouse]               [Send Failure Email]
                                 │                                                   │
                                 ▼                                                   ▼
                        [Execute SQL: Update Audit]                         [Fail Package]
                                 │
                                 ▼
                              [End]
```

**Key Features:**
- Precedence constraints enforce execution order
- OnError event handler for notification
- Package execution logging to `stg.Load_History`

---

### Package 2: Load_Staging.dtsx

**Purpose:** Load CSV files into staging tables

**Data Flow Tasks:**

#### DFT_Load_Overview_National
```
[Flat File Source: Overview_National.csv]
         │
         ▼
[Derived Column: Add Audit Columns]
    • source_file = @[System::SourceFilePath] + "Overview_National.csv"
    • load_timestamp = GETDATE()
         │
         ▼
[Data Conversion: Fix Data Types]
    • Year: string → INT
    • Counts: string → INT (handle "." as NULL)
         │
         ▼
[OLE DB Destination: stg.Overview_National]
```

#### DFT_Load_OPO_POTR
```
[Flat File Source: OPO_POTR.csv]
         │
         ▼
[Derived Column: Add Audit Columns]
         │
         ▼
[Data Conversion]
    • Year → INT
    • Procured_Organ_Transplant_Rate → DECIMAL(5,2)
         │
         ▼
[Conditional Split: Handle Suppressed Values]
    • Valid: Rate IS NOT NULL AND Rate != "."
    • Suppressed: Rate == "." (route to audit)
         │
         ▼
[OLE DB Destination: stg.OPO_POTR]
```

#### DFT_Load_OTC_Outcomes
```
[Flat File Source: OTC_Outcomes.csv]
         │
         ▼
[Derived Column: Add Audit Columns]
         │
         ▼
[Data Conversion]
    • Survival rates → DECIMAL(5,2)
         │
         ▼
[OLE DB Destination: stg.OTC_Outcome_Measures]
```

**Row Counts (Expected):**
| Table | Rows |
|-------|------|
| `stg.Overview_National` | 42 |
| `stg.OPO_POTR` | ~1,700 |
| `stg.OTC_Outcome_Measures` | ~1,100 |

---

### Package 3: Validate_Data.dtsx

**Purpose:** Execute data quality rules, route errors

**Control Flow:**
```
[Execute SQL: Run Validation Stored Proc]
         │
         ▼
[Data Flow: Route Error Rows]
         │
         ▼
[Execute SQL: Update DQ Exception Counts]
         │
         ▼
[Script Task: Check Critical Errors]
         │
    ┌────┴────┐
    │         │
[Pass]    [Fail]
    │         │
    ▼         ▼
[Continue] [Raise Error]
```

**Validation Rules Implemented:**

| Rule ID | Type | Table | Check | Severity |
|---------|------|-------|-------|----------|
| DQ001 | NULL_CHECK | Overview_National | Year NOT NULL | CRITICAL |
| DQ002 | NULL_CHECK | Overview_National | Organ NOT NULL | CRITICAL |
| DQ003 | RANGE_CHECK | Overview_National | Year BETWEEN 2000 AND 2030 | WARNING |
| DQ004 | RANGE_CHECK | OPO_POTR | Rate BETWEEN 0 AND 100 | WARNING |
| DQ005 | BUSINESS_RULE | Overview_National | Registrations >= Candidates | INFO |
| DQ006 | REFERENTIAL | OPO_POTR | OPO exists in master list | CRITICAL |

**Error Routing Data Flow:**
```
[OLE DB Source: Validation Failures]
         │
         ▼
[Conditional Split]
    • Critical → [OLE DB Dest: stg.Data_Quality_Exceptions] + [Row Count: @CriticalCount]
    • Warning → [OLE DB Dest: stg.Data_Quality_Exceptions]
    • Info → [Discard or Log]
```

---

### Package 4: Load_Warehouse.dtsx

**Purpose:** Transform staging data into star schema

**Data Flow Tasks:**

#### DFT_Load_Dim_Organ
```
[OLE DB Source: SELECT DISTINCT Organ FROM staging tables]
         │
         ▼
[Lookup: Check if organ exists in dw.Dim_Organ]
    • Match: Skip (already exists)
    • No Match: Insert new dimension record
         │
         ▼
[OLE DB Destination: dw.Dim_Organ]
```

#### DFT_Load_Dim_OPO (SCD Type 2)
```
[OLE DB Source: SELECT DISTINCT OPO_Name_State FROM stg.OPO_POTR]
         │
         ▼
[Slowly Changing Dimension Transform]
    • Business Key: opo_full_name_with_state
    • SCD Type 2: Track historical changes
    • Set is_current = 1 for new/updated, 0 for expired
         │
    ┌────┴────┐
    │         │
[Insert]   [Update]
    │         │
    ▼         ▼
[dw.Dim_OPO]  [dw.Dim_OPO]
```

#### DFT_Load_Fact_OPO_Performance
```
[OLE DB Source: stg.OPO_POTR]
         │
         ▼
[Lookup: Get date_key from dw.Dim_Date]
         │
         ▼
[Lookup: Get opo_key from dw.Dim_OPO]
         │
         ▼
[Lookup: Get organ_key from dw.Dim_Organ]
         │
         ▼
[Derived Column: Calculate additional metrics]
         │
         ▼
[OLE DB Destination: dw.Fact_OPO_Performance]
```

---

## 🔒 Error Handling Strategy

### Row-Level Errors
- **Flat File Source:** MaxErrorCount = 0 (fail on any parse error)
- **Data Conversion:** Error rows redirected to error output
- **Lookup No Match:** Configurable (redirect vs. fail)

### Package-Level Errors
- **OnError Event Handler:** Log to `stg.Load_History` with error message
- **Precedence Constraints:** Use @[System::PackageExecutionID] for correlation

### Error Tables

```sql
-- Error rows from Data Flow
stg.ETL_Error_Rows (
    error_id BIGINT IDENTITY,
    package_name VARCHAR(100),
    dataflow_name VARCHAR(100),
    error_code INT,
    error_description VARCHAR(4000),
    error_column_name VARCHAR(100),
    row_data NVARCHAR(MAX), -- JSON serialized row
    error_timestamp DATETIME2
)

-- Package execution errors
stg.Load_History (
    load_id INT IDENTITY,
    table_name VARCHAR(100),
    load_status VARCHAR(20), -- SUCCESS, FAILED, IN_PROGRESS
    error_message VARCHAR(MAX),
    ...
)
```

---

## 📈 Audit & Logging

### Load History Tracking

Every package execution records:
- Start/end timestamps
- Row counts (read, inserted, updated, rejected)
- Execution status
- Error details if failed

### Query for Recent Loads

```sql
SELECT 
    table_name,
    load_start_timestamp,
    load_end_timestamp,
    DATEDIFF(SECOND, load_start_timestamp, load_end_timestamp) AS duration_seconds,
    rows_read,
    rows_inserted,
    rows_rejected,
    load_status
FROM stg.Load_History
WHERE load_start_timestamp >= DATEADD(DAY, -7, GETDATE())
ORDER BY load_start_timestamp DESC;
```

### Data Quality Dashboard Query

```sql
SELECT 
    r.rule_name,
    r.severity,
    COUNT(e.exception_id) AS exception_count,
    MAX(e.exception_timestamp) AS latest_exception
FROM stg.Data_Quality_Rules r
LEFT JOIN stg.Data_Quality_Exceptions e ON r.rule_id = e.rule_id
WHERE r.is_active = 1
GROUP BY r.rule_name, r.severity
ORDER BY 
    CASE r.severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END,
    exception_count DESC;
```

---

## 🚀 Deployment

### Development Environment
1. Open `LiveOnNY_ETL.dtproj` in Visual Studio 2022
2. Configure connection managers for local SQL Server
3. Set project parameters (source file path, etc.)
4. Execute Master_Control.dtsx

### Production Deployment
1. Build project to create .ispac file
2. Deploy to SSIS Catalog (SSISDB)
3. Configure environments for connection strings
4. Schedule via SQL Server Agent

### SQL Server Agent Job

```sql
-- Example job step configuration
EXEC msdb.dbo.sp_add_jobstep 
    @job_name = N'LiveOnNY_Daily_ETL',
    @step_name = N'Execute Master Package',
    @subsystem = N'SSIS',
    @command = N'/ISSERVER "\SSISDB\LiveOnNY\LiveOnNY_ETL\Master_Control.dtsx" /SERVER localhost /Par "SourceFilePath";"C:\Data\raw\"',
    @retry_attempts = 1,
    @retry_interval = 5;
```

---

## 📚 References

- [SSIS Design Patterns](https://docs.microsoft.com/en-us/sql/integration-services/)
- [Kimball Dimensional Modeling](https://www.kimballgroup.com/data-warehouse-business-intelligence-resources/kimball-techniques/dimensional-modeling-techniques/)
- [HRSA Data Documentation](https://data.hrsa.gov/topics/health-systems/organ-donation/)

# Load_Staging.dtsx - Package Design

## Overview

**Purpose:** Extract data from CSV flat files and load into SQL Server staging tables  
**Pattern:** Full truncate-and-reload  
**Execution Time:** ~1 minute

---

## Control Flow

```
┌─────────────────────────────────────────────────────────────┐
│                     LOAD_STAGING.dtsx                       │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  [SQL Task: Log Load Start]                                 │
│           │                                                 │
│           ▼                                                 │
│  ┌─────────────────────────────────────────────────────┐   │
│  │           FOREACH LOOP: CSV Files                    │   │
│  │  ┌───────────────────────────────────────────────┐  │   │
│  │  │ [Data Flow: Load CSV to Staging]              │  │   │
│  │  │      ├── DFT_Overview_National                │  │   │
│  │  │      ├── DFT_OPO_POTR                         │  │   │
│  │  │      ├── DFT_OTC_Outcomes                     │  │   │
│  │  │      └── DFT_Other_Tables...                  │  │   │
│  │  └───────────────────────────────────────────────┘  │   │
│  └─────────────────────────────────────────────────────┘   │
│           │                                                 │
│           ▼                                                 │
│  [SQL Task: Log Load Complete]                              │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

---

## Data Flow Task: DFT_Load_Overview_National

### Source: Flat File Connection

**File:** `Organ_Donation_and_Transplantation_Data_Overview_-_National.csv`

**Connection Manager Settings:**
| Property | Value |
|----------|-------|
| Format | Delimited |
| Header row delimiter | CRLF |
| Column delimiter | Comma |
| Text qualifier | None |
| Header rows to skip | 1 |
| Encoding | UTF-8 (65001) |

**Column Mapping:**
| CSV Column | Data Type | Length | Notes |
|------------|-----------|--------|-------|
| Year | DT_STR | 4 | Convert to INT |
| Organ | DT_STR | 50 | |
| Number of deceased organ donors recovered | DT_STR | 20 | "." = NULL |
| Number of living organ donors recovered | DT_STR | 20 | "." = NULL |
| Number of candidates added | DT_STR | 20 | |
| Number of registrations added | DT_STR | 20 | |
| Number of deceased donor organ transplant recipients | DT_STR | 20 | |
| Number of living donor organ transplant recipients | DT_STR | 20 | "." = NULL |
| Last Refresh Date | DT_STR | 50 | Convert to DATE |
| Date Range for Data - Start | DT_STR | 50 | Convert to DATE |
| Date Range for Data - End | DT_STR | 50 | Convert to DATE |

### Transform: Derived Column

**New Columns Added:**
```
source_file = @[User::CurrentFileName]
load_timestamp = GETDATE()
source_system = "HRSA"
```

**Expression Examples:**
```
// Derived Column: source_file
(DT_STR,255,1252)@[User::CurrentFileName]

// Derived Column: load_timestamp  
(DT_DBTIMESTAMP2,7)GETDATE()

// Derived Column: source_system
"HRSA"
```

### Transform: Data Conversion

**Conversions Required:**
| Input Column | Output Alias | Data Type | Notes |
|--------------|--------------|-----------|-------|
| Year | Year_INT | DT_I4 (INT) | Direct conversion |
| Number of deceased... | Deceased_Donors_INT | DT_I4 | Handle "." |
| Number of living... | Living_Donors_INT | DT_I4 | Handle "." |
| Last Refresh Date | Refresh_Date | DT_DBDATE | Parse "December 15, 2025" |

### Transform: Conditional Split (Handle "." as NULL)

**Condition:** Route rows where numeric fields contain "."

```
// Condition 1: Valid numeric row
TRIM([Number of deceased organ donors recovered]) != "." 
&& TRIM([Number of deceased organ donors recovered]) != ""

// Condition 2: Suppressed data row (contains ".")
TRIM([Number of deceased organ donors recovered]) == "."
```

**Output Paths:**
- `ValidRows` → OLE DB Destination
- `SuppressedRows` → Same destination (NULL handling in destination)

### Destination: OLE DB

**Connection:** LocalDB (SQL Server)  
**Table:** `[LiveOnNY_OPO_Analytics].[stg].[Overview_National]`

**Column Mapping:**
| Input Column | Destination Column |
|--------------|-------------------|
| Year_INT | Year |
| Organ | Organ |
| Deceased_Donors_INT | Deceased_Organ_Donors_Recovered |
| Living_Donors_INT | Living_Organ_Donors_Recovered |
| ... | ... |
| source_file | source_file |
| load_timestamp | load_timestamp |

**Error Handling:**
- Error Row Disposition: Redirect row
- Truncation Row Disposition: Redirect row
- Error output → Error table

---

## Data Flow Task: DFT_Load_OPO_POTR

### Why This Table Is Critical

**POTR (Procured Organ Transplant Rate)** is the primary HRSA regulatory metric for OPO performance. OPOs below threshold face regulatory action.

### Source: Flat File

**File:** `Organ_Donation_and_Transplantation_Data_OPO_-_POTR.csv`

**Sample Data:**
```csv
Year,OPO - Name (State),Organ,Procured Organ Transplant Rate,Last Refresh Date,...
2023,"LiveOnNY (NY)",Kidney,87.5,"December 15, 2025",...
2023,"Gift of Life (PA)",Kidney,91.2,"December 15, 2025",...
```

### Transform: Derived Column

```
// Extract state code from OPO name
// Input: "LiveOnNY (NY)"
// Output: "NY"

state_code = RIGHT(TRIM([OPO - Name (State)]), 3)
// Then: SUBSTRING(state_code, 2, 2) to get just "NY"

// Or use FINDSTRING and SUBSTRING:
state_code = SUBSTRING([OPO - Name (State)], 
    FINDSTRING([OPO - Name (State)], "(", 1) + 1, 
    2)
```

### Transform: Data Conversion

```
// Handle percentage values
// Input: "87.5" or "." or ""

Procured_Rate_DECIMAL = 
    [Procured Organ Transplant Rate] == "." ? NULL(DT_NUMERIC,5,2) :
    [Procured Organ Transplant Rate] == "" ? NULL(DT_NUMERIC,5,2) :
    (DT_NUMERIC,5,2)[Procured Organ Transplant Rate]
```

### Row Count Variable

**Purpose:** Capture row count for audit logging

```
@[User::RowCount_OPO_POTR] = @@ROWCOUNT
```

---

## Data Flow Task: DFT_Load_OTC_Outcomes

### Why This Table Is Critical

**Patient and Graft Survival Rates** are CMS quality metrics. Centers with poor outcomes face decertification.

### Source: Flat File

**File:** `Organ_Donation_and_Transplantation_Data_OTC_Outcome_Measures.csv`

### Key Columns

| Column | Business Meaning | Regulatory Importance |
|--------|-----------------|----------------------|
| Pct_Functioning_Graft_30_Days | 30-day graft survival | CMS CoP metric |
| Pct_Functioning_Graft_1_Year | 1-year graft survival | CMS CoP metric |
| Pct_Patients_Alive_30_Days | 30-day patient survival | CMS CoP metric |
| Pct_Patients_Alive_1_Year | 1-year patient survival | CMS CoP metric |

### Transform: Data Conversion

All percentage columns: `DT_STR` → `DT_NUMERIC(5,2)`

Handle suppressed values ("." or empty) as NULL.

---

## Error Handling

### Error Output Configuration

Every Data Flow destination has error output configured:

```xml
<ErrorRowDisposition>RD_RedirectRow</ErrorRowDisposition>
<TruncationRowDisposition>RD_RedirectRow</TruncationRowDisposition>
```

### Error Destination Table

```sql
-- Errors routed here for investigation
CREATE TABLE stg.ETL_Error_Rows (
    error_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    package_name NVARCHAR(100),
    dataflow_task_name NVARCHAR(100),
    source_table NVARCHAR(100),
    error_code INT,
    error_column INT,
    error_description NVARCHAR(4000),
    -- Serialize the problem row as JSON
    Year NVARCHAR(50) NULL,
    Organ NVARCHAR(100) NULL,
    OPO_Name NVARCHAR(200) NULL,
    raw_row_data NVARCHAR(MAX) NULL,
    error_timestamp DATETIME2 DEFAULT GETDATE()
);
```

---

## Variables Used

| Variable | Type | Scope | Purpose |
|----------|------|-------|---------|
| `SourceFilePath` | String | Package | Base path for CSV files |
| `CurrentFileName` | String | Package | Current file being processed |
| `RowCount_Overview_National` | Int32 | Package | Rows loaded |
| `RowCount_OPO_POTR` | Int32 | Package | Rows loaded |
| `RowCount_OTC_Outcomes` | Int32 | Package | Rows loaded |
| `LoadStartTime` | DateTime | Package | For audit logging |
| `PackageExecutionID` | String | Package | Correlation ID |

---

## Pre/Post Execution SQL

### Pre-Execution: Truncate Staging Tables

```sql
-- Executed before Data Flow tasks
TRUNCATE TABLE stg.Overview_National;
TRUNCATE TABLE stg.OPO_POTR;
TRUNCATE TABLE stg.OTC_Outcome_Measures;
-- ... other staging tables

-- Log load start
INSERT INTO stg.Load_History (
    table_name, 
    source_file, 
    load_start_timestamp, 
    load_status, 
    executed_by
)
VALUES (
    'ALL_STAGING_TABLES',
    @[User::SourceFilePath],
    GETDATE(),
    'IN_PROGRESS',
    SYSTEM_USER
);
```

### Post-Execution: Update Audit

```sql
-- Update load history with results
UPDATE stg.Load_History
SET 
    load_end_timestamp = GETDATE(),
    rows_inserted = @[User::TotalRowsLoaded],
    load_status = 'SUCCESS'
WHERE load_id = @[User::LoadID];
```

---

## Connection Manager: FlatFile_Overview_National

### Properties

```xml
<ConnectionManager>
    <Name>FlatFile_Overview_National</Name>
    <ConnectionString>
        C:\Projects\LiveOnNY_OPO_Analytics\data\raw\
        Organ_Donation_and_Transplantation_Data_Overview_-_National.csv
    </ConnectionString>
    <Format>Delimited</Format>
    <ColumnNamesInFirstDataRow>True</ColumnNamesInFirstDataRow>
    <HeaderRowDelimiter>CRLF</HeaderRowDelimiter>
    <TextQualifier>"</TextQualifier>
    <ColumnDelimiter>,</ColumnDelimiter>
    <RowDelimiter>CRLF</RowDelimiter>
    <LocaleID>1033</LocaleID>
    <CodePage>65001</CodePage>
</ConnectionManager>
```

---

## Testing Checklist

- [ ] CSV file exists at expected path
- [ ] All columns map correctly
- [ ] "." values convert to NULL (not error)
- [ ] Date parsing works for "December 15, 2025" format
- [ ] Row counts match source file line count - 1 (header)
- [ ] Audit columns populated correctly
- [ ] Error rows captured (test with intentionally bad data)

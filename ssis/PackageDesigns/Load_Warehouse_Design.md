# Load_Warehouse.dtsx - Package Design

## Overview

**Purpose:** Transform validated staging data into star schema warehouse  
**Pattern:** Dimension loads first, then facts with lookups  
**Execution Time:** ~30 seconds

---

## Control Flow

```
┌─────────────────────────────────────────────────────────────────────┐
│                      LOAD_WAREHOUSE.dtsx                            │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  [SQL Task: Log Warehouse Load Start]                               │
│           │                                                         │
│           ▼                                                         │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │              SEQUENCE: Load Dimensions                       │   │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐          │   │
│  │  │ DFT_Dim_Date│  │DFT_Dim_Organ│  │DFT_Dim_State│   ...    │   │
│  │  └─────────────┘  └─────────────┘  └─────────────┘          │   │
│  └─────────────────────────────────────────────────────────────┘   │
│           │                                                         │
│           ▼                                                         │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │          SEQUENCE: Load SCD Type 2 Dimensions               │   │
│  │  ┌─────────────┐  ┌─────────────────────┐                   │   │
│  │  │ DFT_Dim_OPO │  │DFT_Dim_Transplant_Ctr│                  │   │
│  │  └─────────────┘  └─────────────────────┘                   │   │
│  └─────────────────────────────────────────────────────────────┘   │
│           │                                                         │
│           ▼                                                         │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │              SEQUENCE: Load Fact Tables                      │   │
│  │  ┌───────────────────┐  ┌─────────────────────────────────┐ │   │
│  │  │DFT_Fact_OPO_Perf  │  │DFT_Fact_Center_Outcomes        │ │   │
│  │  └───────────────────┘  └─────────────────────────────────┘ │   │
│  └─────────────────────────────────────────────────────────────┘   │
│           │                                                         │
│           ▼                                                         │
│  [SQL Task: Log Warehouse Load Complete]                            │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

---

## Dimension Loading Strategy

### Order Matters
Dimensions must load BEFORE facts because fact tables use foreign key lookups.

```
1. Dim_Date (static, pre-populated)
2. Dim_Organ (from staging data)
3. Dim_Donor_Type (from staging data)
4. Dim_Geography_State (from staging data)
5. Dim_OPO (SCD Type 2)
6. Dim_Transplant_Center (SCD Type 2)
7. Facts (with lookups to dimensions)
```

---

## Data Flow: DFT_Load_Dim_Organ

### Purpose
Load distinct organ types from staging tables.

### Data Flow Design

```
[OLE DB Source: Distinct Organs from Staging]
         │
         ▼
[Lookup: Check if Organ Exists in Dim]
    ├── Match Found → [Discard or Update]
    └── No Match → [Derived Column: Add Metadata]
                            │
                            ▼
                   [OLE DB Destination: dw.Dim_Organ]
```

### Source Query
```sql
SELECT DISTINCT 
    Organ AS organ_name,
    Organ AS organ_code,  -- Use name as code for simplicity
    CASE 
        WHEN Organ IN ('Heart', 'Kidney', 'Liver', 'Lung', 'Pancreas') THEN 'Solid Organ'
        WHEN Organ LIKE '%-%' THEN 'Multi-Organ'
        ELSE 'Other'
    END AS organ_category,
    CASE 
        WHEN Organ = 'Kidney' THEN 1
        WHEN Organ = 'Liver' THEN 1
        ELSE 0
    END AS is_living_donor_eligible,
    ROW_NUMBER() OVER (ORDER BY Organ) AS sort_order
FROM (
    SELECT Organ FROM stg.Overview_National
    UNION
    SELECT Organ FROM stg.OPO_POTR
    UNION
    SELECT Organ_Transplanted FROM stg.OTC_Outcome_Measures
) AllOrgans
WHERE Organ IS NOT NULL AND Organ != '';
```

### Lookup Configuration
| Property | Value |
|----------|-------|
| Connection | LocalDB |
| Lookup table | `dw.Dim_Organ` |
| Join column | `organ_code` |
| Cache mode | Full cache |
| No match behavior | Redirect rows to no match output |

### Derived Column (for new organs)
```
is_active = (DT_BOOL)1
created_date = GETDATE()
updated_date = GETDATE()
```

---

## Data Flow: DFT_Load_Dim_OPO (SCD Type 2)

### Purpose
Load OPO dimension with historical tracking using Slowly Changing Dimension transform.

### Why SCD Type 2?
OPO names and service areas can change over time. SCD Type 2 preserves history for accurate historical reporting.

### Data Flow Design

```
[OLE DB Source: Distinct OPOs from stg.OPO_POTR]
         │
         ▼
[Derived Column: Parse OPO Name and State]
         │
         ▼
[Slowly Changing Dimension Transform]
    ├── Unchanged → [Discard]
    ├── New Record → [OLE DB Destination: Insert]
    └── Historical Attribute Change → 
            ├── [OLE DB Command: Expire Old Record]
            └── [OLE DB Destination: Insert New Version]
```

### Source Query
```sql
SELECT DISTINCT
    OPO_Name_State AS opo_full_name_with_state,
    -- Extract just the name (before parenthesis)
    RTRIM(LEFT(OPO_Name_State, CHARINDEX('(', OPO_Name_State) - 1)) AS opo_name,
    -- Extract state code (inside parenthesis)
    SUBSTRING(OPO_Name_State, 
              CHARINDEX('(', OPO_Name_State) + 1, 
              CHARINDEX(')', OPO_Name_State) - CHARINDEX('(', OPO_Name_State) - 1) AS opo_state_code,
    -- Generate a code (first 10 chars of name, uppercase, no spaces)
    UPPER(REPLACE(LEFT(RTRIM(LEFT(OPO_Name_State, CHARINDEX('(', OPO_Name_State) - 1)), 10), ' ', '')) AS opo_code
FROM stg.OPO_POTR
WHERE OPO_Name_State IS NOT NULL;
```

### SCD Transform Configuration

| Column | Change Type | Purpose |
|--------|-------------|---------|
| `opo_code` | Business Key | Identifies the OPO |
| `opo_name` | Historical Attribute | Track name changes |
| `opo_state_code` | Historical Attribute | Track state changes |
| `opo_full_name_with_state` | Historical Attribute | Full name tracking |

### SCD Type 2 Behavior
When a historical attribute changes:
1. **Expire old row:** Set `end_date = GETDATE()-1`, `is_current = 0`
2. **Insert new row:** Set `effective_date = GETDATE()`, `end_date = NULL`, `is_current = 1`

### Expire Command (OLE DB Command)
```sql
UPDATE dw.Dim_OPO
SET 
    end_date = GETDATE() - 1,
    is_current = 0,
    updated_date = GETDATE()
WHERE opo_key = ?
AND is_current = 1;
```

---

## Data Flow: DFT_Load_Fact_OPO_Performance

### Purpose
Load OPO performance metrics (POTR) into fact table with dimension lookups.

### Data Flow Design

```
[OLE DB Source: stg.OPO_POTR]
         │
         ▼
[Derived Column: Create Date Key]
    • date_key = Year * 10000 + 101 (Jan 1 of year)
         │
         ▼
[Lookup: Get date_key from Dim_Date]
    • Cache mode: Full
    • No match: Fail component (data integrity)
         │
         ▼
[Lookup: Get opo_key from Dim_OPO]
    • Join on: opo_full_name_with_state
    • Filter: is_current = 1
    • No match: Redirect to error
         │
         ▼
[Lookup: Get organ_key from Dim_Organ]
    • Join on: organ_code = Organ
    • No match: Redirect to error
         │
         ▼
[Derived Column: Add Audit Columns]
    • source_system = "HRSA"
    • load_timestamp = GETDATE()
         │
         ▼
[OLE DB Destination: dw.Fact_OPO_Performance]
         │
[Error Output → stg.ETL_Error_Rows]
```

### Source Query
```sql
SELECT 
    Year,
    OPO_Name_State,
    Organ,
    Procured_Organ_Transplant_Rate,
    source_file,
    load_timestamp AS staging_load_timestamp
FROM stg.OPO_POTR
WHERE Procured_Organ_Transplant_Rate IS NOT NULL;
```

### Derived Column: Date Key
```
// Create date_key in YYYYMMDD format for Jan 1 of the year
date_key_derived = Year * 10000 + 101
// Example: 2023 → 20230101
```

### Lookup: Dim_OPO
| Property | Value |
|----------|-------|
| Lookup table | `dw.Dim_OPO` |
| Join column | `opo_full_name_with_state` |
| Additional filter | `WHERE is_current = 1` |
| Return columns | `opo_key` |
| No match behavior | Redirect rows |

**Why redirect on no match?**
If an OPO in staging doesn't exist in the dimension, it means:
1. Dimension load failed, OR
2. Data quality issue (new OPO not in master list)

Either way, we want to investigate, not silently drop rows.

### Lookup: Dim_Organ
| Property | Value |
|----------|-------|
| Lookup table | `dw.Dim_Organ` |
| Join column | `organ_name` |
| Return columns | `organ_key` |
| No match behavior | Redirect rows |

### Destination Column Mapping
| Source Column | Destination Column |
|---------------|-------------------|
| date_key_derived | date_key |
| opo_key (from lookup) | opo_key |
| organ_key (from lookup) | organ_key |
| Year | year |
| opo_code (from lookup) | opo_code |
| Organ | organ_code |
| Procured_Organ_Transplant_Rate | procured_organ_transplant_rate |
| "HRSA" | source_system |
| GETDATE() | load_timestamp |

---

## Data Flow: DFT_Load_Fact_Center_Outcomes

### Purpose
Load transplant center outcome metrics (survival rates) into fact table.

### Data Flow Design

```
[OLE DB Source: stg.OTC_Outcome_Measures]
         │
         ▼
[Derived Column: Parse Center Name and State]
         │
         ▼
[Lookup: Get center_key from Dim_Transplant_Center]
    • is_current = 1
         │
         ▼
[Lookup: Get donor_type_key from Dim_Donor_Type]
         │
         ▼
[Lookup: Get organ_key from Dim_Organ]
         │
         ▼
[Derived Column: Add Audit Columns]
         │
         ▼
[OLE DB Destination: dw.Fact_Center_Outcomes]
```

### Source Query
```sql
SELECT 
    OTC_Name_State,
    Type AS donor_type,
    Organ_Transplanted,
    Pct_Functioning_Graft_30_Days,
    Pct_Functioning_Graft_1_Year,
    Pct_Patients_Alive_30_Days,
    Pct_Patients_Alive_1_Year,
    Last_Refresh_Date,
    Date_Range_Start,
    Date_Range_End,
    source_file
FROM stg.OTC_Outcome_Measures
WHERE OTC_Name_State IS NOT NULL
  AND Organ_Transplanted IS NOT NULL;
```

### Derived Column: Parse Center
```
// Input: "Mount Sinai Hospital (NY)"
center_name = RTRIM(LEFT([OTC_Name_State], FINDSTRING([OTC_Name_State], "(", 1) - 2))
center_state_code = SUBSTRING([OTC_Name_State], FINDSTRING([OTC_Name_State], "(", 1) + 1, 2)
center_code = UPPER(REPLACE(LEFT(center_name, 10), " ", ""))
```

---

## Error Handling

### Lookup No Match Strategy

| Lookup | No Match Behavior | Rationale |
|--------|-------------------|-----------|
| Dim_Date | Fail component | Date must exist; indicates data issue |
| Dim_OPO | Redirect to error | New OPO needs investigation |
| Dim_Organ | Redirect to error | New organ type needs master data update |
| Dim_Transplant_Center | Redirect to error | New center needs investigation |

### Error Output Table
All lookup failures route to:
```sql
INSERT INTO stg.ETL_Error_Rows (
    package_name,
    dataflow_task_name,
    error_code,
    error_description,
    raw_row_data,
    error_timestamp
)
VALUES (
    'Load_Warehouse',
    @DataFlowTaskName,
    @ErrorCode,
    'Lookup no match: ' + @LookupTable,
    @SerializedRow,  -- JSON representation of row
    GETDATE()
);
```

---

## Pre/Post Execution SQL

### Pre-Execution: Clear Fact Tables (if full reload)
```sql
-- Only for full reload mode
IF @FullReload = 1
BEGIN
    TRUNCATE TABLE dw.Fact_OPO_Performance;
    TRUNCATE TABLE dw.Fact_Center_Outcomes;
    -- Don't truncate dimensions (preserve SCD history)
END

-- Log warehouse load start
INSERT INTO stg.Load_History (table_name, load_start_timestamp, load_status)
VALUES ('WAREHOUSE_LOAD', GETDATE(), 'IN_PROGRESS');
```

### Post-Execution: Update Statistics and Log
```sql
-- Update statistics for query performance
UPDATE STATISTICS dw.Fact_OPO_Performance;
UPDATE STATISTICS dw.Fact_Center_Outcomes;

-- Log completion
UPDATE stg.Load_History
SET 
    load_end_timestamp = GETDATE(),
    rows_inserted = @TotalRowsInserted,
    load_status = 'SUCCESS'
WHERE table_name = 'WAREHOUSE_LOAD'
  AND load_status = 'IN_PROGRESS';
```

---

## Variables Used

| Variable | Type | Scope | Purpose |
|----------|------|-------|---------|
| `FullReload` | Boolean | Package | Truncate facts before load |
| `RowCount_Dim_Organ` | Int32 | Package | Audit |
| `RowCount_Dim_OPO` | Int32 | Package | Audit |
| `RowCount_Fact_OPO_Perf` | Int32 | Package | Audit |
| `RowCount_Fact_Outcomes` | Int32 | Package | Audit |
| `ErrorRowCount` | Int32 | Package | Lookup failures |

---

## Testing Checklist

- [ ] All dimension lookups return valid keys
- [ ] SCD Type 2 correctly expires old records on change
- [ ] New dimension values create new records
- [ ] Fact table row counts match staging (minus errors)
- [ ] Error rows captured with sufficient detail for debugging
- [ ] Date keys correctly generated (YYYYMMDD format)
- [ ] Foreign key constraints satisfied in fact tables

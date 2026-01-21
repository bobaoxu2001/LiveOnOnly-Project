# Validate_Data.dtsx - Package Design

## Overview

**Purpose:** Execute data quality rules and route errors before warehouse load  
**Pattern:** Rule-based validation with error routing  
**Execution Time:** ~30 seconds

---

## Control Flow

```
┌──────────────────────────────────────────────────────────────┐
│                    VALIDATE_DATA.dtsx                        │
├──────────────────────────────────────────────────────────────┤
│                                                              │
│  [SQL Task: Execute Validation Stored Procedure]             │
│           │                                                  │
│           ▼                                                  │
│  [Data Flow: Extract and Route DQ Exceptions]                │
│           │                                                  │
│           ▼                                                  │
│  [SQL Task: Summarize Validation Results]                    │
│           │                                                  │
│           ▼                                                  │
│  [Script Task: Evaluate Pass/Fail Threshold]                 │
│           │                                                  │
│      ┌────┴────┐                                             │
│      │         │                                             │
│  [PASS]     [FAIL]                                           │
│      │         │                                             │
│      ▼         ▼                                             │
│  [Continue]  [Send Alert Email]                              │
│              [Fail Package]                                  │
│                                                              │
└──────────────────────────────────────────────────────────────┘
```

---

## SQL Task: Execute Validation Stored Procedure

**SQL Statement:**
```sql
EXEC stg.usp_Execute_Data_Quality_Checks 
    @LoadID = ?, 
    @FailOnCritical = ?;
```

**Parameter Mapping:**
| Parameter | Variable | Direction |
|-----------|----------|-----------|
| @LoadID | User::LoadID | Input |
| @FailOnCritical | User::FailOnCritical | Input |

**Result Set:**
| Column | Variable |
|--------|----------|
| TotalRulesExecuted | User::TotalRulesExecuted |
| CriticalFailures | User::CriticalFailures |
| WarningCount | User::WarningCount |
| PassedCount | User::PassedCount |

---

## Validation Rules Implemented

### Category 1: NULL Checks (Critical)

| Rule ID | Table | Column | SQL |
|---------|-------|--------|-----|
| DQ001 | Overview_National | Year | `Year IS NULL` |
| DQ002 | Overview_National | Organ | `Organ IS NULL OR Organ = ''` |
| DQ003 | OPO_POTR | Year | `Year IS NULL` |
| DQ004 | OPO_POTR | OPO_Name_State | `OPO_Name_State IS NULL` |
| DQ005 | OTC_Outcome_Measures | OTC_Name_State | `OTC_Name_State IS NULL` |

**Stored Procedure Logic:**
```sql
-- DQ001: NULL Check on Year
INSERT INTO stg.Data_Quality_Exceptions (
    rule_id, table_name, primary_key_values, exception_detail
)
SELECT 
    (SELECT rule_id FROM stg.Data_Quality_Rules WHERE rule_name = 'NULL_CHECK_Year'),
    'stg.Overview_National',
    CONCAT('Year=', ISNULL(CAST(Year AS VARCHAR), 'NULL'), '|Organ=', Organ),
    'Year is NULL'
FROM stg.Overview_National
WHERE Year IS NULL;
```

### Category 2: Range Checks (Warning)

| Rule ID | Table | Column | Valid Range | SQL |
|---------|-------|--------|-------------|-----|
| DQ010 | Overview_National | Year | 2000-2030 | `Year < 2000 OR Year > 2030` |
| DQ011 | OPO_POTR | Rate | 0-100 | `Rate < 0 OR Rate > 100` |
| DQ012 | OTC_Outcome | Survival | 0-100 | `Pct < 0 OR Pct > 100` |

**Stored Procedure Logic:**
```sql
-- DQ011: Range Check on POTR Rate
INSERT INTO stg.Data_Quality_Exceptions (
    rule_id, table_name, primary_key_values, exception_detail
)
SELECT 
    (SELECT rule_id FROM stg.Data_Quality_Rules WHERE rule_name = 'RANGE_CHECK_POTR_Rate'),
    'stg.OPO_POTR',
    CONCAT('Year=', Year, '|OPO=', OPO_Name_State, '|Organ=', Organ),
    CONCAT('Procured_Organ_Transplant_Rate = ', Procured_Organ_Transplant_Rate, ' (expected 0-100)')
FROM stg.OPO_POTR
WHERE Procured_Organ_Transplant_Rate < 0 
   OR Procured_Organ_Transplant_Rate > 100;
```

### Category 3: Business Rules (Info/Warning)

| Rule ID | Table | Rule Description | SQL |
|---------|-------|-----------------|-----|
| DQ020 | Overview_National | Registrations >= Candidates | `Registrations_Added < Candidates_Added` |
| DQ021 | Overview_National | Living donors only for eligible organs | Complex join |
| DQ022 | OPO_POTR | POTR should exist for all OPOs by year | Missing combination check |

**Stored Procedure Logic:**
```sql
-- DQ020: Business Rule - Registrations should be >= Candidates
INSERT INTO stg.Data_Quality_Exceptions (
    rule_id, table_name, primary_key_values, exception_detail
)
SELECT 
    (SELECT rule_id FROM stg.Data_Quality_Rules WHERE rule_name = 'BIZ_RULE_Registrations_GTE_Candidates'),
    'stg.Overview_National',
    CONCAT('Year=', Year, '|Organ=', Organ),
    CONCAT('Registrations (', Registrations_Added, ') < Candidates (', Candidates_Added, ')')
FROM stg.Overview_National
WHERE Registrations_Added < Candidates_Added;
```

### Category 4: Referential Integrity (Critical)

| Rule ID | Parent Table | Child Table | Check |
|---------|--------------|-------------|-------|
| DQ030 | Dim_Organ (reference) | OPO_POTR | Organ exists |
| DQ031 | Dim_State (reference) | Overview_State | State code exists |

**Stored Procedure Logic:**
```sql
-- DQ030: Referential Integrity - Organ must be valid
INSERT INTO stg.Data_Quality_Exceptions (
    rule_id, table_name, primary_key_values, exception_detail
)
SELECT 
    (SELECT rule_id FROM stg.Data_Quality_Rules WHERE rule_name = 'REF_INT_Organ_Valid'),
    'stg.OPO_POTR',
    CONCAT('Year=', Year, '|OPO=', OPO_Name_State, '|Organ=', Organ),
    CONCAT('Invalid Organ: ', Organ)
FROM stg.OPO_POTR p
WHERE NOT EXISTS (
    SELECT 1 FROM dw.Dim_Organ o WHERE o.organ_name = p.Organ
)
AND Organ IS NOT NULL;
```

### Category 5: Duplicate Detection (Critical)

| Rule ID | Table | Business Key | SQL |
|---------|-------|--------------|-----|
| DQ040 | Overview_National | Year + Organ | Group by having count > 1 |
| DQ041 | OPO_POTR | Year + OPO + Organ | Group by having count > 1 |

**Stored Procedure Logic:**
```sql
-- DQ040: Duplicate Primary Key Check
INSERT INTO stg.Data_Quality_Exceptions (
    rule_id, table_name, primary_key_values, exception_detail
)
SELECT 
    (SELECT rule_id FROM stg.Data_Quality_Rules WHERE rule_name = 'DUP_CHECK_Overview_National'),
    'stg.Overview_National',
    CONCAT('Year=', Year, '|Organ=', Organ),
    CONCAT('Duplicate count: ', COUNT(*))
FROM stg.Overview_National
GROUP BY Year, Organ
HAVING COUNT(*) > 1;
```

---

## Data Flow: Route DQ Exceptions

### Purpose
Route critical exceptions to separate error tracking and summarize for alerting.

```
[OLE DB Source: DQ Exceptions with CRITICAL severity]
         │
         ▼
[Conditional Split]
    ├── CRITICAL → [Row Count] → [OLE DB Dest: Critical_Exceptions]
    ├── WARNING → [Row Count] → [Aggregate: Count by Rule]
    └── INFO → [Discard]
         │
         ▼
[Row Count Variables Updated]
    • @CriticalCount
    • @WarningCount
```

### Source Query
```sql
SELECT 
    e.exception_id,
    e.rule_id,
    r.rule_name,
    r.severity,
    e.table_name,
    e.primary_key_values,
    e.exception_detail,
    e.exception_timestamp
FROM stg.Data_Quality_Exceptions e
JOIN stg.Data_Quality_Rules r ON e.rule_id = r.rule_id
WHERE e.exception_timestamp >= @[User::LoadStartTime]
ORDER BY 
    CASE r.severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END,
    e.exception_timestamp;
```

---

## Script Task: Evaluate Pass/Fail

### Purpose
Decide whether to continue to warehouse load or fail the ETL.

### C# Script
```csharp
public void Main()
{
    int criticalCount = (int)Dts.Variables["User::CriticalFailures"].Value;
    bool failOnCritical = (bool)Dts.Variables["User::FailOnCriticalError"].Value;
    
    if (criticalCount > 0 && failOnCritical)
    {
        // Log the failure reason
        Dts.Events.FireError(0, "Validate_Data", 
            $"Data quality validation failed: {criticalCount} critical errors found.", 
            "", 0);
        
        Dts.TaskResult = (int)ScriptResults.Failure;
    }
    else
    {
        // Log warning if there were non-critical issues
        if (criticalCount > 0)
        {
            Dts.Events.FireWarning(0, "Validate_Data",
                $"Data quality validation passed with warnings: {criticalCount} critical errors (FailOnCritical=False)",
                "", 0);
        }
        
        Dts.TaskResult = (int)ScriptResults.Success;
    }
}
```

---

## SQL Task: Summarize Validation Results

### SQL Statement
```sql
-- Generate validation summary for logging
SELECT 
    @TotalRules = COUNT(DISTINCT rule_id),
    @TotalExceptions = COUNT(*),
    @CriticalCount = SUM(CASE WHEN r.severity = 'CRITICAL' THEN 1 ELSE 0 END),
    @WarningCount = SUM(CASE WHEN r.severity = 'WARNING' THEN 1 ELSE 0 END),
    @InfoCount = SUM(CASE WHEN r.severity = 'INFO' THEN 1 ELSE 0 END)
FROM stg.Data_Quality_Exceptions e
JOIN stg.Data_Quality_Rules r ON e.rule_id = r.rule_id
WHERE e.exception_timestamp >= @LoadStartTime;

-- Update load history with validation results
UPDATE stg.Load_History
SET 
    rows_rejected = @TotalExceptions,
    load_status = CASE 
        WHEN @CriticalCount > 0 AND @FailOnCritical = 1 THEN 'FAILED_VALIDATION'
        WHEN @CriticalCount > 0 THEN 'COMPLETED_WITH_ERRORS'
        ELSE 'VALIDATED'
    END
WHERE load_id = @LoadID;
```

---

## Variables Used

| Variable | Type | Scope | Purpose |
|----------|------|-------|---------|
| `LoadID` | Int32 | Package | Current load batch ID |
| `LoadStartTime` | DateTime | Package | Filter for current run's exceptions |
| `CriticalFailures` | Int32 | Package | Count of critical DQ failures |
| `WarningCount` | Int32 | Package | Count of warning DQ issues |
| `FailOnCriticalError` | Boolean | Package | Whether to fail package on critical |
| `TotalRulesExecuted` | Int32 | Package | Audit metric |

---

## Event Handlers

### OnError
```
[SQL Task: Log Error to Load_History]
         │
         ▼
[Send Mail Task: Alert Data Team] (if configured)
```

### OnPostExecute
```
[SQL Task: Log Validation Completion]
```

---

## Validation Report Query

After validation completes, this query provides a human-readable summary:

```sql
-- Validation Summary Report
WITH ValidationSummary AS (
    SELECT 
        r.rule_name,
        r.rule_type,
        r.severity,
        r.table_name,
        COUNT(e.exception_id) AS exception_count,
        MAX(e.exception_timestamp) AS latest_exception
    FROM stg.Data_Quality_Rules r
    LEFT JOIN stg.Data_Quality_Exceptions e 
        ON r.rule_id = e.rule_id
        AND e.exception_timestamp >= @LoadStartTime
    WHERE r.is_active = 1
    GROUP BY r.rule_name, r.rule_type, r.severity, r.table_name
)
SELECT 
    rule_name,
    rule_type,
    severity,
    table_name,
    exception_count,
    CASE 
        WHEN exception_count = 0 THEN '✓ PASS'
        WHEN severity = 'CRITICAL' THEN '✗ FAIL'
        WHEN severity = 'WARNING' THEN '⚠ WARNING'
        ELSE 'ℹ INFO'
    END AS status
FROM ValidationSummary
ORDER BY 
    CASE severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END,
    exception_count DESC;
```

**Sample Output:**
```
rule_name                        | rule_type  | severity | table_name          | exception_count | status
---------------------------------|------------|----------|---------------------|-----------------|--------
NULL_CHECK_Year                  | NULL_CHECK | CRITICAL | stg.Overview_National| 0              | ✓ PASS
NULL_CHECK_Organ                 | NULL_CHECK | CRITICAL | stg.Overview_National| 0              | ✓ PASS
RANGE_CHECK_POTR_Rate            | RANGE      | WARNING  | stg.OPO_POTR        | 3               | ⚠ WARNING
BIZ_RULE_Registrations_GTE_Cand  | BUSINESS   | INFO     | stg.Overview_National| 0              | ✓ PASS
```

---

## Testing Checklist

- [ ] All validation rules execute without SQL errors
- [ ] Critical failures correctly increment @CriticalFailures
- [ ] Package fails when FailOnCriticalError = True and critical issues exist
- [ ] Package succeeds (with warnings) when FailOnCriticalError = False
- [ ] All exceptions logged to stg.Data_Quality_Exceptions
- [ ] Validation summary query returns expected format
- [ ] Email alert triggers on failure (if configured)

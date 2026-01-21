## Lineage, Audit, and Governance Strategy
### LiveOnNY OPO Analytics Project

**Document Version:** 1.0
**Last Updated:** 2026-01-21
**Purpose:** Define data lineage, audit trails, and governance framework
**Compliance Alignment:** HIPAA, HRSA/CMS reporting requirements

---

## Executive Summary

This document establishes the data governance framework for the LiveOnNY OPO Analytics project, ensuring:
- **Full traceability** from source to report
- **Audit readiness** for regulatory inspections
- **Data quality** monitoring and remediation
- **Compliance** with healthcare data governance standards
- **Integration readiness** for enterprise governance tools (Collibra, Microsoft Purview)

---

## 1. DATA LINEAGE FRAMEWORK

### 1.1 Lineage Levels

#### Level 1: Source to Raw (Data Acquisition)
**Process:** External data download from HRSA
**Source System:** HRSA Data Warehouse (data.hrsa.gov)
**Source Format:** Excel (.xlsx)
**Destination:** `/data/raw/Organ_Donation_and_Transplantation_Data.xlsx`

**Lineage Metadata Captured:**
- Source URL: `https://data.hrsa.gov/DataDownload/DD_Files/Organ_Donation_and_Transplantation_Data.xlsx`
- Download timestamp
- File size and checksum
- Official data refresh date (from dataset metadata)
- Data period coverage (start/end dates)

**Traceability Mechanism:**
- Python script: `src/acquire_data.py` logs all downloads
- File naming convention preserves original source name
- Data dictionary documents official source page

**Audit Trail:**
```python
# Logged in acquisition script
logger.info(f"Downloaded: {filename} from {official_url}")
logger.info(f"File size: {file_size} KB")
logger.info(f"Checksum: {checksum}")
```

---

#### Level 2: Raw to Staging (Validation and Standardization)
**Process:** SSIS-style ETL (SQL Server Integration Services pattern)
**Source:** `/data/raw/*.csv` (exported from Excel)
**Destination:** `stg.*` schema tables in SQL Server database

**Transformation Rules:**
1. **Null Handling:** "." → NULL
2. **Field Naming:** Standardize to snake_case, preserve business meaning
3. **Data Type Casting:** String → INT/DECIMAL/DATE as appropriate
4. **Audit Column Addition:**
   - `source_system = 'HRSA'`
   - `source_file = original filename`
   - `load_timestamp = GETDATE()`
   - `record_hash = MD5(concatenated business keys + measures)`

**Lineage Metadata Captured:**
- ETL execution ID (from `stg.Load_History`)
- Rows read vs. rows inserted
- Rejected rows count and reason
- Transformation start/end timestamps
- Executing user/service account

**Traceability Table:**
```sql
stg.Load_History
- load_id (PK)
- table_name
- source_file
- load_start_timestamp
- load_end_timestamp
- rows_read
- rows_inserted
- rows_updated
- rows_rejected
- load_status (SUCCESS/FAILED/IN_PROGRESS)
- error_message
- executed_by
```

**Example Lineage Query:**
```sql
-- Trace a specific record back to source file
SELECT
    s.Year,
    s.Organ,
    s.Deceased_Organ_Donors_Recovered,
    s.source_file,
    s.load_timestamp,
    lh.load_id,
    lh.executed_by
FROM stg.Overview_National s
INNER JOIN stg.Load_History lh
    ON s.source_file = lh.source_file
    AND s.load_timestamp >= lh.load_start_timestamp
    AND s.load_timestamp <= lh.load_end_timestamp
WHERE s.Year = 2023 AND s.Organ = 'Kidney';
```

---

#### Level 3: Staging to Warehouse (Dimensional Modeling)
**Process:** Transform staging data into star schema
**Source:** `stg.*` schema
**Destination:** `dw.*` schema (dimensions and facts)

**Transformation Rules:**
1. **Dimension Loading:**
   - Generate surrogate keys
   - Handle Slowly Changing Dimensions (Type 2 for OPO, Transplant Centers)
   - Standardize descriptive attributes
   - Maintain business keys for traceability

2. **Fact Loading:**
   - Join to dimensions via business keys
   - Replace business keys with surrogate keys
   - Preserve business keys in fact table for lineage
   - Aggregate only where explicitly defined

**Lineage Metadata Captured:**
- Source staging table and columns
- Transformation logic (SQL code)
- Dimension lookups performed
- Records inserted/updated in each fact table
- Load timestamp

**SCD Type 2 Tracking Example:**
```sql
-- Track OPO name changes over time
SELECT
    opo_key, -- Surrogate key
    opo_code, -- Business key
    opo_name,
    effective_date,
    end_date,
    is_current
FROM dw.Dim_OPO
WHERE opo_code = 'LIVEONNY'
ORDER BY effective_date;
```

**Lineage Preserved in Fact Tables:**
```sql
-- Fact table design includes business keys for lineage
dw.Fact_Transplant
- transplant_key (Surrogate PK)
- date_key (FK to Dim_Date)
- organ_key (FK to Dim_Organ)
- year (Business key - preserved)
- organ_code (Business key - preserved)
- source_system (Audit - always 'HRSA')
- load_timestamp (Audit)
```

---

#### Level 4: Warehouse to Reports (KPI Calculation)
**Process:** SQL views and queries for SSRS/Power BI
**Source:** `dw.*` schema
**Destination:** `dw.vw_KPI_*` views and SSRS reports

**Transformation Rules:**
- No data storage - views only
- KPI calculation logic embedded in view definition
- Business rules documented in `kpi_definitions.md`

**Lineage Metadata:**
- View DDL stored in source control (Git)
- View comments reference source tables and business logic
- KPI definition document maps each KPI to source tables

**Example KPI Lineage:**
```sql
-- KPI: Waitlist Mortality Rate
-- Source: stg.Waitlist_OTC_Removal_Reasons
-- Calculation: (Died / Total Removals) * 100
-- Documented in: docs/kpi_definitions.md (KPI 3.4)

CREATE VIEW dw.vw_KPI_Waitlist_Mortality AS
SELECT
    Transplant_Center_State,
    Organ_Type,
    Died,
    (Transferred_To_Another_Center + ... + Died + ...) AS total_removals,
    CAST(Died AS FLOAT) / NULLIF(total_removals, 0) * 100 AS waitlist_mortality_rate_pct
FROM stg.Waitlist_OTC_Removal_Reasons;
```

---

### 1.2 End-to-End Lineage Example

**Use Case:** Track "2023 Kidney Transplants in New York" from source to dashboard

```
[HRSA Website]
  └─ data.hrsa.gov/DataDownload/.../Organ_Donation_and_Transplantation_Data.xlsx
     │
     ├─ Downloaded by: src/acquire_data.py (2026-01-21 14:34)
     │  Logged in: data/raw/Organ_Donation_and_Transplantation_Data.xlsx
     │
     └─> [Raw CSV Export]
        └─ data/raw/Organ_Donation_and_Transplantation_Data_Overview_-_State.csv
           │
           ├─ Loaded by: SSIS Package "Load_Staging_Overview_State"
           │  Into: stg.Overview_State
           │  Load ID: 12345 (stg.Load_History)
           │  Timestamp: 2026-01-21 15:00:00
           │  Rows Inserted: 7,866
           │
           └─> [Staging Table]
              └─ stg.Overview_State
                 WHERE Year = 2023 AND State_Of_Residence_Code = 'NY' AND Organ = 'Kidney'
                 │
                 ├─ Transformed by: SQL script "transform_fact_transplant.sql"
                 │  Into: dw.Fact_Transplant
                 │  Joined with: dw.Dim_Date, dw.Dim_Geography_State, dw.Dim_Organ
                 │
                 └─> [Warehouse Fact Table]
                    └─ dw.Fact_Transplant
                       WHERE year = 2023 AND state_code = 'NY' AND organ_code = 'KIDNEY'
                       │
                       ├─ Queried by: dw.vw_KPI_Geographic_Distribution
                       │
                       └─> [KPI View]
                          └─ dw.vw_KPI_Geographic_Distribution
                             │
                             └─> [SSRS Report]
                                └─ "Transplants by State - 2023"
                                   Dashboard: "Executive KPI Summary"
```

**Traceability Query:**
```sql
-- Full lineage query
SELECT
    'HRSA Website' AS lineage_level_1,
    s.source_file AS lineage_level_2,
    'stg.Overview_State' AS lineage_level_3,
    'dw.Fact_Transplant' AS lineage_level_4,
    'dw.vw_KPI_Geographic_Distribution' AS lineage_level_5,
    f.year,
    g.state_code,
    o.organ_code,
    f.transplant_recipients,
    f.load_timestamp AS fact_load_timestamp,
    s.load_timestamp AS staging_load_timestamp
FROM dw.Fact_Transplant f
INNER JOIN dw.Dim_Geography_State g ON f.state_key = g.state_key
INNER JOIN dw.Dim_Organ o ON f.organ_key = o.organ_key
INNER JOIN stg.Overview_State s
    ON f.year = s.Year
    AND f.state_code = s.State_Of_Residence_Code
    AND f.organ_code = s.Organ
WHERE f.year = 2023 AND g.state_code = 'NY' AND o.organ_code = 'KIDNEY';
```

---

## 2. AUDIT TRAIL FRAMEWORK

### 2.1 Audit Requirements

**Regulatory Requirements:**
- **HIPAA:** No PHI in this dataset (de-identified aggregate data), but audit practices align with HIPAA standards
- **HRSA/CMS:** Ability to explain data sources, transformations, and calculations for reported metrics
- **OPO Performance Metrics:** Full traceability for POTR and other regulatory KPIs

**Audit Questions We Must Answer:**
1. "Where did this number come from?" → **Lineage query**
2. "When was this data loaded?" → **Load timestamp in audit columns**
3. "Who loaded this data?" → **executed_by in Load_History**
4. "Has this data changed since last load?" → **record_hash comparison**
5. "Were there any data quality issues?" → **Data_Quality_Exceptions table**
6. "What validation rules were applied?" → **Data_Quality_Rules table**

### 2.2 Audit Tables

#### stg.Load_History
**Purpose:** Track every ETL execution
**Retention:** 2 years minimum (regulatory requirement)
**Indexes:** `table_name`, `load_start_timestamp`

**Sample Query:**
```sql
-- Audit: Show all loads for a specific table in the last 30 days
SELECT * FROM stg.Load_History
WHERE table_name = 'stg.Overview_National'
  AND load_start_timestamp >= DATEADD(day, -30, GETDATE())
ORDER BY load_start_timestamp DESC;
```

#### stg.Data_Quality_Rules
**Purpose:** Define all validation rules
**Maintenance:** Version controlled in Git
**Review Frequency:** Quarterly

**Sample Query:**
```sql
-- Audit: List all critical validation rules
SELECT rule_id, rule_name, rule_description, table_name, severity
FROM stg.Data_Quality_Rules
WHERE severity = 'CRITICAL' AND is_active = 1;
```

#### stg.Data_Quality_Exceptions
**Purpose:** Log every validation failure
**Retention:** 2 years minimum
**Remediation:** Track resolution status

**Sample Query:**
```sql
-- Audit: Show open data quality exceptions
SELECT
    e.exception_id,
    r.rule_name,
    e.table_name,
    e.primary_key_values,
    e.exception_timestamp,
    e.resolution_status
FROM stg.Data_Quality_Exceptions e
INNER JOIN stg.Data_Quality_Rules r ON e.rule_id = r.rule_id
WHERE e.resolution_status = 'OPEN'
ORDER BY e.exception_timestamp DESC;
```

### 2.3 Change Tracking

**Slowly Changing Dimensions (Type 2):**
- OPO dimension tracks name changes, mergers, closures
- Transplant Center dimension tracks name changes, ownership changes
- Each row has `effective_date`, `end_date`, `is_current`

**Fact Table Updates:**
- Facts are **immutable** once loaded
- Corrections require new load with updated source data
- Historical facts preserved for audit

**Configuration Changes:**
- All SQL DDL in Git (version control)
- Database schema changes require change request
- Rollback plan documented

---

## 3. DATA GOVERNANCE FRAMEWORK

### 3.1 Data Stewardship

**Data Owner:** LiveOnNY Chief Medical Officer (policy decision)
**Data Steward:** Data Science Analyst (day-to-day management)
**Data Custodian:** IT/Database Administrator (technical implementation)

**Responsibilities:**

| Role | Responsibilities |
|------|------------------|
| **Data Owner** | - Approve data access requests<br>- Define data retention policies<br>- Escalation point for data issues<br>- Regulatory compliance oversight |
| **Data Steward** | - Monitor data quality<br>- Maintain data dictionary<br>- Investigate data anomalies<br>- Coordinate with source systems (HRSA) |
| **Data Custodian** | - Database backups and recovery<br>- Security and access control<br>- Performance tuning<br>- Technical troubleshooting |

### 3.2 Data Quality Standards

**Dimensions of Data Quality:**

| Dimension | Definition | Measurement | Target |
|-----------|------------|-------------|--------|
| **Completeness** | Required fields populated | % of non-null critical fields | >95% |
| **Accuracy** | Data matches source | Reconciliation checks pass | 100% |
| **Consistency** | Values within valid range | Validation rules pass | 100% |
| **Timeliness** | Data loaded within SLA | Days since data refresh | <30 days |
| **Uniqueness** | No duplicate records | Duplicate key checks pass | 100% |
| **Referential Integrity** | Foreign keys valid | Orphaned records | 0 |

**Measurement Dashboard:**
```sql
-- Data Quality Dashboard Query
SELECT
    'Completeness' AS quality_dimension,
    COUNT(*) AS total_records,
    SUM(CASE WHEN critical_fields_complete THEN 1 ELSE 0 END) AS passing_records,
    CAST(SUM(CASE WHEN critical_fields_complete THEN 1 ELSE 0 END) AS FLOAT) / COUNT(*) * 100 AS score_pct
FROM (
    SELECT
        CASE WHEN Year IS NOT NULL AND Organ IS NOT NULL
             AND Deceased_Organ_Donors_Recovered IS NOT NULL THEN 1 ELSE 0 END AS critical_fields_complete
    FROM stg.Overview_National
) sub;
```

### 3.3 Metadata Management

**Metadata Catalog:**

| Metadata Type | Storage Location | Update Frequency |
|---------------|------------------|------------------|
| **Business Metadata** | `docs/data_dictionary.md` | Per data refresh |
| **Technical Metadata** | SQL Server system tables | Automatic |
| **Operational Metadata** | `stg.Load_History` | Per ETL run |
| **Data Lineage** | `docs/lineage_and_audit.md` | Quarterly review |

**Integration with Enterprise Tools:**

**Microsoft Purview Integration:**
```
# Purview can scan SQL Server database to auto-discover:
- Tables and columns
- Data lineage via query parsing
- Data classification (PII, PHI - none in this dataset)
- Data sensitivity labels
```

**Collibra Integration:**
```
# Manual catalog entries or API integration:
- Business glossary terms (Organ, OPO, POTR, etc.)
- Data dictionary import
- Data stewardship assignments
- Data quality rule documentation
- Lineage diagrams
```

### 3.4 Access Control and Security

**Data Classification:** Public (de-identified aggregate data)
**Access Model:** Role-Based Access Control (RBAC)

**Recommended SQL Server Roles:**

| Role | Permissions | Typical Users |
|------|-------------|---------------|
| `db_datareader` | SELECT on dw.* | Analysts, Report Users |
| `stg_writer` | SELECT, INSERT, UPDATE on stg.* | ETL Service Accounts |
| `dw_writer` | SELECT, INSERT, UPDATE on dw.* | ETL Service Accounts |
| `db_ddladmin` | CREATE, ALTER, DROP | Database Administrators |

**Audit Logging:**
- Enable SQL Server Audit for all DDL and DML operations
- Retain audit logs for 2 years minimum
- Monthly review of access patterns

**Sample Audit Query:**
```sql
-- Review who accessed sensitive tables
SELECT
    event_time,
    server_principal_name AS user_name,
    database_name,
    object_name AS table_name,
    statement
FROM sys.fn_get_audit_file('C:\AuditLogs\*.sqlaudit', DEFAULT, DEFAULT)
WHERE object_name LIKE '%OPO_POTR%' OR object_name LIKE '%Outcome_Measures%'
ORDER BY event_time DESC;
```

---

## 4. COMPLIANCE AND REGULATORY ALIGNMENT

### 4.1 HIPAA Compliance

**Status:** Low Risk (De-identified Data)

**Justification:**
- Dataset contains **aggregate counts only**
- No patient identifiers (names, dates, addresses, etc.)
- No small cell sizes that could enable re-identification
- HRSA applies suppression rules (<11 counts)

**Alignment with HIPAA Safe Harbor:**
- ✅ No names, geographic subdivisions smaller than state (except county for OPO service areas, which is de-identified)
- ✅ No dates except years
- ✅ No contact information
- ✅ No identifiers

**Ongoing Compliance:**
- If patient-level data is added in the future (e.g., STAR Files), full HIPAA BAA required
- Access controls follow HIPAA minimum necessary principle
- Audit logs track all data access

### 4.2 HRSA/CMS Reporting Requirements

**Regulatory Reports Supported:**
- HRSA OPO Performance Metrics (POTR, donor recovery)
- CMS Transplant Center Conditions of Participation (graft/patient survival)
- OPTN Annual Reports

**Audit Readiness:**
- All KPIs traceable to source data
- Calculation logic documented and version-controlled
- Data quality checks ensure accuracy
- Lineage queries available for regulator requests

**Sample Regulatory Response:**
```
Regulator Question:
"Please explain the source and calculation for your reported POTR for OPO XYZ in 2023."

Response:
1. Source: HRSA Organ Donation and Transplantation Data (data.hrsa.gov)
   - Downloaded: 2026-01-21
   - Data Refresh Date: 2025-12-15
   - File: Organ_Donation_and_Transplantation_Data.xlsx, Sheet: "OPO - POTR"

2. Lineage:
   - Raw file: /data/raw/Organ_Donation_and_Transplantation_Data_OPO_-_POTR.csv
   - Staging table: stg.OPO_POTR
   - Fact table: dw.Fact_OPO_Performance
   - KPI view: dw.vw_KPI_POTR_By_OPO

3. Calculation:
   - POTR = (Organs Transplanted / Organs Procured) × 100
   - Value directly provided by HRSA in source dataset
   - No additional transformation applied

4. Supporting Query:
   [Attach lineage SQL query showing exact record]

5. Validation:
   - Data quality rule #4 checks POTR is between 0-100
   - No exceptions found for this OPO-year-organ combination
```

---

## 5. FUTURE STATE: INTEGRATION WITH LIVEONNY OPERATIONAL DATA

**Phase 2 Enhancement Opportunities:**

### 5.1 Internal Data Integration

**LiveOnNY Operational Data Sources:**
- Referral management system
- Donor consent tracking
- Organ allocation decisions
- Recovery timelines
- Clinical outcomes (if available)

**Integration Approach:**
1. **Conformed Dimensions:** Use same OPO, Organ, Date dimensions
2. **Separate Fact Tables:** `dw.Fact_LiveOnNY_Referrals`, `dw.Fact_LiveOnNY_Recoveries`
3. **Lineage Linking:** Track which national statistics relate to LiveOnNY activity

### 5.2 Advanced Analytics

**With Patient-Level Data (OPTN STAR Files):**
- Survival curve analysis (Kaplan-Meier)
- Risk-adjusted outcome metrics
- Predictive modeling (organ utilization likelihood)

**Governance Requirements:**
- Data Use Agreement with OPTN
- Enhanced HIPAA compliance (Limited Dataset)
- Additional access controls
- IRB approval if research use

---

## 6. DOCUMENTATION STANDARDS

### 6.1 Version Control

**Git Repository Structure:**
```
LiveOnNY_OPO_Analytics/
├── .git/
├── docs/                   # All documentation (Markdown)
├── sql/                    # DDL scripts (versioned)
├── src/                    # Python scripts (versioned)
├── data/raw/               # Data files (not in Git, too large)
├── data/staging/           # Derived files (not in Git)
└── README.md
```

**Commit Standards:**
- Descriptive commit messages
- Tag releases (e.g., v1.0, v1.1)
- Branch for major changes, merge after review

### 6.2 Documentation Change Log

All documentation files include:
- Version number
- Last updated date
- Author
- Change log table

**Example:**

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | 2026-01-21 | Allen Xu | Initial documentation |

---

## 7. REFERENCES

1. **HIPAA Privacy Rule:** https://www.hhs.gov/hipaa/for-professionals/privacy/index.html
2. **HRSA Data Governance:** https://data.hrsa.gov/
3. **OPTN Policies:** https://optn.transplant.hrsa.gov/policies-bylaws/
4. **CMS Conditions of Participation:** https://www.cms.gov/
5. **DAMA-DMBOK (Data Management Body of Knowledge):** Industry standard for data governance

---

**Document Status:** Complete for Phase 1
**Next Review Date:** Quarterly after production deployment
**Owner:** Data Science Analyst (LiveOnNY)

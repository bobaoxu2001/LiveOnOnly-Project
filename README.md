# LiveOnNY OPO Analytics

**Healthcare Data Warehouse & ETL Demo Project**

[![SQL Server](https://img.shields.io/badge/SQL%20Server-2022-blue)](https://www.microsoft.com/sql-server)
[![SSIS](https://img.shields.io/badge/SSIS-2022-green)](https://docs.microsoft.com/sql/integration-services)
[![Data Source](https://img.shields.io/badge/Data-HRSA%20Public-orange)](https://data.hrsa.gov)

**Author:** Allen Xu

---

## Project Overview

A **production-style analytics pipeline** for organ procurement and transplantation metrics, emphasizing **auditability**, **lineage**, and **validation patterns** common in regulated environments.

This demo uses **public HRSA datasets** to simulate OPO-style reporting and governance patterns (not LiveOnNY internal donor records).

### Technical Stack

| Category | Tools |
|----------|-------|
| **Database** | SQL Server 2022 (T-SQL) |
| **ETL** | SSIS - 4 packages |
| **Reporting** | SSRS paginated reports |
| **Dashboards** | Power BI (star schema) |
| **Governance** | Collibra/Purview-ready metadata & lineage documentation (blueprint) |
| **Automation** | Power Automate, Python |

### Key Features

- **Real HRSA Data:** ~16,000 total rows across 12 CSV extracts (after standard cleaning)
- **Star Schema Warehouse:** 7 dimensions, 5 fact tables, SCD Type 2 pattern
- **Data Quality Framework:** 15+ validation rules implemented in SQL stored procedures
- **Full Audit Trail:** Every record traceable to source file and load timestamp
- **Compliance-Oriented Patterns:** Auditability, lineage, validation designed for regulated environments

---

## Business Context

**LiveOnNY** is an Organ Procurement Organization (OPO) serving the New York metropolitan area. This demo solution simulates support for:

- **HRSA Regulatory Reporting:** Procured Organ Transplant Rate (POTR)
- **CMS Quality Metrics:** Patient and graft survival rates
- **Operational Analytics:** Donor activity, transplant throughput
- **Waitlist Management:** Mortality tracking, demand forecasting

---

## Data Source

| Property | Value |
|----------|-------|
| **Source** | HRSA (Health Resources & Services Administration) |
| **Dataset** | Organ Donation and Transplantation Data |
| **Records** | ~15,967 total rows across 12 CSV extracts |
| **Period** | January 2020 - August 2025 (per HRSA data range) |
| **URL** | https://data.hrsa.gov/topics/health-systems/organ-donation/ |

Row counts reflect total records across the 12 HRSA CSV extracts after standard cleaning (null handling, type normalization).

Critical metrics included:
- **OPO POTR** - Primary HRSA regulatory metric
- **OTC Outcome Measures** - CMS patient/graft survival

---

## Project Structure

```
LiveOnNY_OPO_Analytics/
│
├── sql/                                   # SQL Server DDL & Queries
│   ├── ddl_staging.sql                    # 11 staging tables + 3 audit tables
│   ├── ddl_warehouse.sql                  # Star schema (7 dims + 5 facts)
│   └── kpi_queries.sql                    # 20+ KPI views
│
├── ssis/                                  # SSIS ETL Project
│   ├── LiveOnNY_ETL.sln                   # Visual Studio solution
│   ├── LiveOnNY_ETL/
│   │   ├── Master_Control.dtsx            # Orchestration package
│   │   ├── Load_Staging.dtsx              # CSV → Staging
│   │   ├── Validate_Data.dtsx             # Data quality checks
│   │   └── Load_Warehouse.dtsx            # Staging → Warehouse (SCD Type 2)
│   ├── PackageDesigns/                    # Package design specifications
│   └── Scripts/                           # Supporting SQL scripts
│
├── ssrs/                                  # SSRS Reports
│   ├── RPT_POTR_Monthly.rdl               # HRSA compliance report
│   └── RPT_Executive_Summary.rdl          # Executive dashboard
│
├── powerbi/                               # Power BI artifacts
│   ├── measures.dax                       # DAX measures
│   ├── data_model.json                    # Star schema definition
│   └── output/LiveOnNY_Dashboard.html     # Interactive dashboard demo
│
├── automation/                            # Power Automate documentation
│
├── src/
│   ├── acquire_data.py                    # HRSA data download script
│   └── api_ingestion.py                   # (Stub) Placeholder for hospital API patterns
│
├── data/raw/                              # 12 HRSA CSV files
│
└── docs/
    ├── data_dictionary.md                 # 100+ fields documented
    ├── kpi_definitions.md                 # 25+ KPIs with formulas
    ├── lineage_and_audit.md               # Governance framework
    └── DATA_GOVERNANCE_INTEGRATION.md     # Collibra/Purview blueprint
```

---

## Architecture

### ETL Pipeline

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   HRSA CSV  │───▶│   Staging   │───▶│  Validation │───▶│  Warehouse  │
│   Files     │    │   Tables    │    │   Rules     │    │  Star Schema│
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
                          │                  │                  │
                          ▼                  ▼                  ▼
                   ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
                   │ Load_History│    │ DQ_Exceptions│   │  KPI Views  │
                   │  (Audit)    │    │  (Errors)    │   │  (Reports)  │
                   └─────────────┘    └─────────────┘    └─────────────┘
```

### Data Quality Rules (Implemented in `ssis/Scripts/data_validation_sp.sql`)

| Rule Type | Count | Example |
|-----------|-------|---------|
| NULL Checks | 5 | Year, Organ, OPO_Name cannot be NULL |
| Range Checks | 4 | POTR must be 0-100% |
| Business Rules | 3 | Registrations ≥ Candidates |
| Referential | 2 | Valid organ types |
| Duplicates | 1 | No duplicate primary keys |

All rules are implemented as SQL stored procedure `stg.usp_Execute_Data_Quality_Checks` and log exceptions to `stg.Data_Quality_Exceptions`.

### Governance

- **Lineage:** Source file → Staging → Warehouse → Report (tracked via audit columns)
- **Audit:** `stg.Load_History` tracks every ETL execution
- **Exceptions:** `stg.Data_Quality_Exceptions` logs all validation failures
- **Blueprint:** Metadata structure designed for Collibra/Purview integration (no enterprise instance required)

---

## Key SQL Artifacts

### Staging Tables (11)
- `stg.Overview_National` - National transplant activity
- `stg.OPO_POTR` - OPO performance metrics
- `stg.OTC_Outcome_Measures` - Center survival rates
- Plus 8 additional tables

### Warehouse Tables (13)
- **Dimensions:** Date, State, County, Organ, Donor Type, OPO (SCD2), Transplant Center (SCD2)
- **Facts:** Organ Donation, Transplant, Waitlist, OPO Performance, Center Outcomes
- **Bridge:** OPO Service Area (many-to-many)

### KPI Views (20+)
- `dw.vw_KPI_POTR_By_OPO` - HRSA regulatory metric
- `dw.vw_KPI_Patient_Survival` - CMS quality metric
- `dw.vw_KPI_Waitlist_Mortality_Ranking` - Quality indicator
- `dw.vw_Executive_KPI_Dashboard` - Summary view

---

## SSIS Packages

| Package | Purpose | Key Components |
|---------|---------|----------------|
| `Master_Control.dtsx` | Orchestration | Execute Package Tasks, Event Handlers |
| `Load_Staging.dtsx` | Extract & Load | Flat File Source, Derived Column, Data Conversion |
| `Validate_Data.dtsx` | Data Quality | SQL Task (executes validation SP), error logging |
| `Load_Warehouse.dtsx` | Transform | Lookup, SCD Type 2 pattern, OLE DB Destination |

---

## SSRS Reports

| Report | Audience | Frequency |
|--------|----------|-----------|
| POTR Monthly | HRSA compliance | Monthly |
| Executive Summary | Leadership | Monthly |

---

## Quick Start

```bash
# 1. Clone repository
git clone <your-github-url>/LiveOnNY_OPO_Analytics.git

# 2. Download HRSA data
python3 src/acquire_data.py

# 3. Create database and run DDL
# Execute in SQL Server:
#   sql/ddl_staging.sql
#   sql/ddl_warehouse.sql
#   sql/kpi_queries.sql

# 4. Load data via SSIS or BULK INSERT

# 5. Run validation
# EXEC stg.usp_Execute_Data_Quality_Checks;

# 6. Query KPIs
# SELECT * FROM dw.vw_Executive_KPI_Dashboard;
```

---

## Sample Queries

### POTR by OPO (Regulatory Metric)
```sql
SELECT 
    Year,
    OPO_Name_State,
    Organ,
    Procured_Organ_Transplant_Rate AS POTR,
    CASE WHEN Procured_Organ_Transplant_Rate < 75 
         THEN 'Below Threshold' ELSE 'Meets' END AS Status
FROM stg.OPO_POTR
WHERE Year = 2024 AND Organ = 'Kidney'
ORDER BY Procured_Organ_Transplant_Rate DESC;
```

### End-to-End Lineage Query
```sql
-- Trace any metric back to source
SELECT 
    'POTR' AS metric,
    source_file,
    load_timestamp,
    'stg.OPO_POTR' AS staging_table,
    'dw.Fact_OPO_Performance' AS warehouse_table
FROM stg.OPO_POTR
WHERE Year = 2024 AND OPO_Name_State LIKE '%LiveOnNY%';
```

---

## Documentation

| Document | Description |
|----------|-------------|
| [data_dictionary.md](docs/data_dictionary.md) | 100+ field definitions |
| [kpi_definitions.md](docs/kpi_definitions.md) | 25+ KPI formulas |
| [lineage_and_audit.md](docs/lineage_and_audit.md) | Governance framework |
| [DATA_GOVERNANCE_INTEGRATION.md](docs/DATA_GOVERNANCE_INTEGRATION.md) | Collibra/Purview blueprint |

---

## Author

**Allen Xu**

---

## Data Attribution

Data sourced from:
- **HRSA** (Health Resources and Services Administration)
- **OPTN** (Organ Procurement and Transplantation Network)

Public domain per data.gov terms.

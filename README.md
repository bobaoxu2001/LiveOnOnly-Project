# LiveOnNY OPO Analytics

Healthcare data engineering and analytics demo for Organ Procurement Organization (OPO) reporting, built with SQL Server, SSIS, SSRS, and Power BI-style interactive visualization.

[![SQL Server](https://img.shields.io/badge/SQL%20Server-2022-blue)](https://www.microsoft.com/sql-server)
[![SSIS](https://img.shields.io/badge/SSIS-2022-green)](https://learn.microsoft.com/sql/integration-services/)
[![HRSA Data](https://img.shields.io/badge/Data-HRSA%20Public-orange)](https://data.hrsa.gov)

**Author:** Allen Xu  
**Enhanced by agent workflow:** Feb 2026

---

## 1) What changed in this enhancement pass

This iteration focused on your request to:
- review all project areas,
- use a bigger dataset,
- deliver a bigger project scope,
- improve result quality,
- and provide better visualization.

### Delivered

1. **Repository-wide review** with practical status and upgrade notes (see section 2).
2. **New larger processed dataset pipeline** (`src/build_enhanced_dataset.py`):
   - Converts yearly metrics to monthly grain with deterministic allocation.
   - Produces analysis-ready tables in `data/processed/`.
3. **Enhanced dashboard generator** (`powerbi/generate_visualizations.py`):
   - Uses processed monthly data.
   - Adds forecasting, US map, heatmap, distribution analysis, state efficiency scatter, ranking, and risk table.
4. **Updated output dashboard** at:
   - `powerbi/output/LiveOnNY_Dashboard.html`

---

## 2) Review of all projects (current status)

| Project Area | Current Maturity | Strengths | Main Gaps / Next Improvement |
|---|---|---|---|
| **SQL Warehouse (`sql/`)** | Strong | Star schema, KPI views, audit-aware model | Add partitioning/index tuning for larger historical workloads |
| **SSIS ETL (`ssis/`)** | Strong | Multi-package orchestration, validation flow, audit/error handling patterns | Add incremental loading strategy (currently closer to full-refresh patterns) |
| **SSRS Reporting (`ssrs/`)** | Good | Compliance-oriented paginated reports | Extend interactivity and drill-through pathways |
| **Power BI / Visualization (`powerbi/`)** | **Upgraded in this pass** | Existing KPI dashboard now expanded with advanced analytics visuals | Add publish/deploy pipeline and embedded filters for operational users |
| **Automation / API (`automation/`, `src/api_ingestion.py`)** | Medium | Good integration blueprint | Connect live external APIs and schedule data contracts |
| **Data Acquisition (`src/acquire_data.py`)** | Good | Pulls official HRSA workbook and exports CSV sheets | Add multi-source enrichment (Census/CMS/OPTN APIs) |

---

## 3) Bigger dataset and bigger project scope

### Source data (raw)

- **12 HRSA source CSV extracts**
- **18,195 raw rows**
- Coverage window in current files: **2020-2025** (latest year partial through month 8)

### New processed analytics layer

Created by: `src/build_enhanced_dataset.py`

### Output tables
- `data/processed/national_annual_metrics.csv`
- `data/processed/state_annual_metrics.csv`
- `data/processed/opo_annual_metrics.csv`
- `data/processed/national_monthly_metrics.csv`
- `data/processed/state_monthly_metrics.csv`
- `data/processed/opo_monthly_metrics.csv`
- `data/processed/enhanced_analytics_dataset.csv`
- `data/processed/dataset_summary.json`

### Data scale improvement

| Layer | Rows |
|---|---:|
| Raw HRSA input (12 files) | 18,195 |
| Enhanced unified monthly dataset | 88,016 |
| Expansion factor | **4.84x** |

> Note: Monthly rows are modeled from annual public metrics using deterministic weights; this increases analytical granularity without claiming synthetic rows are directly observed transactions.

---

## 4) Better results snapshot (latest generated run)

From latest processed output (`2025` through month `8`):

- **YTD deceased donors:** 11,291 (**-1.1%** vs same-month prior year)
- **YTD deceased transplant recipients:** 26,999 (**+2.0%** vs same-month prior year)
- **Average POTR:** 85.9%
- **At-risk OPOs (any organ POTR < 75%):** 35
- Coverage in enhanced dashboard:
  - **56 states/territories**
  - **55 OPOs**

---

## 5) Better visualization suite

`powerbi/generate_visualizations.py` now produces an advanced HTML dashboard with:

1. **Annual trend + 3-year linear forecast** (donors and transplants)
2. **US choropleth map** (state-level donor intensity)
3. **Organ-year heatmap** (transplant recipients)
4. **State efficiency scatter** (donors vs recipients, waitlist size encoded)
5. **POTR distribution by organ** (box plots + threshold line)
6. **Seasonality profile** (average monthly donors/transplants)
7. **Top vs bottom Kidney POTR** ranking bars
8. **Regulatory risk watchlist table** for low POTR entities

Output:
- `powerbi/output/LiveOnNY_Dashboard.html`

---

## 6) Quick start

```bash
# 1) (Optional) refresh raw HRSA files
python3 src/acquire_data.py

# 2) Build larger processed monthly dataset
python3 src/build_enhanced_dataset.py

# 3) Generate enhanced interactive dashboard
python3 powerbi/generate_visualizations.py

# 4) Open dashboard
# Linux:
python3 -m http.server 8888 --directory powerbi/output
# then open http://localhost:8888/LiveOnNY_Dashboard.html
```

---

## 7) Updated project structure

```text
LiveOnNY_OPO_Analytics/
├── data/
│   ├── raw/                                # HRSA source extracts
│   └── processed/                          # New monthly analysis-ready layer
├── sql/                                    # Staging + warehouse DDL and KPI queries
├── ssis/                                   # ETL package designs and scripts
├── ssrs/                                   # Paginated report definitions
├── powerbi/
│   ├── generate_visualizations.py          # Enhanced dashboard generator
│   └── output/LiveOnNY_Dashboard.html      # Generated dashboard
├── src/
│   ├── acquire_data.py
│   ├── build_enhanced_dataset.py           # New larger-dataset builder
│   └── api_ingestion.py
└── docs/                                   # Data dictionary, KPIs, lineage, governance
```

---

## 8) Governance and compliance posture

- Full lineage and governance documentation remains in:
  - `docs/data_dictionary.md`
  - `docs/kpi_definitions.md`
  - `docs/lineage_and_audit.md`
  - `docs/DATA_GOVERNANCE_INTEGRATION.md`
- Core compliance focus remains:
  - HRSA POTR threshold monitoring
  - Auditability of data transformations
  - Repeatable, scriptable analytics output generation

---

## Data attribution

- HRSA (Health Resources and Services Administration)
- OPTN (Organ Procurement and Transplantation Network references in project docs)

Public domain data per data.gov terms.

# LiveOnNY OPO Analytics - Project Summary

**Author:** Allen Xu  
**Date:** January 21, 2026  
**Status:** Complete

---

## Why This Project

**Designed to mirror LiveOnNY's day-to-day: SQL-first ad-hoc reporting + standardized reports + audit-friendly definitions and validation.**

This demo uses public HRSA datasets to simulate OPO-style reporting and governance patterns.

---

## Overview

Production-style data warehouse solution for organ procurement analytics using the Microsoft data platform, emphasizing auditability, lineage, and validation patterns.

---

## Technical Components

| Component | Details |
|-----------|---------|
| **SQL Server** | 11 staging tables, 13 warehouse tables, 20+ KPI views |
| **SSIS** | 4 packages (Master Control, Load Staging, Validate, Load Warehouse) |
| **SSRS** | 2 paginated reports (POTR Monthly, Executive Summary) |
| **Power BI** | Star schema optimized for DirectQuery |
| **Governance** | Collibra/Purview-ready metadata blueprint |

---

## Data

| Metric | Value |
|--------|-------|
| **Source** | HRSA (official government data) |
| **Records** | ~15,967 total rows across 12 CSV extracts |
| **Datasets** | 12 |
| **Period** | January 2020 - August 2025 |

Row counts reflect total records after standard cleaning (null handling, type normalization).

---

## Key Features

### Data Quality (Implemented in SQL)
- 15+ validation rules in stored procedure `stg.usp_Execute_Data_Quality_Checks`
- Error row logging to `stg.Data_Quality_Exceptions`
- Severity levels: CRITICAL, WARNING, INFO

### Audit Trail
- `stg.Load_History` - ETL execution tracking
- Source file tracking via audit columns
- Load timestamps on every record

### Governance Blueprint
- Data dictionary (100+ fields)
- KPI definitions (25+ metrics with calculation logic)
- Lineage documentation (source → staging → warehouse → report)
- Metadata structure designed for Collibra/Purview integration

---

## Files

```
sql/
  ddl_staging.sql       # Staging schema + audit tables
  ddl_warehouse.sql     # Star schema (SCD Type 2 for OPO, Center)
  kpi_queries.sql       # 20+ KPI views

ssis/
  LiveOnNY_ETL/         # 4 SSIS packages
  Scripts/              # Validation SP, audit scripts

ssrs/
  RPT_POTR_Monthly.rdl  # Compliance report

powerbi/
  output/               # Interactive HTML dashboard

docs/
  data_dictionary.md    # Field definitions
  kpi_definitions.md    # KPI formulas
  lineage_and_audit.md  # Governance framework
```

---

## Regulatory Metrics Covered

| Metric | Regulator | Purpose |
|--------|-----------|---------|
| POTR | HRSA | OPO performance (75% threshold) |
| Patient Survival | CMS | Center quality (30-day, 1-year) |
| Graft Survival | CMS | Outcome tracking |
| Waitlist Mortality | CMS | Access metric |

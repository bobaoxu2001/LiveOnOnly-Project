# SSRS Reports - LiveOnNY OPO Analytics

## Overview

This folder contains **paginated report definitions** for SQL Server Reporting Services (SSRS). These reports are designed for **regulatory compliance**, **audit submissions**, and **operational monitoring**.

---

## Why SSRS (not just Power BI)?

| Use Case | SSRS | Power BI |
|----------|------|----------|
| Regulatory submission (fixed format) | ✅ Best | ❌ Not ideal |
| Print-ready / PDF export | ✅ Best | ⚠️ OK |
| Pixel-perfect layout | ✅ Best | ❌ Limited |
| Interactive dashboard | ❌ Limited | ✅ Best |
| Ad-hoc exploration | ❌ No | ✅ Yes |

**Bottom line:** SSRS for compliance/audit reports, Power BI for dashboards.

---

## Reports Included

### 1. RPT_POTR_Monthly.rdl
**Procured Organ Transplant Rate - Monthly Submission**

- **Audience:** HRSA regulatory submission
- **Frequency:** Monthly
- **Format:** Fixed tabular, PDF export
- **Data Source:** `dw.vw_KPI_POTR_By_OPO`

Key sections:
- OPO performance ranking
- Year-over-year comparison
- Below-threshold flagging (< 75%)

### 2. RPT_Waitlist_Mortality.rdl
**Waitlist Mortality Rate by Center**

- **Audience:** CMS quality review, internal QA
- **Frequency:** Quarterly
- **Format:** Grouped by organ type, sub-grouped by center

Key sections:
- Deaths on waitlist count
- Mortality rate percentage
- Trend vs. prior quarter

### 3. RPT_Patient_Survival.rdl
**Patient Survival Outcomes - CMS Compliance**

- **Audience:** CMS Conditions of Participation audit
- **Frequency:** Annual
- **Format:** Center-by-center breakdown

Key metrics:
- 30-day patient survival %
- 1-year patient survival %
- Graft survival rates
- Flag: centers below national average

### 4. RPT_Data_Quality_Dashboard.rdl
**ETL Data Quality Summary**

- **Audience:** Data team, IT audit
- **Frequency:** After each ETL run
- **Format:** Summary + drill-down

Key sections:
- Validation rule pass/fail summary
- Exception counts by severity
- Load history with row counts

### 5. RPT_Executive_Summary.rdl
**Executive KPI Dashboard (Printable)**

- **Audience:** Leadership, board meetings
- **Frequency:** Monthly
- **Format:** Single-page summary

Key metrics:
- Total donors recovered (YoY trend)
- Total transplants performed
- Top-performing OPOs
- Quality alerts

---

## Deployment

### To Report Server:
```
1. Open SQL Server Reporting Services Configuration Manager
2. Connect to Report Server
3. Upload .rdl files to appropriate folder
4. Configure data source connection
5. Set up subscription schedule (if needed)
```

### Subscription Example (Monthly POTR):
```sql
-- Schedule monthly on 5th at 6 AM
-- Email to: compliance@liveonny.org
-- Format: PDF
-- Subject: "POTR Monthly Report - {Month} {Year}"
```

---

## Data Sources

All reports connect to:
- **Server:** `localhost` (or production server)
- **Database:** `LiveOnNY_OPO_Analytics`
- **Authentication:** Windows Integrated

Shared data source file: `LiveOnNY_DS.rds`

---

## Report Parameters

Common parameters across reports:

| Parameter | Type | Example |
|-----------|------|---------|
| @Year | Integer | 2024 |
| @StartDate | Date | 2024-01-01 |
| @EndDate | Date | 2024-12-31 |
| @OrganType | String | Kidney, Liver, All |
| @OPOName | String | LiveOnNY (NY) |

---

## Notes

- Reports designed to meet HRSA/CMS formatting requirements
- PDF export tested for print quality
- All reports include data refresh timestamp in footer
- Drill-through enabled where applicable

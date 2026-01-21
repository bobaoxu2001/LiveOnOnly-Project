# Power BI - LiveOnNY OPO Analytics

**Author:** Allen Xu

## Overview

Power BI dashboards for **interactive exploration**, **KPI tracking**, and **executive visibility**. 

While SSRS handles fixed-format compliance reports, Power BI is for day-to-day operational monitoring and ad-hoc analysis.

---

## Files in This Folder

| File | Description |
|------|-------------|
| `measures.dax` | All DAX measures used across dashboards |
| `data_model.json` | Star schema model definition with relationships |
| `generate_visualizations.py` | Python script to generate interactive dashboard |
| `output/LiveOnNY_Dashboard.html` | **Interactive HTML dashboard with real HRSA data** |
| `README.md` | This documentation |

### View the Dashboard

```bash
# Option 1: Open directly in browser
open output/LiveOnNY_Dashboard.html

# Option 2: Start local server
cd powerbi/output
python3 -m http.server 8888
# Then open http://localhost:8888/LiveOnNY_Dashboard.html
```

Note: `.pbix` files are binary and created in Power BI Desktop. The HTML dashboard demonstrates the same visualizations with real data.

---

## Dashboards

### 1. OPO_Performance_Dashboard.pbix
**Daily Operations Dashboard**

**Audience:** OPO operations team, leadership

**Pages:**
- **Overview:** Total donors, transplants, YoY trend
- **POTR Analysis:** OPO ranking, threshold flagging, drill-down by organ
- **Geographic:** Map visualization by state
- **Trend:** Monthly/quarterly time series

**Key Visuals:**
- Card visuals for headline KPIs
- Bar chart: OPO ranking by POTR
- Line chart: 5-year trend
- Map: State-level heatmap
- Slicer: Year, Organ, OPO filter

### 2. Quality_Outcomes_Dashboard.pbix
**Patient & Graft Survival Tracking**

**Audience:** Quality team, compliance officers

**Pages:**
- **Patient Survival:** 30-day and 1-year rates by center
- **Graft Survival:** Functioning graft rates
- **Benchmarking:** vs. national average
- **Alerts:** Centers below threshold

**Key Visuals:**
- Scatter plot: Volume vs. survival rate
- Gauge: vs. national benchmark
- Table: Detailed center breakdown
- Conditional formatting: Red/yellow/green

### 3. Waitlist_Analytics.pbix
**Waitlist Management**

**Audience:** Clinical operations, strategy

**Pages:**
- **Demand:** Candidates added by organ
- **Supply Gap:** Registrations vs. transplants
- **Mortality:** Deaths on waitlist by center
- **Time to Transplant:** Distribution analysis

---

## Data Model

All dashboards connect to the **star schema** in `LiveOnNY_OPO_Analytics`:

```
                    ┌─────────────┐
                    │  Dim_Date   │
                    └──────┬──────┘
                           │
┌─────────────┐    ┌───────┴───────┐    ┌─────────────┐
│  Dim_Organ  │────│ Fact_OPO_Perf │────│   Dim_OPO   │
└─────────────┘    └───────────────┘    └─────────────┘
                           │
                    ┌──────┴──────┐
                    │  Dim_State  │
                    └─────────────┘
```

**Connection Mode:** DirectQuery (live connection to SQL Server)

Why DirectQuery:
- Always current data (no refresh needed)
- Row-level security inherited from SQL Server
- Works well for our data volume (~16K rows)

---

## Row-Level Security (RLS)

Power BI RLS configured to match SQL Server permissions:

| Role | Access |
|------|--------|
| OPO_Operations | Own OPO data only |
| Quality_Team | All centers, outcomes data |
| Executive | All data |
| External_Auditor | Read-only, anonymized where required |

---

## Refresh Schedule

| Dashboard | Mode | Refresh |
|-----------|------|---------|
| OPO Performance | DirectQuery | Real-time |
| Quality Outcomes | Import | Daily 6 AM |
| Waitlist Analytics | Import | Daily 6 AM |

---

## Publishing

```
1. Publish to Power BI Service workspace: "LiveOnNY Analytics"
2. Configure data gateway for on-prem SQL Server
3. Set up refresh schedule
4. Configure RLS roles
5. Create app for distribution
```

---

## DAX Measures

Key calculated measures in the model:

```dax
// YoY Growth
YoY Growth % = 
VAR CurrentYear = SUM(Fact_OPO_Performance[procured_organ_transplant_rate])
VAR PriorYear = CALCULATE(
    SUM(Fact_OPO_Performance[procured_organ_transplant_rate]),
    SAMEPERIODLASTYEAR(Dim_Date[full_date])
)
RETURN DIVIDE(CurrentYear - PriorYear, PriorYear, 0)

// Below Threshold Flag
Below Threshold = 
IF(
    AVERAGE(Fact_OPO_Performance[procured_organ_transplant_rate]) < 75,
    "⚠️ Below",
    "✓ Meets"
)

// Donor Count with Trend
Donors with Trend = 
VAR CurrentVal = SUM(Fact_Organ_Donation[donors_recovered])
VAR PriorVal = CALCULATE(SUM(Fact_Organ_Donation[donors_recovered]), PREVIOUSYEAR(Dim_Date[full_date]))
VAR Trend = IF(CurrentVal > PriorVal, "↑", IF(CurrentVal < PriorVal, "↓", "→"))
RETURN FORMAT(CurrentVal, "#,##0") & " " & Trend
```

---

## Integration with Governance

Each dashboard includes:
- **Data lineage footer:** Source system → ETL → Report
- **Last refresh timestamp**
- **Data quality indicator** (from validation results)
- **Link to data dictionary** (Collibra/Purview catalog)

---

## Notes

- Designed for laptop and tablet viewing
- Mobile layout configured for executive summary page
- Export to PDF enabled for offline sharing
- Scheduled email subscriptions available

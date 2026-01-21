# Data Governance Integration Blueprint
## Collibra & Microsoft Purview

**Author:** Allen Xu  
**Purpose:** Design blueprint for enterprise data governance integration

**Note:** This document describes HOW governance tools would be integrated in a production environment. The metadata structures and lineage patterns in this project are designed to be Collibra/Purview-ready, but no enterprise instance is required to use this demo.

---

## Why Data Governance Matters in Healthcare

In organ procurement:
- **HRSA auditors** can request data lineage at any time
- **CMS** requires documented metric definitions
- **HIPAA** demands data access controls and audit trails
- **Accreditation bodies** review data quality processes

This isn't about checking boxes — it's about **trust in the data** that informs life-or-death decisions.

---

## Governance Framework

```
┌─────────────────────────────────────────────────────────────────┐
│                    DATA GOVERNANCE LAYER                        │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│   ┌─────────────┐    ┌─────────────┐    ┌─────────────┐        │
│   │  Collibra   │    │  Microsoft  │    │   Custom    │        │
│   │  (Catalog)  │    │   Purview   │    │  (SQL-based)│        │
│   └──────┬──────┘    └──────┬──────┘    └──────┬──────┘        │
│          │                  │                  │                │
│          └──────────────────┼──────────────────┘                │
│                             │                                   │
│                    ┌────────┴────────┐                          │
│                    │  Unified View   │                          │
│                    │  - Data Dictionary                         │
│                    │  - Lineage                                 │
│                    │  - Quality Metrics                         │
│                    │  - Access Policies                         │
│                    └─────────────────┘                          │
└─────────────────────────────────────────────────────────────────┘
```

---

## Collibra Integration

### What Collibra Does
- **Business Glossary:** Standard definitions for metrics (POTR, survival rate, etc.)
- **Data Catalog:** Searchable inventory of all data assets
- **Data Lineage:** Visual flow from source to report
- **Data Stewardship:** Assign owners, track issues
- **Policy Management:** Document compliance requirements

### Integration Points

| LiveOnNY Asset | Collibra Object Type | Purpose |
|----------------|---------------------|---------|
| `stg.OPO_POTR` | Data Asset (Table) | Catalog entry |
| POTR | Business Term | Standard definition |
| HRSA → Staging → Warehouse | Data Lineage | Traceability |
| Data Quality Rules | Policy | Compliance documentation |
| Allen Xu | Data Steward | Ownership |

### API Integration Example

```python
# collibra_sync.py - Sync metadata to Collibra
import requests

COLLIBRA_API = "https://liveonny.collibra.com/rest/2.0"
API_TOKEN = os.environ.get("COLLIBRA_TOKEN")

def register_table_asset(table_name, schema, description):
    """Register a SQL table as a Collibra data asset"""
    payload = {
        "name": table_name,
        "domainId": "LIVEONNY_OPO_DOMAIN_ID",
        "typeId": "TABLE_ASSET_TYPE_ID",
        "attributes": {
            "description": description,
            "schema": schema,
            "sourceSystem": "HRSA",
            "dataOwner": "Allen Xu",
            "lastUpdated": datetime.now().isoformat()
        }
    }
    response = requests.post(
        f"{COLLIBRA_API}/assets",
        headers={"Authorization": f"Bearer {API_TOKEN}"},
        json=payload
    )
    return response.json()

def register_business_term(term_name, definition, formula=None):
    """Register a KPI/metric as a business term"""
    payload = {
        "name": term_name,
        "domainId": "LIVEONNY_GLOSSARY_DOMAIN_ID",
        "typeId": "BUSINESS_TERM_TYPE_ID",
        "attributes": {
            "definition": definition,
            "calculationFormula": formula,
            "regulatorySource": "HRSA",
            "steward": "Allen Xu"
        }
    }
    response = requests.post(f"{COLLIBRA_API}/assets", json=payload)
    return response.json()

# Example: Register POTR metric
register_business_term(
    term_name="Procured Organ Transplant Rate (POTR)",
    definition="Percentage of procured organs that result in a transplant. Primary HRSA metric for OPO performance evaluation.",
    formula="(Organs Transplanted / Organs Procured) * 100"
)
```

---

## Microsoft Purview Integration

### What Purview Does
- **Unified Data Catalog:** Azure-native, integrates with SQL Server
- **Automated Scanning:** Discovers and classifies data
- **Lineage Tracking:** Automatic from Azure Data Factory / SSIS
- **Sensitivity Labels:** HIPAA-related data classification
- **Access Policies:** Integrate with Azure AD

### Scanning Configuration

```json
{
  "scanName": "LiveOnNY_SQL_Scan",
  "dataSourceName": "LiveOnNY_OPO_Analytics_SQL",
  "scanType": "AzureSqlDatabase",
  "schedule": {
    "frequency": "Weekly",
    "dayOfWeek": "Sunday",
    "time": "02:00"
  },
  "scanRulesetName": "AzureSqlDatabaseScanRuleSet",
  "collection": {
    "referenceName": "LiveOnNY_Analytics",
    "type": "CollectionReference"
  }
}
```

### Sensitivity Classification

| Data Element | Classification | Purview Label |
|--------------|---------------|---------------|
| OPO_Name | Business | Public |
| Transplant_Count | Business | Internal |
| Patient_Survival_Rate | PHI-Adjacent | Confidential |
| Center-level outcomes | Quality Metric | Highly Confidential |

Note: This dataset is **de-identified aggregate data** from HRSA public sources, but we still apply sensitivity labels to maintain consistent governance practices.

### Lineage Capture

Purview automatically captures lineage from:
- SSIS package execution (if using Azure-SSIS IR)
- SQL Server stored procedures
- Power BI dataset refreshes

Manual lineage registration for on-prem SSIS:

```python
# purview_lineage.py - Register SSIS lineage in Purview
from azure.purview.catalog import PurviewCatalogClient

def register_etl_lineage(source_file, staging_table, fact_table):
    """Register SSIS ETL lineage in Purview"""
    client = PurviewCatalogClient(endpoint, credential)
    
    # Create lineage relationship
    lineage = {
        "typeName": "Process",
        "attributes": {
            "name": "SSIS_Load_Staging",
            "qualifiedName": f"ssis://liveonny/Load_Staging/{staging_table}"
        },
        "inputs": [{"typeName": "azure_blob_path", "uniqueAttributes": {"qualifiedName": source_file}}],
        "outputs": [{"typeName": "azure_sql_table", "uniqueAttributes": {"qualifiedName": staging_table}}]
    }
    
    client.entity.create_or_update({"entity": lineage})
```

---

## Custom SQL-Based Governance (What We Built)

Even without Collibra/Purview, this project implements governance through SQL:

### Data Dictionary (in database)

```sql
-- Already implemented in docs/data_dictionary.md
-- Can be loaded into a reference table:

CREATE TABLE governance.Data_Dictionary (
    table_name VARCHAR(100),
    column_name VARCHAR(100),
    data_type VARCHAR(50),
    business_definition VARCHAR(500),
    source_system VARCHAR(50),
    pii_flag BIT,
    data_steward VARCHAR(100),
    last_updated DATE
);
```

### Data Lineage (tracked in Load_History)

```sql
-- Query: Full lineage for any metric
SELECT 
    'POTR for LiveOnNY 2023' AS metric,
    'stg.OPO_POTR' AS staging_table,
    lh.source_file,
    lh.load_timestamp,
    'dw.Fact_OPO_Performance' AS warehouse_table,
    'RPT_POTR_Monthly.rdl' AS report
FROM stg.Load_History lh
WHERE lh.table_name = 'stg.OPO_POTR'
ORDER BY lh.load_timestamp DESC;
```

### Data Quality Metrics (tracked in DQ tables)

```sql
-- Query: Data quality scorecard
SELECT 
    table_name,
    COUNT(*) AS total_rules,
    SUM(CASE WHEN exception_count = 0 THEN 1 ELSE 0 END) AS rules_passed,
    CAST(SUM(CASE WHEN exception_count = 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,1)) AS pass_rate
FROM (
    SELECT r.table_name, r.rule_name, COUNT(e.exception_id) AS exception_count
    FROM stg.Data_Quality_Rules r
    LEFT JOIN stg.Data_Quality_Exceptions e ON r.rule_id = e.rule_id
    GROUP BY r.table_name, r.rule_name
) rule_summary
GROUP BY table_name;
```

---

## Governance Ontology

Key concepts and their relationships:

```
Business Term (e.g., "POTR")
    │
    ├── defined_by → Regulatory Source (HRSA)
    ├── calculated_from → Data Elements (organs_procured, organs_transplanted)
    ├── stored_in → Data Asset (stg.OPO_POTR, dw.Fact_OPO_Performance)
    ├── reported_in → Report (RPT_POTR_Monthly)
    └── owned_by → Data Steward (Allen Xu)

Data Asset (e.g., "stg.OPO_POTR")
    │
    ├── sourced_from → External Source (HRSA CSV)
    ├── transformed_by → ETL Process (Load_Staging.dtsx)
    ├── validated_by → DQ Rules (RANGE_CHECK_POTR_Rate)
    ├── feeds → Downstream Asset (dw.Fact_OPO_Performance)
    └── classified_as → Sensitivity Level (Internal)
```

---

## Next Steps for Production

1. **Collibra:** Register all business terms from `docs/kpi_definitions.md`
2. **Purview:** Set up scanning for SQL Server, configure sensitivity labels
3. **Access Control:** Implement row-level security based on Purview policies
4. **Automation:** Daily sync of data quality metrics to governance dashboard
5. **Stewardship:** Assign data owners for each domain (OPO, Quality, Waitlist)

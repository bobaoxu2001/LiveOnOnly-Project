# Data Dictionary
## LiveOnNY OPO Analytics Project

**Document Version:** 1.0
**Last Updated:** 2026-01-21
**Author:** Allen Xu
**Purpose:** Field-level data documentation for HRSA organ transplantation data

---

## Data Source Overview

### Primary Data Source
**Source:** HRSA (Health Resources and Services Administration)
**Dataset:** Organ Donation and Transplantation Data
**URL:** https://data.hrsa.gov/topics/health-systems/organ-donation/
**Download URL:** https://data.hrsa.gov/DataDownload/DD_Files/Organ_Donation_and_Transplantation_Data.xlsx
**Official Authority:** U.S. Department of Health and Human Services, Healthcare Systems Bureau
**Update Frequency:** Periodic updates by HRSA
**Data Coverage:** January 1, 2020 - August 31, 2025
**Last Refresh Date:** December 15, 2025

### Compliance and Data Use
- **Public Access:** No login or API key required
- **Data Use Agreement:** Not required for public datasets
- **HIPAA Compliance:** De-identified aggregate data only
- **Audit Trail:** All data lineage documented from source to warehouse

---

## Dataset Inventory

The HRSA Organ Donation and Transplantation dataset contains **12 sheets** with complementary data:

| Sheet Name | Rows | Grain | Business Keys | Purpose |
|------------|------|-------|---------------|---------|
| Overview - National | 42 | Year × Organ | Year, Organ | National-level transplant activity metrics by year and organ type |
| Overview - State | 7,866 | Year × State × Organ × Statistic | Year, State, Organ, Statistics Type | State-level transplant metrics |
| Donor Demographics | 77 | Category × Donor Type × Level | Category, Donor Type, Level | Demographic breakdown of donors |
| OPO - POTR | 1,699 | Year × OPO × Organ | Year, OPO Name, Organ | Procured Organ Transplant Rate by OPO |
| OPO Service Area by County | 3,274 | OPO × County | OPO Name, County FIPS | Geographic coverage of OPO service areas |
| Waitlist-Candidate Registration | 84 | Candidate/Registration × Year × Organ | Type, Year, Organ | Waitlist additions by demographics |
| Waitlist - OTC Transplant Rate | 1,128 | Transplant Center × Organ | Center Name, Organ | Time-to-transplant metrics by center |
| Waitlist - OTC Removal Reasons | 879 | Transplant Center × Organ | Center Name, Organ | Reasons for waitlist removal |
| Recipient Demographics | 66 | Year × Donor Type × Organ | Year, Donor Type, Organ | Transplant recipient demographics |
| OTC Transplants by Demographics | 1,909 | Center × Donor Type × Organ | Center Name, Donor Type, Organ | Center-level transplant demographics |
| OTC Outcome Measures | 1,128 | Center × Type × Organ | Center Name, Type, Organ | Graft survival and patient survival rates |

---

## Field-Level Data Dictionary

### 1. Overview - National
**Grain:** One row per Year × Organ combination
**Business Purpose:** Track national-level organ donation and transplant activity trends

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| Year | INT | Calendar year of activity | 2020-2024 | No | Fiscal year alignment TBD |
| Organ | VARCHAR(50) | Organ type | Heart, Kidney, Liver, Lung, Pancreas, Kidney-Pancreas, All | No | "All" = aggregate across organs |
| Number of deceased organ donors recovered | INT | Count of deceased donors from whom this organ was recovered | ≥0 | Yes | "." represents unavailable/suppressed data |
| Number of living organ donors recovered | INT | Count of living donors who donated this organ | ≥0 | Yes | "." for organs not eligible for living donation |
| Number of candidates added | INT | New candidates added to waitlist | ≥0 | No | |
| Number of registrations added | INT | New waitlist registrations (candidates can have multiple registrations) | ≥0 | No | Typically ≥ candidates added |
| Number of deceased donor organ transplant recipients | INT | Transplants performed from deceased donors | ≥0 | No | |
| Number of living donor organ transplant recipients | INT | Transplants performed from living donors | ≥0 | Yes | "." for organs not eligible for living donation |
| Last Refresh Date | DATE | Date when HRSA last updated this data | Valid date | No | Metadata field |
| Date Range for Data - Start | DATE | Start of data collection period | Valid date | No | Currently 2020-01-01 |
| Date Range for Data - End | DATE | End of data collection period | Valid date | No | Currently 2025-08-31 |

**Known Limitations:**
- "." (period) represents unavailable or suppressed data
- Living donor fields are "." for organs not eligible for living donation (Heart, Lung, Pancreas in most cases)
- Data is aggregate only - no patient-level detail available

---

### 2. Overview - State
**Grain:** One row per Year × State × Organ × Statistics Type
**Business Purpose:** State-level geographic analysis of transplant activity

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| statistics | VARCHAR(100) | Type of statistic being measured | See below | No | Pivot field |
| Year | INT | Calendar year of activity | 2020-2024 | No | |
| State of Residence Name | VARCHAR(50) | Full state name | 50 US states + DC | No | Patient/donor residence |
| State of Residence Code | CHAR(2) | Two-letter state code | AA-ZZ | No | Standard USPS codes |
| Organ | VARCHAR(50) | Organ type | Heart, Kidney, Liver, Lung, Pancreas, Kidney-Pancreas, All | No | |
| counts | INT | Count value for the statistic | ≥0 | Yes | Suppressed if <11 for privacy |
| Last Refresh Date | DATE | Date when HRSA last updated this data | Valid date | No | |
| Date Range for Data - Start | DATE | Start of data collection period | Valid date | No | |
| Date Range for Data - End | DATE | End of data collection period | Valid date | No | |

**Statistics Types:**
- Number of candidates added
- Number of registrations added
- Number of deceased donor organ transplant recipients
- Number of living donor organ transplant recipients
- Number of deceased organ donors recovered
- Number of living organ donors recovered

**Known Limitations:**
- Small cell sizes (<11) are suppressed for privacy
- State represents residence, not location of transplant center

---

### 3. Donor Demographics
**Grain:** One row per Category × Donor Type × Level
**Business Purpose:** Understand demographic distribution of organ donors

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| Category | VARCHAR(50) | Demographic category | Age, Race/Ethnicity, Sex | No | |
| Donor Type Filter | VARCHAR(20) | Type of donor | Deceased, Living | No | |
| Level | VARCHAR(100) | Specific demographic value | Varies by category | No | See below |
| Donor Count | INT | Number of donors in this category | ≥0 | No | |
| Last Refresh Date | DATE | Data refresh timestamp | Valid date | No | |
| Date Range for Data - Start | DATE | Start of data collection period | Valid date | No | |
| Date Range for Data - End | DATE | End of data collection period | Valid date | No | |

**Level Values by Category:**
- **Age:** Pediatric (<18), 18-30, 31-40, 41-50, 51-60, 61+
- **Race/Ethnicity:** White Non-Hispanic, Black Non-Hispanic, Hispanic/Latino, Asian Non-Hispanic, Other
- **Sex:** Male, Female

---

### 4. OPO - POTR (Procured Organ Transplant Rate)
**Grain:** One row per Year × OPO × Organ
**Business Purpose:** Measure OPO performance in procuring and utilizing organs

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| OPO Name (State) | VARCHAR(200) | Name of Organ Procurement Organization with state | Text | No | Format: "OPO Name (ST)" |
| Year | INT | Calendar year | 2020-2024 | No | |
| Organ | VARCHAR(50) | Organ type | Heart, Kidney, Liver, Lung, Pancreas, Kidney-Pancreas | No | |
| Procured Organ Transplant Rate | DECIMAL(5,2) | Percentage of procured organs that were transplanted | 0-100 | Yes | Null if insufficient data |
| Last Refresh Date | DATE | Data refresh timestamp | Valid date | No | |
| Date Range for Data - Start | DATE | Start of data collection period | Valid date | No | |
| Date Range for Data - End | DATE | End of data collection period | Valid date | No | |

**POTR Definition:** (Organs Transplanted / Organs Procured) × 100
**LiveOnNY Relevance:** Key performance metric for OPO operations

---

### 5. OPO Service Area by County
**Grain:** One row per OPO × County
**Business Purpose:** Define geographic responsibility and identify overlapping service areas

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| OPO Name (State) | VARCHAR(200) | Name of OPO with state | Text | No | |
| County FIPS | CHAR(5) | 5-digit Federal Information Processing Standards county code | 01001-56045 | No | Unique identifier |
| FIPS State Name | VARCHAR(50) | State name from FIPS | 50 US states + DC | No | |
| FIPS County Name | VARCHAR(100) | County name from FIPS | Text | No | |
| Service Area Overlap with | VARCHAR(500) | Other OPOs serving this county | Text or Null | Yes | Null = no overlap |
| Last Refresh Date | DATE | Data refresh timestamp | Valid date | No | |
| Date Range for Data - Start | DATE | Start of data collection period | Valid date | No | |
| Date Range for Data - End | DATE | End of data collection period | Valid date | No | |

**Known Limitations:**
- Some counties have overlapping OPO coverage
- Service area boundaries may change over time

---

### 6. Waitlist-Candidate Registration
**Grain:** One row per Candidate/Registration Type × Year × Organ
**Business Purpose:** Track waitlist additions with demographic breakdowns

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| Candidate/Registration | VARCHAR(20) | Whether counting unique candidates or registrations | Candidate, Registration | No | Candidates can have multiple registrations |
| Year of Addition | INT | Year added to waitlist | 2020-2024 | No | |
| Organ Type | VARCHAR(50) | Organ needed | Heart, Kidney, Liver, Lung, etc. | No | |
| Total | INT | Total count | ≥0 | No | Sum of demographic breakdowns |
| Sex: Female | INT | Count of female candidates/registrations | ≥0 | No | |
| Sex: Male | INT | Count of male candidates/registrations | ≥0 | No | |
| Race: White, Non-Hispanic | INT | Count by race/ethnicity | ≥0 | No | |
| Race: Black, Non-Hispanic | INT | Count by race/ethnicity | ≥0 | No | |
| Race: Asian, Non-Hispanic | INT | Count by race/ethnicity | ≥0 | No | |
| Race: Hispanic/Latino | INT | Count by race/ethnicity | ≥0 | No | |
| Age: Pediatric | INT | Count age <18 | ≥0 | No | |
| Age: 18-30 | INT | Count by age group | ≥0 | No | |
| Age: 31-40 | INT | Count by age group | ≥0 | No | |
| Age: 41-50 | INT | Count by age group | ≥0 | No | |
| Age: 51-60 | INT | Count by age group | ≥0 | No | |
| Age: 61+ | INT | Count by age group | ≥0 | No | |
| *Additional demographic fields...* | INT | Various demographic breakdowns | ≥0 | No | See raw data for complete list |

---

### 7. Waitlist - OTC Transplant Rate
**Grain:** One row per Transplant Center × Organ
**Business Purpose:** Measure time-to-transplant performance by center

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| Transplant Center (State) | VARCHAR(200) | Name of transplant center with state | Text | No | Format: "Center Name (ST)" |
| Organ Type | VARCHAR(50) | Organ transplanted | Heart, Kidney, Liver, etc. | No | |
| Percent of Deceased Donor Transplant with 30 Days | DECIMAL(5,2) | % of waitlist patients receiving deceased donor transplant within 30 days | 0-100 | Yes | Null if insufficient volume |
| Percent of Deceased Donor Transplant with 1 Year | DECIMAL(5,2) | % within 1 year | 0-100 | Yes | |
| Percent of Deceased Donor Transplant with 2 Years | DECIMAL(5,2) | % within 2 years | 0-100 | Yes | |
| Percent of Deceased Donor Transplant with 3 Years | DECIMAL(5,2) | % within 3 years | 0-100 | Yes | |
| Last Refresh Date | DATE | Data refresh timestamp | Valid date | No | |
| Date Range for Data - Start | DATE | Start of data collection period | Valid date | No | |
| Date Range for Data - End | DATE | End of data collection period | Valid date | No | |

**LiveOnNY Relevance:** Transplant throughput and timeline compliance

---

### 8. Waitlist - OTC Removal Reasons
**Grain:** One row per Transplant Center × Organ
**Business Purpose:** Understand reasons for waitlist removal (outcomes)

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| Transplant Center (State) | VARCHAR(200) | Name of center | Text | No | |
| Organ Type | VARCHAR(50) | Organ | Heart, Kidney, Liver, etc. | No | |
| Transferred to Another Center | INT | Count of transfers | ≥0 | No | |
| Received Living Donor Transplant | INT | Count of living donor transplants | ≥0 | No | |
| Received Deceased Donor Transplant | INT | Count of deceased donor transplants | ≥0 | No | |
| Died | INT | Count of deaths while on waitlist | ≥0 | No | **Critical quality metric** |
| Received Transplant Elsewhere | INT | Transplanted at different center | ≥0 | No | |
| Too sick for Transplant | INT | Medically ineligible | ≥0 | No | |
| Recovered without Transplant | INT | No longer needs transplant | ≥0 | No | |
| Other Reasons | INT | All other removal reasons | ≥0 | No | |
| *Additional fields...* | INT | More removal categories | ≥0 | No | |

**LiveOnNY Relevance:** Outcome tracking and quality metrics

---

### 9. Recipient Demographics
**Grain:** One row per Transplant Year × Donor Type × Organ
**Business Purpose:** Track recipient demographics for equity analysis

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| Transplant Year | INT | Year transplant occurred | 2020-2024 | No | |
| Donor Type | VARCHAR(20) | Type of donor | Deceased, Living | No | |
| Organ Transplanted | VARCHAR(50) | Organ | Heart, Kidney, Liver, etc. | No | |
| Total Distinct Recipients | INT | Unique recipients | ≥0 | No | |
| Male Distinct Recipients | INT | Count by sex | ≥0 | No | |
| Female Distinct Recipients | INT | Count by sex | ≥0 | No | |
| Pediatric Distinct Recipients | INT | Age <18 | ≥0 | No | |
| Age 18-30 Distinct Recipients | INT | Count by age group | ≥0 | No | |
| *Additional demographic fields...* | INT | Race/ethnicity, age groups | ≥0 | No | Mirrors waitlist structure |

---

### 10. OTC Transplants by Demographics
**Grain:** One row per Transplant Center × Donor Type × Organ
**Business Purpose:** Center-level demographic breakdowns

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| OTC_Name_State | VARCHAR(200) | Transplant center name | Text | No | Format: "Center Name (ST)" |
| Donor Type | VARCHAR(20) | Type of donor | Deceased, Living | No | |
| Organ Transplanted | VARCHAR(50) | Organ | Heart, Kidney, Liver, etc. | No | |
| Total Transplants | INT | Total count at this center | ≥0 | No | |
| Transplants with Male Recipients | INT | Count by sex | ≥0 | No | |
| Transplants with Female Recipients | INT | Count by sex | ≥0 | No | |
| Pediatric Transplants | INT | Age <18 | ≥0 | No | |
| *Additional demographic fields...* | INT | Age, race/ethnicity breakdowns | ≥0 | No | |

---

### 11. OTC Outcome Measures
**Grain:** One row per Transplant Center × Type × Organ
**Business Purpose:** Track patient and graft survival rates by center

| Field Name | Data Type | Description | Valid Values | Null Allowed | Notes |
|------------|-----------|-------------|--------------|--------------|-------|
| OTC_Name_State | VARCHAR(200) | Transplant center name | Text | No | |
| Type | VARCHAR(20) | Donor type | Deceased, Living | No | |
| Organ Transplanted | VARCHAR(50) | Organ | Heart, Kidney, Liver, etc. | No | |
| Percent of Transplants with Functioning Graft at 30 Days | DECIMAL(5,2) | Graft survival rate | 0-100 | Yes | **Critical quality metric** |
| Percent of Transplants with Functioning Graft at 1 year | DECIMAL(5,2) | Graft survival rate | 0-100 | Yes | |
| Percent of Patients Alive at 30 Days | DECIMAL(5,2) | Patient survival rate | 0-100 | Yes | **Critical quality metric** |
| Percent of Patients Alive at 1 Year | DECIMAL(5,2) | Patient survival rate | 0-100 | Yes | |
| Last Refresh Date | DATE | Data refresh timestamp | Valid date | No | |
| Date Range for Data - Start | DATE | Start of data collection period | Valid date | No | |
| Date Range for Data - End | DATE | End of data collection period | Valid date | No | |

**LiveOnNY Relevance:** Quality assurance and outcome monitoring

---

## Data Quality Considerations

### 1. Missing Values and Suppression
- "." (period) represents unavailable or suppressed data
- Small cell sizes (<11) may be suppressed for patient privacy under HIPAA
- Living donor fields are "." for organs not eligible for living donation

### 2. Data Grain Consistency
- **National data:** Year × Organ
- **State data:** Year × State × Organ × Statistic Type (pivoted)
- **OPO data:** Year × OPO × Organ
- **Center data:** Center × Organ (aggregate across years in current dataset)

### 3. Time Period Coverage
- **Current Coverage:** January 1, 2020 - August 31, 2025
- **Refresh Date:** December 15, 2025
- **Known Gap:** 2025 data is partial (through August only)

### 4. Key Identifiers
- **Geographic:** State codes (CHAR(2)), County FIPS (CHAR(5))
- **Organizations:** OPO Name, Transplant Center Name (text-based, may require standardization)
- **Temporal:** Year (INT)
- **Clinical:** Organ Type (VARCHAR, controlled vocabulary)

### 5. Referential Integrity Considerations
- OPO names in multiple tables should match (requires validation)
- Transplant center names in multiple tables should match (requires validation)
- State codes should align with standard USPS codes
- County FIPS should align with Census Bureau FIPS codes

---

## Assumptions and Limitations

### Data Granularity
- **No patient-level data** - all data is aggregate
- **No date precision** - year-level only
- **No transaction-level data** - counts only, not individual events

### Data Definitions
- **"Candidate" vs. "Registration":** A candidate can have multiple registrations (e.g., for different organs)
- **"Recovered" donors:** Donors from whom at least one organ was recovered
- **"Transplant recipients":** Patients who received a transplant (one organ = one recipient)

### Geographic Assignment
- **State of Residence:** Patient/donor residence, not location of transplant
- **OPO Service Area:** Based on donor hospital location
- **Transplant Center:** Where the procedure occurred

### Temporal Assignment
- **Year:** Likely based on event date (donation, transplant, waitlist addition)
- **Fiscal vs. Calendar Year:** Assumed calendar year (requires validation)

---

## Future Data Enhancement Opportunities

### Additional Data Sources to Consider
1. **OPTN STAR Files** (requires DUA)
   - Patient-level data
   - More detailed outcomes
   - Longer time series

2. **SRTR Annual Data Report**
   - Additional performance metrics
   - Risk-adjusted outcomes
   - National benchmarks

3. **CMS Hospital Compare**
   - Hospital quality measures
   - Cross-reference for transplant centers

### Data Enrichment
- **Geographic:** ZIP codes, census tracts for socioeconomic analysis
- **Clinical:** Comorbidities, organ-specific metrics (e.g., MELD scores)
- **Operational:** Timelines (referral to recovery, allocation to transplant)

---

## Document Change Log

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | 2026-01-21 | Allen Xu | Initial documentation |

---

## References

1. HRSA Organ Donation and Transplantation Data Portal: https://data.hrsa.gov/topics/health-systems/organ-donation/
2. OPTN (Organ Procurement and Transplantation Network): https://optn.transplant.hrsa.gov/
3. SRTR (Scientific Registry of Transplant Recipients): https://www.srtr.org/
4. LiveOnNY Official Website: https://www.liveonny.org/

---

**Document Status:** Complete for Phase 1 (Initial Data Acquisition)
**Next Steps:** Staging table design and data validation rules

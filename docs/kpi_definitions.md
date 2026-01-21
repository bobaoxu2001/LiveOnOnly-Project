# KPI Definitions
## LiveOnNY OPO Analytics Project

**Document Version:** 1.0
**Last Updated:** 2026-01-21
**Purpose:** Define Key Performance Indicators for organ procurement and transplantation analytics

---

## KPI Development Principles

All KPIs in this document are:
1. **Data-Grounded:** Derived strictly from available HRSA/OPTN fields
2. **Auditable:** Source tables and calculation logic explicitly documented
3. **Compliance-Aware:** Aligned with HRSA/OPTN reporting standards
4. **Healthcare-Focused:** Aligned with regulatory reporting requirements

### Limitations Acknowledged
- No fabricated metrics beyond data support
- Data grain limitations explicitly noted
- Known data quality issues documented

---

## KPI Categories

1. **Donation Activity Metrics** - Organ donor recovery performance
2. **Transplant Throughput Metrics** - Volume and efficiency of transplants
3. **Waitlist Management Metrics** - Candidate additions and outcomes
4. **Quality and Outcomes Metrics** - Survival rates and utilization
5. **Geographic and Demographic Metrics** - Equity and coverage analysis
6. **Operational Compliance Metrics** - Data completeness and timeliness

---

## 1. DONATION ACTIVITY METRICS

### KPI 1.1: Total Deceased Donors Recovered (Monthly/Yearly)
**Definition:** Count of deceased organ donors from whom at least one organ was recovered

**Business Purpose:**
- Primary volume metric for OPO activity
- Input to donor conversion rate calculations
- Benchmark against regional and national targets

**Calculation:**
```sql
SUM(Number of deceased organ donors recovered)
WHERE Organ = 'All'
GROUP BY Year, Month (if available)
```

**Source Tables:**
- `Overview - National` (Year × Organ grain)
- `Overview - State` (Year × State × Organ grain)

**Reporting Frequency:** Monthly preferred, yearly minimum
**Target/Benchmark:** Compare to prior year, national average, peer OPOs
**Known Limitations:**
- Data currently available at year grain only (no month-level)
- "All" aggregates include deceased donors only

---

### KPI 1.2: Total Living Donors Recovered (Monthly/Yearly)
**Definition:** Count of living organ donors who donated

**Business Purpose:**
- Track living donation program growth
- Separate metric from deceased donation
- Input to living donor transplant rates

**Calculation:**
```sql
SUM(Number of living organ donors recovered)
WHERE Organ = 'All'
GROUP BY Year
```

**Source Tables:**
- `Overview - National`
- `Overview - State`

**Reporting Frequency:** Monthly/Yearly
**Target/Benchmark:** Growth year-over-year, especially for kidney and liver
**Known Limitations:**
- Not all organs eligible for living donation
- "." values represent unavailable data

---

### KPI 1.3: Organs Recovered per Deceased Donor
**Definition:** Average number of organs recovered from each deceased donor

**Business Purpose:**
- Measure efficiency of organ recovery process
- Quality indicator for OPO surgical recovery teams
- Input to multi-organ donation analysis

**Calculation:**
```sql
SUM(Number of deceased organ donors recovered for specific organs)
/ SUM(Number of deceased organ donors recovered WHERE Organ = 'All')
```

**Source Tables:**
- `Overview - National` (aggregate numerator and denominator)

**Reporting Frequency:** Quarterly/Yearly
**Target/Benchmark:** National average ~3-4 organs per donor
**Known Limitations:**
- Requires careful handling of "All" vs. organ-specific rows
- Cannot track individual donor-level organ combinations

---

### KPI 1.4: Procured Organ Transplant Rate (POTR) by OPO and Organ
**Definition:** Percentage of procured organs that were successfully transplanted

**Business Purpose:**
- **CRITICAL HRSA/CMS PERFORMANCE METRIC**
- Measures organ utilization efficiency
- Identifies OPOs with high discard rates
- Regulatory compliance tracking

**Calculation:**
```sql
Procured Organ Transplant Rate (directly provided in dataset)
FROM OPO - POTR table
```

**Source Tables:**
- `OPO - POTR` (Year × OPO × Organ grain)

**Reporting Frequency:** Yearly (as provided by HRSA)
**Target/Benchmark:**
- HRSA target: >85% for most organs
- Vary by organ type (e.g., lungs typically lower due to clinical factors)

**Known Limitations:**
- Data availability varies by OPO and organ
- Null values indicate insufficient volume or suppressed data

---

## 2. TRANSPLANT THROUGHPUT METRICS

### KPI 2.1: Total Transplants Performed (Monthly/Yearly)
**Definition:** Total count of organ transplants performed from all donor types

**Business Purpose:**
- Primary output metric for transplant system
- Tracks system capacity and utilization
- Input to demand vs. supply analysis

**Calculation:**
```sql
SUM(Number of deceased donor organ transplant recipients
    + Number of living donor organ transplant recipients)
WHERE Organ = 'All'
GROUP BY Year
```

**Source Tables:**
- `Overview - National`
- `Overview - State`
- `Recipient Demographics` (for demographic breakdowns)

**Reporting Frequency:** Monthly/Weekly preferred, yearly minimum
**Target/Benchmark:** Year-over-year growth, reduce waitlist backlog

---

### KPI 2.2: Transplants by Organ Type (Distribution %)
**Definition:** Percentage distribution of transplants across organ types

**Business Purpose:**
- Understand organ-specific demand patterns
- Resource allocation for organ-specific programs
- Identify shifts in transplant activity mix

**Calculation:**
```sql
COUNT(Transplants for specific organ)
/ COUNT(Total transplants) * 100
GROUP BY Organ
```

**Source Tables:**
- `Overview - National`
- `Recipient Demographics`

**Reporting Frequency:** Quarterly/Yearly
**Expected Distribution:** Kidney (60-65%), Liver (25-30%), Heart (10-12%), Lung (7-9%), Other (<5%)

---

### KPI 2.3: Living vs. Deceased Donor Transplant Mix
**Definition:** Percentage of transplants from living donors vs. deceased donors

**Business Purpose:**
- Track living donation program effectiveness
- Understand dependence on deceased vs. living donation
- Organ-specific program planning

**Calculation:**
```sql
(Living donor transplants / Total transplants) * 100
(Deceased donor transplants / Total transplants) * 100
GROUP BY Organ
```

**Source Tables:**
- `Overview - National`
- `Recipient Demographics`

**Reporting Frequency:** Yearly
**Known Patterns:**
- Kidney: ~30% living donor
- Liver: ~5% living donor
- Heart/Lung: <1% living donor (rare)

---

### KPI 2.4: Time to Transplant (Waitlist Duration)
**Definition:** Percentage of waitlisted patients receiving transplant within 30 days, 1 year, 2 years, 3 years

**Business Purpose:**
- **CRITICAL PATIENT ACCESS METRIC**
- Measures waitlist efficiency
- Identifies centers with long wait times
- Patient expectation management

**Calculation:**
```sql
Percent of Deceased Donor Transplant with [timeframe]
FROM Waitlist - OTC Transplant Rate table
```

**Source Tables:**
- `Waitlist - OTC Transplant Rate` (Center × Organ grain)

**Reporting Frequency:** Yearly (as provided)
**Target/Benchmark:**
- Varies significantly by organ and geography
- Kidney: Median 3-5 years nationally
- Heart/Lung: Median <1 year (higher acuity)

**Known Limitations:**
- Deceased donor transplants only
- Null values for low-volume centers
- Does not track individual patient wait times

---

## 3. WAITLIST MANAGEMENT METRICS

### KPI 3.1: Candidates Added to Waitlist (Monthly/Yearly)
**Definition:** Count of new unique candidates added to the waitlist

**Business Purpose:**
- Demand indicator for transplant services
- Input to waitlist growth projections
- Capacity planning for transplant centers

**Calculation:**
```sql
SUM(Number of candidates added)
GROUP BY Year, Organ
```

**Source Tables:**
- `Overview - National`
- `Waitlist-Candidate Registration` (for demographic breakdowns)

**Reporting Frequency:** Monthly preferred, yearly minimum
**Target/Benchmark:** Compare to transplants performed to assess backlog growth

---

### KPI 3.2: Registrations Added to Waitlist (Monthly/Yearly)
**Definition:** Count of new waitlist registrations (candidates can have multiple registrations)

**Business Purpose:**
- More granular than candidate count
- Tracks multi-organ listings
- Input to allocation complexity analysis

**Calculation:**
```sql
SUM(Number of registrations added)
GROUP BY Year, Organ
```

**Source Tables:**
- `Overview - National`
- `Waitlist-Candidate Registration`

**Reporting Frequency:** Monthly/Yearly
**Relationship:** Registrations ≥ Candidates (one candidate can register for multiple organs)

---

### KPI 3.3: Waitlist Removal Reason Distribution
**Definition:** Percentage breakdown of reasons for waitlist removal

**Business Purpose:**
- **CRITICAL QUALITY METRIC**
- Track positive outcomes (transplanted) vs. negative outcomes (died, too sick)
- Identify opportunities to improve outcomes
- Regulatory reporting

**Calculation:**
```sql
(COUNT of specific removal reason / TOTAL removals) * 100
FROM Waitlist - OTC Removal Reasons
GROUP BY Transplant Center, Organ
```

**Source Tables:**
- `Waitlist - OTC Removal Reasons`

**Key Removal Reasons:**
- **Positive Outcomes:**
  - Received Deceased Donor Transplant
  - Received Living Donor Transplant
  - Received Transplant Elsewhere
  - Recovered without Transplant

- **Negative Outcomes:**
  - **Died (CRITICAL METRIC)**
  - Too sick for Transplant

- **Neutral:**
  - Transferred to Another Center
  - Other Reasons

**Reporting Frequency:** Quarterly/Yearly
**Target/Benchmark:** Minimize "Died" percentage, maximize "Transplanted" percentage

---

### KPI 3.4: Waitlist Mortality Rate
**Definition:** Percentage of waitlist removals due to death

**Business Purpose:**
- **PRIMARY QUALITY INDICATOR**
- Measures system failure to provide timely transplants
- Regulatory compliance metric
- Patient safety indicator

**Calculation:**
```sql
(COUNT of 'Died' removals / TOTAL removals) * 100
GROUP BY Transplant Center, Organ
```

**Source Tables:**
- `Waitlist - OTC Removal Reasons`

**Reporting Frequency:** Quarterly (critical metric)
**Target/Benchmark:** Minimize; varies by organ acuity
**Known Limitations:**
- Reflects waitlist outcomes, not overall patient population
- Higher for organs with longer wait times (e.g., kidney)

---

## 4. QUALITY AND OUTCOMES METRICS

### KPI 4.1: Graft Survival Rate at 30 Days and 1 Year
**Definition:** Percentage of transplants with functioning graft at 30 days and 1 year post-transplant

**Business Purpose:**
- **CRITICAL CLINICAL QUALITY METRIC**
- Measures surgical and post-operative care quality
- Benchmark transplant centers
- Regulatory compliance (CMS conditions of participation)

**Calculation:**
```sql
Percent of Transplants with Functioning Graft at [timeframe]
FROM OTC Outcome Measures
```

**Source Tables:**
- `OTC Outcome Measures` (Center × Donor Type × Organ grain)

**Reporting Frequency:** Yearly (as provided by OPTN)
**Target/Benchmark:**
- 30-day graft survival: >95% for most organs
- 1-year graft survival: >85-90% (varies by organ)

**Known Limitations:**
- Null values for low-volume centers or insufficient follow-up
- Does not adjust for patient risk factors
- Lag time in reporting (requires 1+ year follow-up)

---

### KPI 4.2: Patient Survival Rate at 30 Days and 1 Year
**Definition:** Percentage of transplant recipients alive at 30 days and 1 year post-transplant

**Business Purpose:**
- **PRIMARY PATIENT SAFETY METRIC**
- Measures overall transplant program quality
- Regulatory requirement for transplant center certification
- Patient informed consent information

**Calculation:**
```sql
Percent of Patients Alive at [timeframe]
FROM OTC Outcome Measures
```

**Source Tables:**
- `OTC Outcome Measures`

**Reporting Frequency:** Yearly (as provided by OPTN)
**Target/Benchmark:**
- 30-day patient survival: >98% for most organs
- 1-year patient survival: >90-95% (varies by organ)

**Regulatory Significance:**
- CMS monitors for centers with worse-than-expected outcomes
- Persistent poor performance can lead to decertification

---

### KPI 4.3: Organ Utilization Rate
**Definition:** Percentage of recovered organs that were transplanted (same as POTR)

**Business Purpose:**
- Minimize organ discard
- Optimize allocation system
- Identify reasons for non-utilization

**Calculation:**
```sql
(Organs transplanted / Organs recovered) * 100
-- Equivalent to POTR
```

**Source Tables:**
- `OPO - POTR`
- Derived from `Overview - National` (deceased donor organs recovered vs. transplanted)

**Reporting Frequency:** Yearly
**Target/Benchmark:** Maximize utilization while maintaining quality

---

## 5. GEOGRAPHIC AND DEMOGRAPHIC METRICS

### KPI 5.1: Transplants by State (Geographic Distribution)
**Definition:** Count and percentage of transplants by patient state of residence

**Business Purpose:**
- Identify geographic access disparities
- Regional capacity planning
- Inform allocation policy

**Calculation:**
```sql
COUNT of transplants
GROUP BY State of Residence
```

**Source Tables:**
- `Overview - State`

**Reporting Frequency:** Yearly
**Known Limitations:**
- State of residence ≠ state of transplant center
- Small states may have suppressed data

---

### KPI 5.2: Donor Demographics Distribution
**Definition:** Percentage breakdown of donors by age, sex, and race/ethnicity

**Business Purpose:**
- Understand donor pool composition
- Inform community outreach and education
- Equity analysis

**Calculation:**
```sql
(Donor Count in demographic category / Total donor count) * 100
GROUP BY Category, Level, Donor Type
```

**Source Tables:**
- `Donor Demographics`

**Reporting Frequency:** Yearly
**Equity Considerations:**
- Compare donor demographics to recipient demographics
- Identify underrepresented donor populations

---

### KPI 5.3: Recipient Demographics Distribution
**Definition:** Percentage breakdown of transplant recipients by age, sex, and race/ethnicity

**Business Purpose:**
- Monitor equity in organ allocation
- Identify disparities in access to transplantation
- Inform policy and outreach

**Calculation:**
```sql
(Recipient count in demographic category / Total recipients) * 100
GROUP BY demographic category
```

**Source Tables:**
- `Recipient Demographics`
- `Waitlist-Candidate Registration` (for waitlist demographics comparison)

**Reporting Frequency:** Yearly
**Known Analysis:**
- Compare recipient demographics to waitlist demographics
- Identify allocation disparities

---

### KPI 5.4: Pediatric Transplant Activity
**Definition:** Count and percentage of transplants performed in pediatric patients (<18 years)

**Business Purpose:**
- Monitor specialized pediatric programs
- Ensure adequate access for pediatric patients
- Regulatory requirement

**Calculation:**
```sql
SUM(Pediatric Distinct Recipients or Pediatric Transplants)
/ SUM(Total Recipients or Total Transplants) * 100
```

**Source Tables:**
- `Recipient Demographics`
- `Waitlist-Candidate Registration`
- `OTC Transplants by Demographics`

**Reporting Frequency:** Yearly
**Special Considerations:**
- Pediatric patients have priority in allocation
- Smaller patient volumes require careful interpretation

---

## 6. OPERATIONAL COMPLIANCE METRICS

### KPI 6.1: Data Completeness Rate
**Definition:** Percentage of expected data fields populated with valid values

**Business Purpose:**
- **AUDIT READINESS**
- Ensure data quality for regulatory reporting
- Identify data collection issues
- Maintain compliance with OPTN data submission requirements

**Calculation:**
```sql
(COUNT of non-null valid values / COUNT of expected values) * 100
BY dataset, field
```

**Source Tables:**
- All tables (validation check)

**Reporting Frequency:** Monthly (data quality dashboard)
**Target/Benchmark:** >95% completeness for critical fields

---

### KPI 6.2: Data Refresh Timeliness
**Definition:** Lag time between data period end date and last refresh date

**Business Purpose:**
- Monitor data currency
- Ensure timely reporting
- Identify data pipeline delays

**Calculation:**
```sql
DATEDIFF(Last Refresh Date, Date Range for Data - End)
```

**Source Tables:**
- All tables with metadata fields

**Reporting Frequency:** Weekly
**Target/Benchmark:** <30 days lag for operational reporting

---

### KPI 6.3: Data Quality Exceptions
**Definition:** Count of records failing validation rules

**Business Purpose:**
- Proactive data quality management
- Identify systematic data issues
- Audit trail for data corrections

**Calculation:**
```sql
COUNT of records failing validation rules
GROUP BY validation rule, dataset
```

**Source Tables:**
- Validation audit table (to be created)

**Reporting Frequency:** Daily/Weekly
**Target/Benchmark:** Zero critical validation failures

---

## KPI Reporting Matrix

| KPI Category | KPI Name | Frequency | Owner | Regulatory | LiveOnNY Priority |
|--------------|----------|-----------|-------|------------|-------------------|
| Donation Activity | Total Deceased Donors Recovered | Monthly | OPO Operations | Yes | High |
| Donation Activity | Procured Organ Transplant Rate (POTR) | Yearly | OPO Quality | **Yes (HRSA)** | **Critical** |
| Transplant Throughput | Total Transplants Performed | Monthly | Clinical Ops | Yes | High |
| Transplant Throughput | Time to Transplant | Yearly | Clinical Ops | Yes | High |
| Waitlist Management | Candidates Added to Waitlist | Monthly | Clinical Ops | Yes | Medium |
| Waitlist Management | Waitlist Mortality Rate | Quarterly | Quality Dept | **Yes (CMS)** | **Critical** |
| Quality Outcomes | Graft Survival Rate (30d, 1yr) | Yearly | Clinical Quality | **Yes (CMS)** | **Critical** |
| Quality Outcomes | Patient Survival Rate (30d, 1yr) | Yearly | Clinical Quality | **Yes (CMS)** | **Critical** |
| Geographic/Demographic | Transplants by State | Yearly | Analytics | No | Medium |
| Geographic/Demographic | Donor/Recipient Demographics | Yearly | Quality/Equity | Yes | Medium |
| Operational Compliance | Data Completeness Rate | Monthly | Data Management | **Yes** | High |

---

## Known Limitations and Future Enhancements

### Current Data Grain Limitations
1. **Temporal:** Year-level only (no month, week, day)
   - **Impact:** Cannot calculate monthly/weekly KPIs with current data
   - **Workaround:** Report yearly, note limitation in documentation

2. **Geographic:** State-level only (no ZIP, county for patients)
   - **Impact:** Limited geographic analysis granularity
   - **Available:** County-level OPO service areas

3. **Patient-Level:** No individual records
   - **Impact:** Cannot calculate median wait times, survival curves
   - **Available:** Aggregate counts and percentages only

### Data Quality Considerations
1. **Missing Values:** "." represents unavailable/suppressed data
2. **Small Cell Suppression:** Counts <11 may be suppressed
3. **Null Percentages:** Low-volume centers have null outcome metrics

### Future Data Sources for Enhanced KPIs
1. **OPTN STAR Files** (requires DUA):
   - Patient-level data
   - Precise event dates
   - Comorbidities and risk factors

2. **SRTR Risk-Adjusted Metrics:**
   - Expected vs. observed outcomes
   - Risk-stratified benchmarks

3. **Internal LiveOnNY Operational Data:**
   - Referral volumes
   - Consent rates
   - Organ recovery timelines
   - Allocation decisions

---

## Document Change Log

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | 2026-01-21 | Allen Xu | Initial KPI definitions |

---

## References

1. HRSA OPTN Metrics: https://optn.transplant.hrsa.gov/data/
2. CMS Conditions of Participation for Transplant Centers: https://www.cms.gov/
3. OPTN Final Rule (42 CFR Part 121): Federal regulations for organ allocation

---

**Document Status:** Complete for Phase 1
**Next Steps:** Implement KPI queries in SQL and create reporting views

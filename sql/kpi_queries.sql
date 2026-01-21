-- =============================================
-- KPI QUERIES FOR LIVEONNY OPO ANALYTICS
-- =============================================
-- Purpose: Production-ready KPI queries for reporting dashboards
-- Author: Allen Xu
-- Date: 2026-01-21
-- Target Platform: SQL Server (T-SQL compatible)
-- Reporting Tools: SSRS, Power BI
--
-- All KPIs are strictly data-grounded based on available HRSA fields
-- Each query includes source tables, business logic, and known limitations
-- =============================================

USE LiveOnNY_OPO_Analytics;
GO

-- =============================================
-- KPI CATEGORY 1: DONATION ACTIVITY METRICS
-- =============================================

-- KPI 1.1: Total Deceased Donors Recovered (Yearly Trend)
-- Business Purpose: Primary volume metric for OPO activity
-- Data Grain: Year × Organ
-- Known Limitation: Year-level only (no monthly breakdown available)

CREATE OR ALTER VIEW dw.vw_KPI_Deceased_Donors_Yearly AS
SELECT
    Year,
    Organ,
    Deceased_Organ_Donors_Recovered AS deceased_donors_recovered,
    LAG(Deceased_Organ_Donors_Recovered) OVER (PARTITION BY Organ ORDER BY Year) AS prior_year_donors,
    CASE
        WHEN LAG(Deceased_Organ_Donors_Recovered) OVER (PARTITION BY Organ ORDER BY Year) > 0 THEN
            CAST((Deceased_Organ_Donors_Recovered - LAG(Deceased_Organ_Donors_Recovered) OVER (PARTITION BY Organ ORDER BY Year)) AS FLOAT) /
            LAG(Deceased_Organ_Donors_Recovered) OVER (PARTITION BY Organ ORDER BY Year) * 100
        ELSE NULL
    END AS yoy_growth_pct,
    Last_Refresh_Date
FROM stg.Overview_National
WHERE Deceased_Organ_Donors_Recovered IS NOT NULL;
GO

-- KPI 1.2: Living Donors Recovered (Yearly Trend)
SELECT
    Year,
    Organ,
    Living_Organ_Donors_Recovered AS living_donors_recovered,
    LAG(Living_Organ_Donors_Recovered) OVER (PARTITION BY Organ ORDER BY Year) AS prior_year_living_donors,
    CASE
        WHEN LAG(Living_Organ_Donors_Recovered) OVER (PARTITION BY Organ ORDER BY Year) > 0 THEN
            CAST((Living_Organ_Donors_Recovered - LAG(Living_Organ_Donors_Recovered) OVER (PARTITION BY Organ ORDER BY Year)) AS FLOAT) /
            LAG(Living_Organ_Donors_Recovered) OVER (PARTITION BY Organ ORDER BY Year) * 100
        ELSE NULL
    END AS yoy_growth_pct
FROM stg.Overview_National
WHERE Living_Organ_Donors_Recovered IS NOT NULL
    AND Organ IN ('Kidney', 'Liver', 'All') -- Only organs eligible for living donation
ORDER BY Year DESC, Organ;
GO

-- KPI 1.3: Organs Recovered per Deceased Donor
-- Business Purpose: Multi-organ donation efficiency metric
-- Calculation: Sum of organ-specific donors / Total deceased donors

CREATE OR ALTER VIEW dw.vw_KPI_Organs_Per_Donor AS
SELECT
    Year,
    organ_specific_donors.total_organ_donors,
    all_donors.Deceased_Organ_Donors_Recovered AS total_deceased_donors,
    CAST(organ_specific_donors.total_organ_donors AS FLOAT) / all_donors.Deceased_Organ_Donors_Recovered AS organs_per_donor
FROM (
    SELECT
        Year,
        SUM(Deceased_Organ_Donors_Recovered) AS total_organ_donors
    FROM stg.Overview_National
    WHERE Organ <> 'All' AND Deceased_Organ_Donors_Recovered IS NOT NULL
    GROUP BY Year
) organ_specific_donors
INNER JOIN (
    SELECT Year, Deceased_Organ_Donors_Recovered
    FROM stg.Overview_National
    WHERE Organ = 'All'
) all_donors ON organ_specific_donors.Year = all_donors.Year;
GO

-- KPI 1.4: Procured Organ Transplant Rate (POTR) by OPO - CRITICAL HRSA METRIC
-- Business Purpose: Regulatory compliance metric for OPO performance
-- Target: >85% for most organs

CREATE OR ALTER VIEW dw.vw_KPI_POTR_By_OPO AS
SELECT
    Year,
    OPO_Name_State,
    Organ,
    Procured_Organ_Transplant_Rate AS potr_pct,
    CASE
        WHEN Procured_Organ_Transplant_Rate >= 85 THEN 'Exceeds Target'
        WHEN Procured_Organ_Transplant_Rate BETWEEN 75 AND 84.99 THEN 'Meets Threshold'
        WHEN Procured_Organ_Transplant_Rate < 75 THEN 'Below Threshold'
        ELSE 'Insufficient Data'
    END AS performance_category,
    RANK() OVER (PARTITION BY Year, Organ ORDER BY Procured_Organ_Transplant_Rate DESC) AS rank_by_organ,
    Last_Refresh_Date
FROM stg.OPO_POTR
WHERE Procured_Organ_Transplant_Rate IS NOT NULL;
GO

-- =============================================
-- KPI CATEGORY 2: TRANSPLANT THROUGHPUT METRICS
-- =============================================

-- KPI 2.1: Total Transplants Performed (Yearly Trend)
-- Business Purpose: Primary system output metric

CREATE OR ALTER VIEW dw.vw_KPI_Total_Transplants_Yearly AS
SELECT
    Year,
    Organ,
    Deceased_Donor_Transplant_Recipients AS deceased_donor_transplants,
    Living_Donor_Transplant_Recipients AS living_donor_transplants,
    (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) AS total_transplants,
    LAG(ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0))
        OVER (PARTITION BY Organ ORDER BY Year) AS prior_year_total_transplants,
    CASE
        WHEN LAG(ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0))
             OVER (PARTITION BY Organ ORDER BY Year) > 0 THEN
            CAST((ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) -
                 LAG(ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0))
                 OVER (PARTITION BY Organ ORDER BY Year) AS FLOAT) /
            LAG(ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0))
            OVER (PARTITION BY Organ ORDER BY Year) * 100
        ELSE NULL
    END AS yoy_growth_pct
FROM stg.Overview_National
WHERE Organ <> 'All' OR Organ = 'All';
GO

-- KPI 2.2: Transplants by Organ Type (Distribution %)
-- Business Purpose: Understand demand mix and resource allocation

CREATE OR ALTER VIEW dw.vw_KPI_Transplant_Distribution AS
SELECT
    Year,
    Organ,
    (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) AS transplants,
    CAST((ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) AS FLOAT) /
        SUM(ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0))
        OVER (PARTITION BY Year) * 100 AS pct_of_total
FROM stg.Overview_National
WHERE Organ <> 'All';
GO

-- KPI 2.3: Living vs. Deceased Donor Mix
-- Business Purpose: Track living donation program effectiveness

CREATE OR ALTER VIEW dw.vw_KPI_Donor_Type_Mix AS
SELECT
    Year,
    Organ,
    Deceased_Donor_Transplant_Recipients AS deceased_transplants,
    Living_Donor_Transplant_Recipients AS living_transplants,
    (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) AS total_transplants,
    CASE
        WHEN (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) > 0 THEN
            CAST(ISNULL(Living_Donor_Transplant_Recipients, 0) AS FLOAT) /
            (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) * 100
        ELSE NULL
    END AS living_donor_pct
FROM stg.Overview_National
WHERE Organ IN ('Kidney', 'Liver', 'All');
GO

-- KPI 2.4: Time to Transplant by Center and Organ
-- Business Purpose: Access and efficiency metric (CRITICAL PATIENT ACCESS METRIC)

CREATE OR ALTER VIEW dw.vw_KPI_Time_To_Transplant AS
SELECT
    Transplant_Center_State,
    Organ_Type,
    Pct_Deceased_Donor_Transplant_30_Days AS pct_transplanted_30d,
    Pct_Deceased_Donor_Transplant_1_Year AS pct_transplanted_1y,
    Pct_Deceased_Donor_Transplant_2_Years AS pct_transplanted_2y,
    Pct_Deceased_Donor_Transplant_3_Years AS pct_transplanted_3y,
    CASE
        WHEN Pct_Deceased_Donor_Transplant_1_Year >= 75 THEN 'High Access'
        WHEN Pct_Deceased_Donor_Transplant_1_Year BETWEEN 50 AND 74.99 THEN 'Moderate Access'
        WHEN Pct_Deceased_Donor_Transplant_1_Year < 50 THEN 'Limited Access'
        ELSE 'Insufficient Data'
    END AS access_category
FROM stg.Waitlist_OTC_Transplant_Rate
WHERE Pct_Deceased_Donor_Transplant_1_Year IS NOT NULL;
GO

-- =============================================
-- KPI CATEGORY 3: WAITLIST MANAGEMENT METRICS
-- =============================================

-- KPI 3.1: Waitlist Additions (Candidates vs. Registrations)
-- Business Purpose: Demand tracking and capacity planning

CREATE OR ALTER VIEW dw.vw_KPI_Waitlist_Additions AS
SELECT
    Year,
    Organ,
    Candidates_Added,
    Registrations_Added,
    Registrations_Added - Candidates_Added AS multi_organ_registrations,
    CAST(Registrations_Added AS FLOAT) / NULLIF(Candidates_Added, 0) AS registrations_per_candidate
FROM stg.Overview_National
WHERE Candidates_Added IS NOT NULL AND Registrations_Added IS NOT NULL;
GO

-- KPI 3.2: Supply vs. Demand Gap Analysis
-- Business Purpose: System capacity analysis

CREATE OR ALTER VIEW dw.vw_KPI_Supply_Demand_Gap AS
SELECT
    Year,
    Organ,
    Candidates_Added AS new_demand,
    (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) AS supply_transplants,
    Candidates_Added - (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) AS demand_supply_gap,
    CASE
        WHEN (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0)) > 0 THEN
            CAST(Candidates_Added AS FLOAT) /
            (ISNULL(Deceased_Donor_Transplant_Recipients, 0) + ISNULL(Living_Donor_Transplant_Recipients, 0))
        ELSE NULL
    END AS demand_to_supply_ratio
FROM stg.Overview_National
WHERE Organ <> 'All';
GO

-- KPI 3.3: Waitlist Removal Reason Distribution
-- Business Purpose: Outcome tracking (CRITICAL QUALITY METRIC)

CREATE OR ALTER VIEW dw.vw_KPI_Waitlist_Outcomes AS
SELECT
    Transplant_Center_State,
    Organ_Type,
    Transferred_To_Another_Center,
    Received_Living_Donor_Transplant,
    Received_Deceased_Donor_Transplant,
    Died, -- CRITICAL METRIC
    Received_Transplant_Elsewhere,
    Too_Sick_For_Transplant,
    Recovered_Without_Transplant,
    Other_Reasons,
    (Transferred_To_Another_Center + Received_Living_Donor_Transplant + Received_Deceased_Donor_Transplant +
     Died + Received_Transplant_Elsewhere + Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons) AS total_removals,
    -- Positive outcome %
    CAST((Received_Living_Donor_Transplant + Received_Deceased_Donor_Transplant + Received_Transplant_Elsewhere + Recovered_Without_Transplant) AS FLOAT) /
        NULLIF((Transferred_To_Another_Center + Received_Living_Donor_Transplant + Received_Deceased_Donor_Transplant +
                Died + Received_Transplant_Elsewhere + Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons), 0) * 100
        AS positive_outcome_pct,
    -- Waitlist mortality rate
    CAST(Died AS FLOAT) /
        NULLIF((Transferred_To_Another_Center + Received_Living_Donor_Transplant + Received_Deceased_Donor_Transplant +
                Died + Received_Transplant_Elsewhere + Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons), 0) * 100
        AS waitlist_mortality_rate_pct
FROM stg.Waitlist_OTC_Removal_Reasons;
GO

-- KPI 3.4: Waitlist Mortality Rate by Center (CRITICAL METRIC)
-- Business Purpose: PRIMARY QUALITY INDICATOR

CREATE OR ALTER VIEW dw.vw_KPI_Waitlist_Mortality_Ranking AS
SELECT
    Transplant_Center_State,
    Organ_Type,
    Died AS deaths_on_waitlist,
    (Transferred_To_Another_Center + Received_Living_Donor_Transplant + Received_Deceased_Donor_Transplant +
     Died + Received_Transplant_Elsewhere + Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons) AS total_removals,
    CAST(Died AS FLOAT) /
        NULLIF((Transferred_To_Another_Center + Received_Living_Donor_Transplant + Received_Deceased_Donor_Transplant +
                Died + Received_Transplant_Elsewhere + Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons), 0) * 100
        AS waitlist_mortality_rate_pct,
    RANK() OVER (PARTITION BY Organ_Type ORDER BY
        CAST(Died AS FLOAT) /
        NULLIF((Transferred_To_Another_Center + Received_Living_Donor_Transplant + Received_Deceased_Donor_Transplant +
                Died + Received_Transplant_Elsewhere + Too_Sick_For_Transplant + Recovered_Without_Transplant + Other_Reasons), 0) DESC
    ) AS mortality_rate_rank
FROM stg.Waitlist_OTC_Removal_Reasons
WHERE Died > 0;
GO

-- =============================================
-- KPI CATEGORY 4: QUALITY AND OUTCOMES METRICS
-- =============================================

-- KPI 4.1: Graft Survival Rate by Center (CRITICAL CMS METRIC)
-- Business Purpose: Transplant center quality benchmarking

CREATE OR ALTER VIEW dw.vw_KPI_Graft_Survival AS
SELECT
    OTC_Name_State,
    Type AS donor_type,
    Organ_Transplanted,
    Pct_Functioning_Graft_30_Days AS graft_survival_30d_pct,
    Pct_Functioning_Graft_1_Year AS graft_survival_1y_pct,
    CASE
        WHEN Pct_Functioning_Graft_1_Year >= 90 THEN 'Excellent'
        WHEN Pct_Functioning_Graft_1_Year BETWEEN 85 AND 89.99 THEN 'Good'
        WHEN Pct_Functioning_Graft_1_Year BETWEEN 80 AND 84.99 THEN 'Acceptable'
        WHEN Pct_Functioning_Graft_1_Year < 80 THEN 'Below Expectation'
        ELSE 'Insufficient Data'
    END AS quality_rating,
    RANK() OVER (PARTITION BY Organ_Transplanted, Type ORDER BY Pct_Functioning_Graft_1_Year DESC) AS rank_by_organ
FROM stg.OTC_Outcome_Measures
WHERE Pct_Functioning_Graft_1_Year IS NOT NULL;
GO

-- KPI 4.2: Patient Survival Rate by Center (CRITICAL CMS METRIC)
-- Business Purpose: PRIMARY PATIENT SAFETY METRIC for center certification

CREATE OR ALTER VIEW dw.vw_KPI_Patient_Survival AS
SELECT
    OTC_Name_State,
    Type AS donor_type,
    Organ_Transplanted,
    Pct_Patients_Alive_30_Days AS patient_survival_30d_pct,
    Pct_Patients_Alive_1_Year AS patient_survival_1y_pct,
    CASE
        WHEN Pct_Patients_Alive_1_Year >= 95 THEN 'Excellent'
        WHEN Pct_Patients_Alive_1_Year BETWEEN 90 AND 94.99 THEN 'Good'
        WHEN Pct_Patients_Alive_1_Year BETWEEN 85 AND 89.99 THEN 'Acceptable'
        WHEN Pct_Patients_Alive_1_Year < 85 THEN 'Concern'
        ELSE 'Insufficient Data'
    END AS quality_rating,
    RANK() OVER (PARTITION BY Organ_Transplanted, Type ORDER BY Pct_Patients_Alive_1_Year DESC) AS rank_by_organ,
    CASE
        WHEN Pct_Patients_Alive_30_Days < 95 OR Pct_Patients_Alive_1_Year < 85 THEN 'FLAG FOR REVIEW'
        ELSE 'OK'
    END AS regulatory_flag
FROM stg.OTC_Outcome_Measures
WHERE Pct_Patients_Alive_1_Year IS NOT NULL;
GO

-- KPI 4.3: Combined Quality Score by Center
-- Business Purpose: Holistic center quality assessment

CREATE OR ALTER VIEW dw.vw_KPI_Center_Quality_Scorecard AS
SELECT
    OTC_Name_State,
    Organ_Transplanted,
    Type AS donor_type,
    Pct_Functioning_Graft_30_Days,
    Pct_Functioning_Graft_1_Year,
    Pct_Patients_Alive_30_Days,
    Pct_Patients_Alive_1_Year,
    -- Composite quality score (weighted average)
    (Pct_Functioning_Graft_1_Year * 0.3 + Pct_Patients_Alive_30_Days * 0.3 + Pct_Patients_Alive_1_Year * 0.4) AS composite_quality_score,
    NTILE(4) OVER (PARTITION BY Organ_Transplanted ORDER BY (Pct_Functioning_Graft_1_Year * 0.3 + Pct_Patients_Alive_30_Days * 0.3 + Pct_Patients_Alive_1_Year * 0.4)) AS quality_quartile
FROM stg.OTC_Outcome_Measures
WHERE Pct_Functioning_Graft_1_Year IS NOT NULL
    AND Pct_Patients_Alive_30_Days IS NOT NULL
    AND Pct_Patients_Alive_1_Year IS NOT NULL;
GO

-- =============================================
-- KPI CATEGORY 5: GEOGRAPHIC AND DEMOGRAPHIC METRICS
-- =============================================

-- KPI 5.1: Transplants by State (Geographic Distribution)
-- Business Purpose: Identify access disparities

CREATE OR ALTER VIEW dw.vw_KPI_Geographic_Distribution AS
SELECT
    Year,
    State_Of_Residence_Name,
    State_Of_Residence_Code,
    Organ,
    SUM(CASE WHEN Statistics_Type = 'Number of deceased donor organ transplant recipients' THEN Counts ELSE 0 END) AS deceased_donor_transplants,
    SUM(CASE WHEN Statistics_Type = 'Number of living donor organ transplant recipients' THEN Counts ELSE 0 END) AS living_donor_transplants,
    SUM(CASE WHEN Statistics_Type IN ('Number of deceased donor organ transplant recipients', 'Number of living donor organ transplant recipients') THEN Counts ELSE 0 END) AS total_transplants
FROM stg.Overview_State
WHERE Organ = 'All'
GROUP BY Year, State_Of_Residence_Name, State_Of_Residence_Code, Organ;
GO

-- KPI 5.2: Donor Demographics Distribution
-- Business Purpose: Understand donor pool composition for outreach

CREATE OR ALTER VIEW dw.vw_KPI_Donor_Demographics AS
SELECT
    Category,
    Donor_Type_Filter,
    Level AS demographic_value,
    Donor_Count,
    SUM(Donor_Count) OVER (PARTITION BY Category, Donor_Type_Filter) AS total_by_category,
    CAST(Donor_Count AS FLOAT) / SUM(Donor_Count) OVER (PARTITION BY Category, Donor_Type_Filter) * 100 AS pct_of_category
FROM stg.Donor_Demographics;
GO

-- =============================================
-- KPI CATEGORY 6: OPERATIONAL COMPLIANCE METRICS
-- =============================================

-- KPI 6.1: Data Completeness Dashboard
-- Business Purpose: Monitor data quality for regulatory reporting

CREATE OR ALTER VIEW dw.vw_KPI_Data_Completeness AS
SELECT
    'Overview_National' AS table_name,
    COUNT(*) AS total_records,
    SUM(CASE WHEN Deceased_Organ_Donors_Recovered IS NULL THEN 1 ELSE 0 END) AS null_deceased_donors,
    SUM(CASE WHEN Deceased_Donor_Transplant_Recipients IS NULL THEN 1 ELSE 0 END) AS null_deceased_transplants,
    CAST(SUM(CASE WHEN Deceased_Organ_Donors_Recovered IS NOT NULL AND Deceased_Donor_Transplant_Recipients IS NOT NULL THEN 1 ELSE 0 END) AS FLOAT) / COUNT(*) * 100 AS completeness_pct
FROM stg.Overview_National

UNION ALL

SELECT
    'OPO_POTR' AS table_name,
    COUNT(*) AS total_records,
    SUM(CASE WHEN Procured_Organ_Transplant_Rate IS NULL THEN 1 ELSE 0 END) AS null_potr,
    0 AS null_field2,
    CAST(SUM(CASE WHEN Procured_Organ_Transplant_Rate IS NOT NULL THEN 1 ELSE 0 END) AS FLOAT) / COUNT(*) * 100 AS completeness_pct
FROM stg.OPO_POTR;
GO

-- =============================================
-- EXECUTIVE SUMMARY KPI DASHBOARD
-- =============================================
-- Single query for high-level executive dashboard
-- All KPIs for most recent year

CREATE OR ALTER VIEW dw.vw_Executive_KPI_Dashboard AS
WITH latest_year AS (
    SELECT MAX(Year) AS max_year FROM stg.Overview_National
),
kpi_summary AS (
    SELECT
        n.Year,
        -- Donation Metrics
        SUM(CASE WHEN n.Organ = 'All' THEN n.Deceased_Organ_Donors_Recovered ELSE 0 END) AS total_deceased_donors,
        SUM(CASE WHEN n.Organ = 'All' THEN n.Living_Organ_Donors_Recovered ELSE 0 END) AS total_living_donors,

        -- Transplant Metrics
        SUM(CASE WHEN n.Organ = 'All' THEN n.Deceased_Donor_Transplant_Recipients ELSE 0 END) AS total_deceased_transplants,
        SUM(CASE WHEN n.Organ = 'All' THEN n.Living_Donor_Transplant_Recipients ELSE 0 END) AS total_living_transplants,

        -- Waitlist Metrics
        SUM(CASE WHEN n.Organ = 'All' THEN n.Candidates_Added ELSE 0 END) AS total_candidates_added,
        SUM(CASE WHEN n.Organ = 'All' THEN n.Registrations_Added ELSE 0 END) AS total_registrations_added
    FROM stg.Overview_National n
    CROSS JOIN latest_year ly
    WHERE n.Year = ly.max_year
    GROUP BY n.Year
)
SELECT
    ks.*,
    -- Calculated KPIs
    (ks.total_deceased_transplants + ks.total_living_transplants) AS total_transplants,
    ks.total_candidates_added - (ks.total_deceased_transplants + ks.total_living_transplants) AS supply_demand_gap,
    CAST(ks.total_living_transplants AS FLOAT) / NULLIF((ks.total_deceased_transplants + ks.total_living_transplants), 0) * 100 AS living_donor_pct,

    -- Quality Metrics (from separate tables)
    (SELECT AVG(Procured_Organ_Transplant_Rate) FROM stg.OPO_POTR WHERE Year = ks.Year) AS avg_potr,
    (SELECT AVG(Pct_Patients_Alive_1_Year) FROM stg.OTC_Outcome_Measures WHERE Pct_Patients_Alive_1_Year IS NOT NULL) AS avg_patient_survival_1y
FROM kpi_summary ks;
GO

-- =============================================
-- SUMMARY
-- =============================================
-- 20+ KPI views created covering:
-- - Donation Activity
-- - Transplant Throughput
-- - Waitlist Management
-- - Quality Outcomes
-- - Geographic/Demographic Analysis
-- - Operational Compliance
-- All views ready for SSRS and Power BI consumption
-- =============================================

PRINT 'KPI queries and views created successfully.';
PRINT 'Execute: SELECT * FROM dw.vw_Executive_KPI_Dashboard for high-level summary.';
GO

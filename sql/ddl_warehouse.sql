-- =============================================
-- WAREHOUSE TABLE DDL FOR LIVEONNY OPO ANALYTICS
-- =============================================
-- Purpose: Star schema warehouse for organ donation and transplant analytics
-- Author: Allen Xu
-- Date: 2026-01-21
-- Target Platform: SQL Server (T-SQL compatible)
--
-- Design Principles:
-- 1. Dimensional modeling (star schema) for SSRS and Power BI reporting
-- 2. Separate dimensions from facts
-- 3. Surrogate keys for dimensions, natural keys preserved as business keys
-- 4. Slowly Changing Dimension (SCD) Type 2 for historical tracking where needed
-- 5. Conformed dimensions for consistent reporting
-- 6. Fact tables at appropriate grain for KPI calculations
-- =============================================

USE LiveOnNY_OPO_Analytics;
GO

-- Create warehouse schema if not exists
IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'dw')
BEGIN
    EXEC('CREATE SCHEMA dw');
END
GO

-- =============================================
-- DIMENSION: Date
-- =============================================
-- Standard date dimension for time-series analysis
-- Grain: One row per date

IF OBJECT_ID('dw.Dim_Date', 'U') IS NOT NULL
    DROP TABLE dw.Dim_Date;
GO

CREATE TABLE dw.Dim_Date (
    date_key INT PRIMARY KEY, -- Format: YYYYMMDD
    full_date DATE NOT NULL UNIQUE,
    year INT NOT NULL,
    quarter INT NOT NULL,
    month INT NOT NULL,
    month_name VARCHAR(10) NOT NULL,
    week_of_year INT NOT NULL,
    day_of_month INT NOT NULL,
    day_of_week INT NOT NULL,
    day_name VARCHAR(10) NOT NULL,
    is_weekend BIT NOT NULL,
    is_holiday BIT NOT NULL DEFAULT 0,
    fiscal_year INT NOT NULL, -- Assuming calendar year = fiscal year
    fiscal_quarter INT NOT NULL,
    fiscal_month INT NOT NULL
);
GO

CREATE NONCLUSTERED INDEX IX_Dim_Date_Year_Month ON dw.Dim_Date (year, month);
CREATE NONCLUSTERED INDEX IX_Dim_Date_FullDate ON dw.Dim_Date (full_date);
GO

-- =============================================
-- DIMENSION: Geography (State Level)
-- =============================================
-- State-level geography dimension
-- Grain: One row per US state

IF OBJECT_ID('dw.Dim_Geography_State', 'U') IS NOT NULL
    DROP TABLE dw.Dim_Geography_State;
GO

CREATE TABLE dw.Dim_Geography_State (
    state_key INT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key
    state_code CHAR(2) NOT NULL UNIQUE, -- Business key
    state_name VARCHAR(50) NOT NULL,
    region VARCHAR(20) NULL, -- West, South, Midwest, Northeast
    division VARCHAR(30) NULL, -- Census division
    is_active BIT NOT NULL DEFAULT 1,
    effective_date DATE NOT NULL DEFAULT GETDATE(),
    end_date DATE NULL, -- SCD Type 2
    is_current BIT NOT NULL DEFAULT 1,

    -- Audit
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    updated_date DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO

CREATE NONCLUSTERED INDEX IX_Dim_Geography_State_Code ON dw.Dim_Geography_State (state_code);
GO

-- =============================================
-- DIMENSION: Geography (County Level)
-- =============================================
-- County-level geography for OPO service areas
-- Grain: One row per US county

IF OBJECT_ID('dw.Dim_Geography_County', 'U') IS NOT NULL
    DROP TABLE dw.Dim_Geography_County;
GO

CREATE TABLE dw.Dim_Geography_County (
    county_key INT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key
    county_fips CHAR(5) NOT NULL UNIQUE, -- Business key
    state_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Geography_State(state_key),
    state_fips CHAR(2) NOT NULL,
    county_fips_code CHAR(3) NOT NULL,
    county_name VARCHAR(100) NOT NULL,
    state_name VARCHAR(50) NOT NULL,
    is_active BIT NOT NULL DEFAULT 1,

    -- Audit
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    updated_date DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO

CREATE NONCLUSTERED INDEX IX_Dim_Geography_County_FIPS ON dw.Dim_Geography_County (county_fips);
CREATE NONCLUSTERED INDEX IX_Dim_Geography_County_StateKey ON dw.Dim_Geography_County (state_key);
GO

-- =============================================
-- DIMENSION: Organ Type
-- =============================================
-- Organ type dimension
-- Grain: One row per organ type

IF OBJECT_ID('dw.Dim_Organ', 'U') IS NOT NULL
    DROP TABLE dw.Dim_Organ;
GO

CREATE TABLE dw.Dim_Organ (
    organ_key INT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key
    organ_code VARCHAR(20) NOT NULL UNIQUE, -- Business key (standardized)
    organ_name VARCHAR(50) NOT NULL,
    organ_category VARCHAR(30) NULL, -- Solid Organ, Composite
    is_multi_organ BIT NOT NULL DEFAULT 0, -- e.g., Kidney-Pancreas
    is_living_donor_eligible BIT NOT NULL DEFAULT 0,
    is_active BIT NOT NULL DEFAULT 1,
    sort_order INT NULL,

    -- Audit
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    updated_date DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO

-- =============================================
-- DIMENSION: Donor Type
-- =============================================
-- Donor type dimension
-- Grain: One row per donor type

IF OBJECT_ID('dw.Dim_Donor_Type', 'U') IS NOT NULL
    DROP TABLE dw.Dim_Donor_Type;
GO

CREATE TABLE dw.Dim_Donor_Type (
    donor_type_key INT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key
    donor_type_code VARCHAR(20) NOT NULL UNIQUE, -- Business key
    donor_type_name VARCHAR(50) NOT NULL,
    donor_type_category VARCHAR(30) NULL, -- Deceased, Living
    is_active BIT NOT NULL DEFAULT 1,

    -- Audit
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    updated_date DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO

-- =============================================
-- DIMENSION: OPO (Organ Procurement Organization)
-- =============================================
-- OPO dimension with SCD Type 2 for historical tracking
-- Grain: One row per OPO per effective period

IF OBJECT_ID('dw.Dim_OPO', 'U') IS NOT NULL
    DROP TABLE dw.Dim_OPO;
GO

CREATE TABLE dw.Dim_OPO (
    opo_key INT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key
    opo_code VARCHAR(10) NOT NULL, -- Business key (derived)
    opo_name VARCHAR(200) NOT NULL,
    opo_state_code CHAR(2) NOT NULL,
    opo_full_name_with_state VARCHAR(200) NOT NULL, -- From source: "OPO Name (ST)"

    -- SCD Type 2 fields
    effective_date DATE NOT NULL DEFAULT GETDATE(),
    end_date DATE NULL,
    is_current BIT NOT NULL DEFAULT 1,

    -- Additional attributes
    is_active BIT NOT NULL DEFAULT 1,

    -- Audit
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    updated_date DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO

CREATE NONCLUSTERED INDEX IX_Dim_OPO_Code ON dw.Dim_OPO (opo_code);
CREATE NONCLUSTERED INDEX IX_Dim_OPO_Current ON dw.Dim_OPO (is_current) WHERE is_current = 1;
GO

-- =============================================
-- DIMENSION: Transplant Center (OTC)
-- =============================================
-- Transplant center dimension with SCD Type 2
-- Grain: One row per transplant center per effective period

IF OBJECT_ID('dw.Dim_Transplant_Center', 'U') IS NOT NULL
    DROP TABLE dw.Dim_Transplant_Center;
GO

CREATE TABLE dw.Dim_Transplant_Center (
    center_key INT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key
    center_code VARCHAR(20) NOT NULL, -- Business key (derived)
    center_name VARCHAR(200) NOT NULL,
    center_state_code CHAR(2) NOT NULL,
    center_full_name_with_state VARCHAR(200) NOT NULL, -- From source

    -- SCD Type 2 fields
    effective_date DATE NOT NULL DEFAULT GETDATE(),
    end_date DATE NULL,
    is_current BIT NOT NULL DEFAULT 1,

    -- Additional attributes
    is_active BIT NOT NULL DEFAULT 1,

    -- Audit
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    updated_date DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO

CREATE NONCLUSTERED INDEX IX_Dim_Transplant_Center_Code ON dw.Dim_Transplant_Center (center_code);
CREATE NONCLUSTERED INDEX IX_Dim_Transplant_Center_Current ON dw.Dim_Transplant_Center (is_current) WHERE is_current = 1;
GO

-- =============================================
-- DIMENSION: Demographics
-- =============================================
-- Demographic attributes dimension (Age Group, Sex, Race/Ethnicity)
-- Grain: One row per demographic combination

IF OBJECT_ID('dw.Dim_Demographics', 'U') IS NOT NULL
    DROP TABLE dw.Dim_Demographics;
GO

CREATE TABLE dw.Dim_Demographics (
    demographics_key INT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key
    age_group_code VARCHAR(20) NULL,
    age_group_name VARCHAR(50) NULL,
    age_group_sort_order INT NULL,
    sex_code VARCHAR(10) NULL,
    sex_name VARCHAR(20) NULL,
    race_ethnicity_code VARCHAR(30) NULL,
    race_ethnicity_name VARCHAR(100) NULL,

    -- Audit
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    updated_date DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO

-- =============================================
-- FACT TABLE: Organ Donation Activity
-- =============================================
-- National and state-level organ donation metrics
-- Grain: Year × State × Organ × Donor Type

IF OBJECT_ID('dw.Fact_Organ_Donation', 'U') IS NOT NULL
    DROP TABLE dw.Fact_Organ_Donation;
GO

CREATE TABLE dw.Fact_Organ_Donation (
    donation_key BIGINT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key

    -- Dimension Foreign Keys
    date_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Date(date_key),
    state_key INT NULL FOREIGN KEY REFERENCES dw.Dim_Geography_State(state_key), -- NULL for national-level
    organ_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Organ(organ_key),
    donor_type_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Donor_Type(donor_type_key),

    -- Business Keys (for lineage and audit)
    year INT NOT NULL,
    state_code CHAR(2) NULL, -- NULL for national-level
    organ_code VARCHAR(20) NOT NULL,
    donor_type_code VARCHAR(20) NOT NULL,

    -- Measures
    donors_recovered INT NULL,

    -- Metadata
    data_grain VARCHAR(50) NOT NULL, -- 'NATIONAL' or 'STATE'

    -- Audit
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),

    -- Constraints
    CONSTRAINT UQ_Fact_Organ_Donation UNIQUE (date_key, state_key, organ_key, donor_type_key)
);
GO

CREATE NONCLUSTERED INDEX IX_Fact_Organ_Donation_Date ON dw.Fact_Organ_Donation (date_key);
CREATE NONCLUSTERED INDEX IX_Fact_Organ_Donation_State ON dw.Fact_Organ_Donation (state_key);
CREATE NONCLUSTERED INDEX IX_Fact_Organ_Donation_Organ ON dw.Fact_Organ_Donation (organ_key);
GO

-- =============================================
-- FACT TABLE: Transplant Activity
-- =============================================
-- National and state-level transplant metrics
-- Grain: Year × State × Organ × Donor Type

IF OBJECT_ID('dw.Fact_Transplant', 'U') IS NOT NULL
    DROP TABLE dw.Fact_Transplant;
GO

CREATE TABLE dw.Fact_Transplant (
    transplant_key BIGINT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key

    -- Dimension Foreign Keys
    date_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Date(date_key),
    state_key INT NULL FOREIGN KEY REFERENCES dw.Dim_Geography_State(state_key), -- NULL for national-level
    organ_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Organ(organ_key),
    donor_type_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Donor_Type(donor_type_key),
    center_key INT NULL FOREIGN KEY REFERENCES dw.Dim_Transplant_Center(center_key), -- NULL if not center-specific

    -- Business Keys
    year INT NOT NULL,
    state_code CHAR(2) NULL,
    organ_code VARCHAR(20) NOT NULL,
    donor_type_code VARCHAR(20) NOT NULL,

    -- Measures
    transplant_recipients INT NULL,

    -- Metadata
    data_grain VARCHAR(50) NOT NULL, -- 'NATIONAL', 'STATE', 'CENTER'

    -- Audit
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),

    -- Constraints
    CONSTRAINT UQ_Fact_Transplant UNIQUE (date_key, state_key, organ_key, donor_type_key, center_key)
);
GO

CREATE NONCLUSTERED INDEX IX_Fact_Transplant_Date ON dw.Fact_Transplant (date_key);
CREATE NONCLUSTERED INDEX IX_Fact_Transplant_State ON dw.Fact_Transplant (state_key);
CREATE NONCLUSTERED INDEX IX_Fact_Transplant_Organ ON dw.Fact_Transplant (organ_key);
CREATE NONCLUSTERED INDEX IX_Fact_Transplant_Center ON dw.Fact_Transplant (center_key);
GO

-- =============================================
-- FACT TABLE: Waitlist Activity
-- =============================================
-- Waitlist additions and outcomes
-- Grain: Year × Organ × Center (aggregated)

IF OBJECT_ID('dw.Fact_Waitlist', 'U') IS NOT NULL
    DROP TABLE dw.Fact_Waitlist;
GO

CREATE TABLE dw.Fact_Waitlist (
    waitlist_key BIGINT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key

    -- Dimension Foreign Keys
    date_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Date(date_key),
    organ_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Organ(organ_key),
    center_key INT NULL FOREIGN KEY REFERENCES dw.Dim_Transplant_Center(center_key), -- NULL for national

    -- Business Keys
    year INT NOT NULL,
    organ_code VARCHAR(20) NOT NULL,

    -- Measures - Additions
    candidates_added INT NULL,
    registrations_added INT NULL,

    -- Measures - Removals (from OTC Removal Reasons)
    removed_transferred_to_another_center INT NULL,
    removed_received_living_donor_transplant INT NULL,
    removed_received_deceased_donor_transplant INT NULL,
    removed_died INT NULL, -- CRITICAL METRIC
    removed_received_transplant_elsewhere INT NULL,
    removed_too_sick_for_transplant INT NULL,
    removed_recovered_without_transplant INT NULL,
    removed_other_reasons INT NULL,

    -- Metadata
    data_grain VARCHAR(50) NOT NULL, -- 'NATIONAL' or 'CENTER'

    -- Audit
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),

    -- Constraints
    CONSTRAINT UQ_Fact_Waitlist UNIQUE (date_key, organ_key, center_key)
);
GO

CREATE NONCLUSTERED INDEX IX_Fact_Waitlist_Date ON dw.Fact_Waitlist (date_key);
CREATE NONCLUSTERED INDEX IX_Fact_Waitlist_Organ ON dw.Fact_Waitlist (organ_key);
CREATE NONCLUSTERED INDEX IX_Fact_Waitlist_Center ON dw.Fact_Waitlist (center_key);
GO

-- =============================================
-- FACT TABLE: OPO Performance Metrics
-- =============================================
-- OPO-specific performance metrics (POTR, etc.)
-- Grain: Year × OPO × Organ

IF OBJECT_ID('dw.Fact_OPO_Performance', 'U') IS NOT NULL
    DROP TABLE dw.Fact_OPO_Performance;
GO

CREATE TABLE dw.Fact_OPO_Performance (
    opo_performance_key BIGINT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key

    -- Dimension Foreign Keys
    date_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Date(date_key),
    opo_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_OPO(opo_key),
    organ_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Organ(organ_key),

    -- Business Keys
    year INT NOT NULL,
    opo_code VARCHAR(10) NOT NULL,
    organ_code VARCHAR(20) NOT NULL,

    -- Measures (CRITICAL HRSA METRICS)
    procured_organ_transplant_rate DECIMAL(5,2) NULL, -- Percentage

    -- Audit
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),

    -- Constraints
    CONSTRAINT UQ_Fact_OPO_Performance UNIQUE (date_key, opo_key, organ_key)
);
GO

CREATE NONCLUSTERED INDEX IX_Fact_OPO_Performance_Date ON dw.Fact_OPO_Performance (date_key);
CREATE NONCLUSTERED INDEX IX_Fact_OPO_Performance_OPO ON dw.Fact_OPO_Performance (opo_key);
CREATE NONCLUSTERED INDEX IX_Fact_OPO_Performance_Organ ON dw.Fact_OPO_Performance (organ_key);
GO

-- =============================================
-- FACT TABLE: Transplant Center Outcomes
-- =============================================
-- Center-level graft and patient survival rates (CRITICAL CMS METRICS)
-- Grain: Center × Donor Type × Organ

IF OBJECT_ID('dw.Fact_Center_Outcomes', 'U') IS NOT NULL
    DROP TABLE dw.Fact_Center_Outcomes;
GO

CREATE TABLE dw.Fact_Center_Outcomes (
    outcome_key BIGINT IDENTITY(1,1) PRIMARY KEY, -- Surrogate key

    -- Dimension Foreign Keys
    center_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Transplant_Center(center_key),
    donor_type_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Donor_Type(donor_type_key),
    organ_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Organ(organ_key),

    -- Business Keys
    center_code VARCHAR(20) NOT NULL,
    donor_type_code VARCHAR(20) NOT NULL,
    organ_code VARCHAR(20) NOT NULL,

    -- Measures (CRITICAL CMS QUALITY METRICS)
    pct_functioning_graft_30_days DECIMAL(5,2) NULL,
    pct_functioning_graft_1_year DECIMAL(5,2) NULL,
    pct_patients_alive_30_days DECIMAL(5,2) NULL,
    pct_patients_alive_1_year DECIMAL(5,2) NULL,

    -- Metadata
    data_refresh_date DATE NULL,
    data_period_start DATE NULL,
    data_period_end DATE NULL,

    -- Audit
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),

    -- Constraints
    CONSTRAINT UQ_Fact_Center_Outcomes UNIQUE (center_key, donor_type_key, organ_key)
);
GO

CREATE NONCLUSTERED INDEX IX_Fact_Center_Outcomes_Center ON dw.Fact_Center_Outcomes (center_key);
CREATE NONCLUSTERED INDEX IX_Fact_Center_Outcomes_Organ ON dw.Fact_Center_Outcomes (organ_key);
GO

-- =============================================
-- BRIDGE TABLE: OPO Service Area
-- =============================================
-- Many-to-many relationship between OPOs and counties
-- Grain: OPO × County

IF OBJECT_ID('dw.Bridge_OPO_Service_Area', 'U') IS NOT NULL
    DROP TABLE dw.Bridge_OPO_Service_Area;
GO

CREATE TABLE dw.Bridge_OPO_Service_Area (
    bridge_key INT IDENTITY(1,1) PRIMARY KEY,
    opo_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_OPO(opo_key),
    county_key INT NOT NULL FOREIGN KEY REFERENCES dw.Dim_Geography_County(county_key),
    has_overlap BIT NOT NULL DEFAULT 0, -- Service area overlap with another OPO
    overlapping_opo_names VARCHAR(500) NULL,

    -- Audit
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    updated_date DATETIME2 NOT NULL DEFAULT GETDATE(),

    CONSTRAINT UQ_Bridge_OPO_Service_Area UNIQUE (opo_key, county_key)
);
GO

CREATE NONCLUSTERED INDEX IX_Bridge_OPO_Service_Area_OPO ON dw.Bridge_OPO_Service_Area (opo_key);
CREATE NONCLUSTERED INDEX IX_Bridge_OPO_Service_Area_County ON dw.Bridge_OPO_Service_Area (county_key);
GO

-- =============================================
-- SUMMARY
-- =============================================
-- Star schema warehouse created with:
-- - 7 Dimension tables (Date, State, County, Organ, Donor Type, OPO, Transplant Center)
-- - 5 Fact tables (Donation, Transplant, Waitlist, OPO Performance, Center Outcomes)
-- - 1 Bridge table (OPO Service Area)
-- - Proper indexing for SSRS and Power BI performance
-- - Surrogate keys for dimensions, preserved business keys
-- - SCD Type 2 for OPO and Transplant Center dimensions
-- - Audit columns for data lineage
-- =============================================

PRINT 'Warehouse table DDL execution complete.';
PRINT 'Dimension tables created: 7';
PRINT 'Fact tables created: 5';
PRINT 'Bridge tables created: 1';
GO

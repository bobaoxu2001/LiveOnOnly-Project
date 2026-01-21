-- =============================================
-- STAGING TABLE DDL FOR LIVEONNY OPO ANALYTICS
-- =============================================
-- Purpose: Define staging tables for HRSA Organ Donation and Transplantation data
-- Author: Allen Xu
-- Date: 2026-01-21
-- Target Platform: SQL Server (T-SQL compatible)
--
-- Design Principles:
-- 1. Mirror source data structure with minimal transformation
-- 2. Add audit columns (source_file, load_timestamp, record_hash)
-- 3. Preserve original field names for lineage
-- 4. Handle "." as NULL during load
-- 5. Use appropriate data types for SQL Server SSIS import
-- =============================================

USE LiveOnNY_OPO_Analytics;
GO

-- Create staging schema if not exists
IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'stg')
BEGIN
    EXEC('CREATE SCHEMA stg');
END
GO

-- =============================================
-- 1. STAGING TABLE: Overview - National
-- =============================================
-- Grain: Year × Organ
-- Business Purpose: National-level organ donation and transplant activity

IF OBJECT_ID('stg.Overview_National', 'U') IS NOT NULL
    DROP TABLE stg.Overview_National;
GO

CREATE TABLE stg.Overview_National (
    -- Business Keys
    Year INT NOT NULL,
    Organ VARCHAR(50) NOT NULL,

    -- Measures
    Deceased_Organ_Donors_Recovered INT NULL,
    Living_Organ_Donors_Recovered INT NULL,
    Candidates_Added INT NULL,
    Registrations_Added INT NULL,
    Deceased_Donor_Transplant_Recipients INT NULL,
    Living_Donor_Transplant_Recipients INT NULL,

    -- Source Metadata
    Last_Refresh_Date DATE NULL,
    Date_Range_Start DATE NULL,
    Date_Range_End DATE NULL,

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL, -- MD5 hash for change detection

    -- Primary Key
    CONSTRAINT PK_Stg_Overview_National PRIMARY KEY CLUSTERED (Year, Organ)
);
GO

-- Create index for common queries
CREATE NONCLUSTERED INDEX IX_Stg_Overview_National_LoadTimestamp
    ON stg.Overview_National (load_timestamp DESC);
GO

-- =============================================
-- 2. STAGING TABLE: Overview - State
-- =============================================
-- Grain: Year × State × Organ × Statistics Type
-- Business Purpose: State-level transplant activity

IF OBJECT_ID('stg.Overview_State', 'U') IS NOT NULL
    DROP TABLE stg.Overview_State;
GO

CREATE TABLE stg.Overview_State (
    -- Business Keys
    Year INT NOT NULL,
    State_Of_Residence_Code CHAR(2) NOT NULL,
    Organ VARCHAR(50) NOT NULL,
    Statistics_Type VARCHAR(100) NOT NULL,

    -- Descriptive Fields
    State_Of_Residence_Name VARCHAR(50) NULL,

    -- Measures
    Counts INT NULL, -- May be NULL due to suppression

    -- Source Metadata
    Last_Refresh_Date DATE NULL,
    Date_Range_Start DATE NULL,
    Date_Range_End DATE NULL,

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_Overview_State PRIMARY KEY CLUSTERED (Year, State_Of_Residence_Code, Organ, Statistics_Type)
);
GO

CREATE NONCLUSTERED INDEX IX_Stg_Overview_State_Year_State
    ON stg.Overview_State (Year, State_Of_Residence_Code);
GO

-- =============================================
-- 3. STAGING TABLE: Donor Demographics
-- =============================================
-- Grain: Category × Donor Type × Level
-- Business Purpose: Demographic breakdown of donors

IF OBJECT_ID('stg.Donor_Demographics', 'U') IS NOT NULL
    DROP TABLE stg.Donor_Demographics;
GO

CREATE TABLE stg.Donor_Demographics (
    -- Business Keys
    Category VARCHAR(50) NOT NULL, -- Age, Race/Ethnicity, Sex
    Donor_Type_Filter VARCHAR(20) NOT NULL, -- Deceased, Living
    Level VARCHAR(100) NOT NULL, -- Specific demographic value

    -- Measures
    Donor_Count INT NOT NULL,

    -- Source Metadata
    Last_Refresh_Date DATE NULL,
    Date_Range_Start DATE NULL,
    Date_Range_End DATE NULL,

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_Donor_Demographics PRIMARY KEY CLUSTERED (Category, Donor_Type_Filter, Level)
);
GO

-- =============================================
-- 4. STAGING TABLE: OPO - POTR (Procured Organ Transplant Rate)
-- =============================================
-- Grain: Year × OPO × Organ
-- Business Purpose: OPO performance metric (CRITICAL HRSA METRIC)

IF OBJECT_ID('stg.OPO_POTR', 'U') IS NOT NULL
    DROP TABLE stg.OPO_POTR;
GO

CREATE TABLE stg.OPO_POTR (
    -- Business Keys
    Year INT NOT NULL,
    OPO_Name_State VARCHAR(200) NOT NULL, -- Format: "OPO Name (ST)"
    Organ VARCHAR(50) NOT NULL,

    -- Measures
    Procured_Organ_Transplant_Rate DECIMAL(5,2) NULL, -- Percentage

    -- Source Metadata
    Last_Refresh_Date DATE NULL,
    Date_Range_Start DATE NULL,
    Date_Range_End DATE NULL,

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_OPO_POTR PRIMARY KEY CLUSTERED (Year, OPO_Name_State, Organ)
);
GO

CREATE NONCLUSTERED INDEX IX_Stg_OPO_POTR_OPO_Name
    ON stg.OPO_POTR (OPO_Name_State);
GO

-- =============================================
-- 5. STAGING TABLE: OPO Service Area by County
-- =============================================
-- Grain: OPO × County FIPS
-- Business Purpose: Geographic coverage and overlaps

IF OBJECT_ID('stg.OPO_Service_Area_County', 'U') IS NOT NULL
    DROP TABLE stg.OPO_Service_Area_County;
GO

CREATE TABLE stg.OPO_Service_Area_County (
    -- Business Keys
    OPO_Name_State VARCHAR(200) NOT NULL,
    County_FIPS CHAR(5) NOT NULL, -- 5-digit FIPS code

    -- Descriptive Fields
    FIPS_State_Name VARCHAR(50) NULL,
    FIPS_County_Name VARCHAR(100) NULL,
    Service_Area_Overlap_With VARCHAR(500) NULL, -- Other OPOs

    -- Source Metadata
    Last_Refresh_Date DATE NULL,
    Date_Range_Start DATE NULL,
    Date_Range_End DATE NULL,

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_OPO_Service_Area_County PRIMARY KEY CLUSTERED (OPO_Name_State, County_FIPS)
);
GO

CREATE NONCLUSTERED INDEX IX_Stg_OPO_Service_Area_County_FIPS
    ON stg.OPO_Service_Area_County (County_FIPS);
GO

-- =============================================
-- 6. STAGING TABLE: Waitlist - Candidate Registration
-- =============================================
-- Grain: Candidate/Registration × Year × Organ
-- Business Purpose: Waitlist additions with demographics

IF OBJECT_ID('stg.Waitlist_Candidate_Registration', 'U') IS NOT NULL
    DROP TABLE stg.Waitlist_Candidate_Registration;
GO

CREATE TABLE stg.Waitlist_Candidate_Registration (
    -- Business Keys
    Candidate_Registration_Type VARCHAR(20) NOT NULL, -- Candidate or Registration
    Year_Of_Addition INT NOT NULL,
    Organ_Type VARCHAR(50) NOT NULL,

    -- Aggregate Measures
    Total INT NOT NULL,

    -- Demographics - Sex
    Sex_Female INT NULL,
    Sex_Male INT NULL,

    -- Demographics - Race/Ethnicity
    Race_White_Non_Hispanic INT NULL,
    Race_Black_Non_Hispanic INT NULL,
    Race_Asian_Non_Hispanic INT NULL,
    Race_Hispanic_Latino INT NULL,

    -- Demographics - Age Groups
    Age_Pediatric INT NULL,
    Age_18_30 INT NULL,
    Age_31_40 INT NULL,
    Age_41_50 INT NULL,
    Age_51_60 INT NULL,
    Age_61_Plus INT NULL,

    -- Additional fields (27 columns total in source)
    -- Note: Add remaining columns as needed

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_Waitlist_Candidate_Registration PRIMARY KEY CLUSTERED (Candidate_Registration_Type, Year_Of_Addition, Organ_Type)
);
GO

-- =============================================
-- 7. STAGING TABLE: Waitlist - OTC Transplant Rate
-- =============================================
-- Grain: Transplant Center × Organ
-- Business Purpose: Time-to-transplant metrics

IF OBJECT_ID('stg.Waitlist_OTC_Transplant_Rate', 'U') IS NOT NULL
    DROP TABLE stg.Waitlist_OTC_Transplant_Rate;
GO

CREATE TABLE stg.Waitlist_OTC_Transplant_Rate (
    -- Business Keys
    Transplant_Center_State VARCHAR(200) NOT NULL,
    Organ_Type VARCHAR(50) NOT NULL,

    -- Measures (Percentages)
    Pct_Deceased_Donor_Transplant_30_Days DECIMAL(5,2) NULL,
    Pct_Deceased_Donor_Transplant_1_Year DECIMAL(5,2) NULL,
    Pct_Deceased_Donor_Transplant_2_Years DECIMAL(5,2) NULL,
    Pct_Deceased_Donor_Transplant_3_Years DECIMAL(5,2) NULL,

    -- Source Metadata
    Last_Refresh_Date DATE NULL,
    Date_Range_Start DATE NULL,
    Date_Range_End DATE NULL,

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_Waitlist_OTC_Transplant_Rate PRIMARY KEY CLUSTERED (Transplant_Center_State, Organ_Type)
);
GO

-- =============================================
-- 8. STAGING TABLE: Waitlist - OTC Removal Reasons
-- =============================================
-- Grain: Transplant Center × Organ
-- Business Purpose: Waitlist outcome tracking (CRITICAL QUALITY METRIC)

IF OBJECT_ID('stg.Waitlist_OTC_Removal_Reasons', 'U') IS NOT NULL
    DROP TABLE stg.Waitlist_OTC_Removal_Reasons;
GO

CREATE TABLE stg.Waitlist_OTC_Removal_Reasons (
    -- Business Keys
    Transplant_Center_State VARCHAR(200) NOT NULL,
    Organ_Type VARCHAR(50) NOT NULL,

    -- Removal Reason Counts
    Transferred_To_Another_Center INT NULL,
    Received_Living_Donor_Transplant INT NULL,
    Received_Deceased_Donor_Transplant INT NULL,
    Died INT NULL, -- CRITICAL METRIC
    Received_Transplant_Elsewhere INT NULL,
    Too_Sick_For_Transplant INT NULL,
    Recovered_Without_Transplant INT NULL,
    Other_Reasons INT NULL,

    -- Additional fields (13 columns total in source)

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_Waitlist_OTC_Removal_Reasons PRIMARY KEY CLUSTERED (Transplant_Center_State, Organ_Type)
);
GO

-- =============================================
-- 9. STAGING TABLE: Recipient Demographics
-- =============================================
-- Grain: Transplant Year × Donor Type × Organ
-- Business Purpose: Transplant recipient demographic tracking

IF OBJECT_ID('stg.Recipient_Demographics', 'U') IS NOT NULL
    DROP TABLE stg.Recipient_Demographics;
GO

CREATE TABLE stg.Recipient_Demographics (
    -- Business Keys
    Transplant_Year INT NOT NULL,
    Donor_Type VARCHAR(20) NOT NULL, -- Deceased, Living
    Organ_Transplanted VARCHAR(50) NOT NULL,

    -- Aggregate Measures
    Total_Distinct_Recipients INT NOT NULL,

    -- Demographics - Sex
    Male_Distinct_Recipients INT NULL,
    Female_Distinct_Recipients INT NULL,

    -- Demographics - Age Groups
    Recipients_Age_Not_Reported INT NULL,
    Pediatric_Distinct_Recipients INT NULL,
    Age_18_30_Distinct_Recipients INT NULL,
    Age_31_40_Distinct_Recipients INT NULL,
    Age_41_50_Distinct_Recipients INT NULL,
    Age_51_60_Distinct_Recipients INT NULL,
    Age_61_Plus_Distinct_Recipients INT NULL,

    -- Demographics - Race/Ethnicity (add as needed)
    -- 28 columns total in source

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_Recipient_Demographics PRIMARY KEY CLUSTERED (Transplant_Year, Donor_Type, Organ_Transplanted)
);
GO

-- =============================================
-- 10. STAGING TABLE: OTC Transplants by Demographics
-- =============================================
-- Grain: Center × Donor Type × Organ
-- Business Purpose: Center-level demographic breakdowns

IF OBJECT_ID('stg.OTC_Transplants_Demographics', 'U') IS NOT NULL
    DROP TABLE stg.OTC_Transplants_Demographics;
GO

CREATE TABLE stg.OTC_Transplants_Demographics (
    -- Business Keys
    OTC_Name_State VARCHAR(200) NOT NULL,
    Donor_Type VARCHAR(20) NOT NULL,
    Organ_Transplanted VARCHAR(50) NOT NULL,

    -- Aggregate Measures
    Total_Transplants INT NOT NULL,

    -- Demographics - Sex
    Transplants_Male_Recipients INT NULL,
    Transplants_Female_Recipients INT NULL,

    -- Demographics - Age Groups
    Pediatric_Transplants INT NULL,
    Transplants_Recipients_Age_18_30 INT NULL,
    Transplants_Recipients_Age_31_40 INT NULL,
    Transplants_Recipients_Age_41_50 INT NULL,
    Transplants_Recipients_Age_51_60 INT NULL,
    Transplants_Recipients_Age_61_Plus INT NULL,

    -- Demographics - Race/Ethnicity (28 columns total in source)

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_OTC_Transplants_Demographics PRIMARY KEY CLUSTERED (OTC_Name_State, Donor_Type, Organ_Transplanted)
);
GO

-- =============================================
-- 11. STAGING TABLE: OTC Outcome Measures
-- =============================================
-- Grain: Center × Type × Organ
-- Business Purpose: Patient and graft survival rates (CRITICAL QUALITY METRICS)

IF OBJECT_ID('stg.OTC_Outcome_Measures', 'U') IS NOT NULL
    DROP TABLE stg.OTC_Outcome_Measures;
GO

CREATE TABLE stg.OTC_Outcome_Measures (
    -- Business Keys
    OTC_Name_State VARCHAR(200) NOT NULL,
    Type VARCHAR(20) NOT NULL, -- Deceased, Living
    Organ_Transplanted VARCHAR(50) NOT NULL,

    -- Outcome Measures (CRITICAL METRICS)
    Pct_Functioning_Graft_30_Days DECIMAL(5,2) NULL,
    Pct_Functioning_Graft_1_Year DECIMAL(5,2) NULL,
    Pct_Patients_Alive_30_Days DECIMAL(5,2) NULL,
    Pct_Patients_Alive_1_Year DECIMAL(5,2) NULL,

    -- Source Metadata
    Last_Refresh_Date DATE NULL,
    Date_Range_Start DATE NULL,
    Date_Range_End DATE NULL,

    -- Audit Columns
    source_system VARCHAR(50) NOT NULL DEFAULT 'HRSA',
    source_file VARCHAR(255) NOT NULL,
    load_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    record_hash VARBINARY(32) NULL,

    -- Primary Key
    CONSTRAINT PK_Stg_OTC_Outcome_Measures PRIMARY KEY CLUSTERED (OTC_Name_State, Type, Organ_Transplanted)
);
GO

-- =============================================
-- AUDIT TABLE: Load History
-- =============================================
-- Track ETL execution history

IF OBJECT_ID('stg.Load_History', 'U') IS NOT NULL
    DROP TABLE stg.Load_History;
GO

CREATE TABLE stg.Load_History (
    load_id INT IDENTITY(1,1) PRIMARY KEY,
    table_name VARCHAR(100) NOT NULL,
    source_file VARCHAR(255) NOT NULL,
    load_start_timestamp DATETIME2 NOT NULL,
    load_end_timestamp DATETIME2 NULL,
    rows_read INT NULL,
    rows_inserted INT NULL,
    rows_updated INT NULL,
    rows_rejected INT NULL,
    load_status VARCHAR(20) NOT NULL, -- SUCCESS, FAILED, IN_PROGRESS
    error_message VARCHAR(MAX) NULL,
    executed_by VARCHAR(100) NOT NULL DEFAULT SUSER_SNAME()
);
GO

CREATE NONCLUSTERED INDEX IX_Stg_Load_History_TableName_Timestamp
    ON stg.Load_History (table_name, load_start_timestamp DESC);
GO

-- =============================================
-- REFERENCE TABLE: Data Quality Rules
-- =============================================
-- Define validation rules for data quality checks

IF OBJECT_ID('stg.Data_Quality_Rules', 'U') IS NOT NULL
    DROP TABLE stg.Data_Quality_Rules;
GO

CREATE TABLE stg.Data_Quality_Rules (
    rule_id INT IDENTITY(1,1) PRIMARY KEY,
    rule_name VARCHAR(100) NOT NULL,
    rule_description VARCHAR(500) NOT NULL,
    table_name VARCHAR(100) NOT NULL,
    column_name VARCHAR(100) NULL,
    rule_type VARCHAR(50) NOT NULL, -- NULL_CHECK, RANGE_CHECK, FORMAT_CHECK, REFERENTIAL_INTEGRITY
    rule_sql VARCHAR(MAX) NOT NULL, -- SQL statement to check rule
    severity VARCHAR(20) NOT NULL, -- CRITICAL, WARNING, INFO
    is_active BIT NOT NULL DEFAULT 1,
    created_date DATETIME2 NOT NULL DEFAULT GETDATE(),
    created_by VARCHAR(100) NOT NULL DEFAULT SUSER_SNAME()
);
GO

-- =============================================
-- AUDIT TABLE: Data Quality Exceptions
-- =============================================
-- Log records that fail validation rules

IF OBJECT_ID('stg.Data_Quality_Exceptions', 'U') IS NOT NULL
    DROP TABLE stg.Data_Quality_Exceptions;
GO

CREATE TABLE stg.Data_Quality_Exceptions (
    exception_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    rule_id INT NOT NULL FOREIGN KEY REFERENCES stg.Data_Quality_Rules(rule_id),
    table_name VARCHAR(100) NOT NULL,
    primary_key_values VARCHAR(500) NOT NULL, -- Concatenated PK values
    exception_timestamp DATETIME2 NOT NULL DEFAULT GETDATE(),
    exception_detail VARCHAR(MAX) NULL,
    resolution_status VARCHAR(20) NOT NULL DEFAULT 'OPEN', -- OPEN, RESOLVED, IGNORED
    resolved_by VARCHAR(100) NULL,
    resolved_date DATETIME2 NULL,
    resolution_notes VARCHAR(MAX) NULL
);
GO

CREATE NONCLUSTERED INDEX IX_Stg_DQ_Exceptions_RuleID_Status
    ON stg.Data_Quality_Exceptions (rule_id, resolution_status);
GO

-- =============================================
-- SUMMARY
-- =============================================
-- 11 staging tables created mirroring HRSA data structure
-- Audit tables for load history and data quality tracking
-- Indexes for common query patterns
-- Preserved original field names for lineage
-- Added audit columns (source_file, load_timestamp, record_hash)
-- T-SQL compatible for SSIS integration
-- =============================================

PRINT 'Staging table DDL execution complete.';
PRINT 'Total staging tables created: 11';
PRINT 'Audit tables created: Load_History, Data_Quality_Rules, Data_Quality_Exceptions';
GO

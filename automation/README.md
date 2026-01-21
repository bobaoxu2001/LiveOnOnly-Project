# Automation & AI Tools
## Power Automate, ChatGPT, and Workflow Automation

**Author:** Allen Xu  
**Purpose:** Automate repetitive tasks and leverage AI for productivity

---

## Philosophy

Automation should:
- Reduce manual work on repetitive tasks
- Catch errors before they reach stakeholders
- Free up time for actual analysis
- Not replace human judgment on important decisions

---

## Power Automate Flows

### Flow 1: Daily ETL Notification
**Trigger:** SQL Server Agent job completion  
**Action:** Send Teams/email notification with status

```json
{
  "flowName": "ETL_Completion_Notification",
  "trigger": {
    "type": "SqlServerJobCompletion",
    "jobName": "LiveOnNY_Daily_ETL"
  },
  "actions": [
    {
      "type": "ExecuteSQL",
      "query": "SELECT TOP 1 load_status, rows_inserted, error_message FROM stg.Load_History ORDER BY load_id DESC"
    },
    {
      "type": "Condition",
      "expression": "@equals(outputs('ExecuteSQL')?['load_status'], 'SUCCESS')",
      "ifTrue": {
        "type": "SendEmail",
        "to": "data-team@liveonny.org",
        "subject": "✅ ETL Success - @{utcNow('yyyy-MM-dd')}",
        "body": "Daily ETL completed. Rows loaded: @{outputs('ExecuteSQL')?['rows_inserted']}"
      },
      "ifFalse": {
        "type": "SendEmail",
        "to": "data-team@liveonny.org; oncall@liveonny.org",
        "subject": "❌ ETL FAILED - Immediate Attention Required",
        "body": "Error: @{outputs('ExecuteSQL')?['error_message']}",
        "importance": "High"
      }
    }
  ]
}
```

### Flow 2: Weekly POTR Alert
**Trigger:** Scheduled (Monday 8 AM)  
**Action:** Check for OPOs below threshold, send alert if any

```json
{
  "flowName": "Weekly_POTR_Alert",
  "trigger": {
    "type": "Recurrence",
    "schedule": "0 8 * * MON"
  },
  "actions": [
    {
      "type": "ExecuteSQL",
      "query": "SELECT OPO_Name_State, Organ, Procured_Organ_Transplant_Rate FROM stg.OPO_POTR WHERE Year = YEAR(GETDATE()) AND Procured_Organ_Transplant_Rate < 75"
    },
    {
      "type": "Condition",
      "expression": "@greater(length(outputs('ExecuteSQL')), 0)",
      "ifTrue": {
        "type": "SendEmail",
        "to": "compliance@liveonny.org",
        "subject": "⚠️ POTR Alert: @{length(outputs('ExecuteSQL'))} OPOs Below Threshold",
        "body": "The following OPOs have POTR below 75%:\n\n@{outputs('ExecuteSQL')}"
      }
    }
  ]
}
```

### Flow 3: Report Distribution
**Trigger:** Monthly (5th at 6 AM)  
**Action:** Generate SSRS report, email to stakeholders

```json
{
  "flowName": "Monthly_POTR_Report_Distribution",
  "trigger": {
    "type": "Recurrence",
    "schedule": "0 6 5 * *"
  },
  "actions": [
    {
      "type": "SSRS_RenderReport",
      "reportPath": "/LiveOnNY/RPT_POTR_Monthly",
      "parameters": {"Year": "@{int(formatDateTime(utcNow(), 'yyyy'))}"},
      "format": "PDF"
    },
    {
      "type": "SendEmail",
      "to": "leadership@liveonny.org; compliance@liveonny.org",
      "subject": "Monthly POTR Report - @{formatDateTime(utcNow(), 'MMMM yyyy')}",
      "attachments": ["@{outputs('SSRS_RenderReport')}"]
    }
  ]
}
```

### Flow 4: Data Quality Exception Triage
**Trigger:** New row in stg.Data_Quality_Exceptions (via SQL trigger)  
**Action:** Create task in Planner/Jira for data steward

```json
{
  "flowName": "DQ_Exception_Triage",
  "trigger": {
    "type": "SqlTrigger",
    "table": "stg.Data_Quality_Exceptions",
    "operation": "Insert"
  },
  "actions": [
    {
      "type": "GetRule",
      "query": "SELECT rule_name, severity FROM stg.Data_Quality_Rules WHERE rule_id = @{triggerBody()?['rule_id']}"
    },
    {
      "type": "Condition",
      "expression": "@equals(outputs('GetRule')?['severity'], 'CRITICAL')",
      "ifTrue": {
        "type": "CreatePlannerTask",
        "planId": "DATA_QUALITY_PLAN_ID",
        "title": "🔴 CRITICAL DQ Issue: @{outputs('GetRule')?['rule_name']}",
        "assignedTo": "data-steward@liveonny.org",
        "dueDate": "@{addDays(utcNow(), 1)}"
      }
    }
  ]
}
```

---

## ChatGPT / AI Integration

### Use Cases

| Task | How AI Helps | Example |
|------|-------------|---------|
| SQL Query Writing | Draft complex queries from natural language | "Show me YoY growth by organ type" |
| Documentation | Generate data dictionary descriptions | Describe each column's business meaning |
| Code Review | Catch errors in SQL/SSIS logic | Review validation stored procedure |
| Anomaly Explanation | Explain why a metric changed | "Why did kidney POTR drop 5%?" |
| Report Summarization | Summarize key findings | Executive bullet points from raw data |

### Prompt Templates

**SQL Query Generation:**
```
Context: I have a table stg.OPO_POTR with columns: Year, OPO_Name_State, Organ, Procured_Organ_Transplant_Rate

Task: Write a SQL query to find the top 5 OPOs by kidney POTR in 2024, including their rank and whether they're above/below the 75% threshold.

Requirements:
- Use window functions for ranking
- Include a status column (Above/Below Threshold)
- Order by POTR descending
```

**Data Quality Rule Generation:**
```
Context: We're loading organ donation data from HRSA. The table stg.Overview_National has columns: Year, Organ, Deceased_Organ_Donors_Recovered, Living_Organ_Donors_Recovered, etc.

Task: Generate 5 data quality rules that would catch common data issues:
1. NULL checks on required fields
2. Range checks on numeric fields
3. Business logic validation
4. Referential integrity
5. Duplicate detection

Output as SQL INSERT statements for stg.Data_Quality_Rules table.
```

**Anomaly Investigation:**
```
Context: Our monthly POTR report shows LiveOnNY's kidney POTR dropped from 89% to 82% between Q3 and Q4 2024.

Data available:
- Monthly donor counts
- Transplant counts
- Organ offer acceptance rates

Task: Generate a SQL query to investigate potential causes:
1. Did donor volume change?
2. Did transplant volume change?
3. Is this part of a broader trend?
```

### Responsible AI Use

✅ **Good uses:**
- Drafting SQL that gets reviewed before execution
- Generating documentation templates
- Brainstorming validation rules
- Explaining complex queries

❌ **Bad uses:**
- Running AI-generated SQL directly on production
- Letting AI make compliance decisions
- Sharing PHI with external AI services
- Replacing human judgment on audit responses

---

## Automation Scripts

### Python: Automated Data Quality Report

```python
# automation/daily_dq_report.py
# Author: Allen Xu
# Runs daily, sends DQ summary to Slack/Teams

import pyodbc
import requests
from datetime import datetime

def get_dq_summary():
    conn = pyodbc.connect('DRIVER={SQL Server};SERVER=localhost;DATABASE=LiveOnNY_OPO_Analytics;Trusted_Connection=yes')
    cursor = conn.cursor()
    
    cursor.execute("""
        SELECT 
            r.severity,
            COUNT(e.exception_id) as exception_count
        FROM stg.Data_Quality_Rules r
        LEFT JOIN stg.Data_Quality_Exceptions e 
            ON r.rule_id = e.rule_id 
            AND CAST(e.exception_timestamp AS DATE) = CAST(GETDATE() AS DATE)
        GROUP BY r.severity
    """)
    
    results = cursor.fetchall()
    return {row[0]: row[1] for row in results}

def send_slack_notification(summary):
    webhook_url = os.environ.get('SLACK_WEBHOOK_URL')
    
    critical = summary.get('CRITICAL', 0)
    warning = summary.get('WARNING', 0)
    
    emoji = "✅" if critical == 0 else "🔴"
    
    message = {
        "text": f"{emoji} Daily Data Quality Report - {datetime.now().strftime('%Y-%m-%d')}",
        "blocks": [
            {
                "type": "section",
                "text": {
                    "type": "mrkdwn",
                    "text": f"*Critical Issues:* {critical}\n*Warnings:* {warning}"
                }
            }
        ]
    }
    
    requests.post(webhook_url, json=message)

if __name__ == "__main__":
    summary = get_dq_summary()
    send_slack_notification(summary)
```

### PowerShell: SSIS Package Execution

```powershell
# automation/run_etl.ps1
# Author: Allen Xu
# Execute SSIS package with logging

param(
    [string]$PackagePath = "C:\SSIS\LiveOnNY_ETL\Master_Control.dtsx",
    [string]$LogPath = "C:\Logs\ETL"
)

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logFile = "$LogPath\etl_$timestamp.log"

Write-Output "Starting ETL at $(Get-Date)" | Tee-Object -FilePath $logFile

try {
    $result = & dtexec /FILE $PackagePath /REPORTING EWCDI 2>&1
    
    if ($LASTEXITCODE -eq 0) {
        Write-Output "ETL completed successfully" | Tee-Object -FilePath $logFile -Append
        # Send success notification
    } else {
        Write-Output "ETL failed with exit code: $LASTEXITCODE" | Tee-Object -FilePath $logFile -Append
        Write-Output $result | Tee-Object -FilePath $logFile -Append
        # Send failure alert
    }
} catch {
    Write-Output "ETL execution error: $_" | Tee-Object -FilePath $logFile -Append
    throw
}
```

---

## Integration Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    AUTOMATION LAYER                             │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│   ┌─────────────┐    ┌─────────────┐    ┌─────────────┐        │
│   │   Power     │    │   Python    │    │  SQL Server │        │
│   │  Automate   │    │   Scripts   │    │    Agent    │        │
│   └──────┬──────┘    └──────┬──────┘    └──────┬──────┘        │
│          │                  │                  │                │
│          └──────────────────┼──────────────────┘                │
│                             │                                   │
│                    ┌────────┴────────┐                          │
│                    │    Triggers     │                          │
│                    │  - Schedule     │                          │
│                    │  - Event        │                          │
│                    │  - Data Change  │                          │
│                    └────────┬────────┘                          │
│                             │                                   │
│                    ┌────────┴────────┐                          │
│                    │    Actions      │                          │
│                    │  - Run ETL      │                          │
│                    │  - Send Alert   │                          │
│                    │  - Generate Rpt │                          │
│                    │  - Create Task  │                          │
│                    └─────────────────┘                          │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘
```


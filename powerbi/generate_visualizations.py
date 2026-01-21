"""
Power BI Dashboard Visualizations Generator
Author: Allen Xu

This script generates static visualizations from HRSA data
to demonstrate data visualization capabilities.

Output: HTML dashboard
"""

import pandas as pd
import os
from pathlib import Path

# Set paths
PROJECT_ROOT = Path(__file__).parent.parent
DATA_DIR = PROJECT_ROOT / "data" / "raw"
OUTPUT_DIR = PROJECT_ROOT / "powerbi" / "output"

# Create output directory
OUTPUT_DIR.mkdir(exist_ok=True)

print("=" * 60)
print("LiveOnNY OPO Analytics - Dashboard Generator")
print("=" * 60)

# Load data
print("\nLoading HRSA data...")

# National Overview
df_national = pd.read_csv(DATA_DIR / "Organ_Donation_and_Transplantation_Data_Overview_-_National.csv")
print(f"  National Overview: {len(df_national)} rows")
print(f"  Columns: {list(df_national.columns)}")

# OPO POTR (critical metric)
df_potr = pd.read_csv(DATA_DIR / "Organ_Donation_and_Transplantation_Data_OPO_-_POTR.csv")
print(f"  OPO POTR: {len(df_potr)} rows")

# Clean data - fix column names and values
def clean_numeric_column(series):
    """Clean numeric columns - remove whitespace, %, convert . to NaN"""
    return pd.to_numeric(
        series.astype(str).str.strip().str.replace('%', '').str.replace('.', '', regex=False).replace('', pd.NA),
        errors='coerce'
    )

# Clean national data
df_national['donors'] = clean_numeric_column(df_national['Number of deceased organ donors recovered'])
df_national['living_donors'] = clean_numeric_column(df_national['Number of living organ donors recovered'])
df_national['transplants_deceased'] = clean_numeric_column(df_national['Number of deceased donor organ transplant recipients'])
df_national['transplants_living'] = clean_numeric_column(df_national['Number of living donor organ transplant recipients'])

# Clean POTR data - handle percentage format
df_potr['POTR'] = df_potr['Procured Organ Transplant Rate'].astype(str).str.strip().str.replace('%', '')
df_potr['POTR'] = pd.to_numeric(df_potr['POTR'], errors='coerce')
df_potr['OPO'] = df_potr['OPO Name (State)']

print("\nData cleaned. Generating visualizations...")

# ============================================
# Generate HTML Dashboard
# ============================================

html_content = """
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>LiveOnNY OPO Analytics Dashboard</title>
    <script src="https://cdn.plot.ly/plotly-2.27.0.min.js"></script>
    <style>
        * {
            margin: 0;
            padding: 0;
            box-sizing: border-box;
        }
        body {
            font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
            background: linear-gradient(135deg, #1a1a2e 0%, #16213e 100%);
            color: #eee;
            min-height: 100vh;
            padding: 20px;
        }
        .header {
            text-align: center;
            padding: 20px;
            margin-bottom: 20px;
        }
        .header h1 {
            font-size: 2.2em;
            color: #4fc3f7;
            margin-bottom: 5px;
        }
        .header p {
            color: #90a4ae;
            font-size: 0.95em;
        }
        .kpi-row {
            display: grid;
            grid-template-columns: repeat(4, 1fr);
            gap: 15px;
            margin-bottom: 20px;
        }
        .kpi-card {
            background: linear-gradient(145deg, #1e3a5f, #0d2137);
            border-radius: 12px;
            padding: 20px;
            text-align: center;
            border: 1px solid #2a4a6a;
            box-shadow: 0 4px 15px rgba(0,0,0,0.3);
        }
        .kpi-card h3 {
            font-size: 0.85em;
            color: #90a4ae;
            margin-bottom: 10px;
            text-transform: uppercase;
            letter-spacing: 1px;
        }
        .kpi-card .value {
            font-size: 2.2em;
            font-weight: bold;
            color: #4fc3f7;
        }
        .kpi-card .change {
            font-size: 0.9em;
            margin-top: 5px;
        }
        .kpi-card .change.positive { color: #66bb6a; }
        .kpi-card .change.negative { color: #ef5350; }
        .kpi-card .change.warning { color: #ffa726; }
        .dashboard-grid {
            display: grid;
            grid-template-columns: 2fr 1fr;
            gap: 20px;
            margin-bottom: 20px;
        }
        .chart-container {
            background: linear-gradient(145deg, #1e3a5f, #0d2137);
            border-radius: 12px;
            padding: 20px;
            border: 1px solid #2a4a6a;
            box-shadow: 0 4px 15px rgba(0,0,0,0.3);
        }
        .chart-container h3 {
            color: #4fc3f7;
            margin-bottom: 15px;
            font-size: 1.1em;
            border-bottom: 1px solid #2a4a6a;
            padding-bottom: 10px;
        }
        .full-width {
            grid-column: 1 / -1;
        }
        .table-container {
            overflow-x: auto;
        }
        table {
            width: 100%;
            border-collapse: collapse;
            font-size: 0.9em;
        }
        th, td {
            padding: 12px 15px;
            text-align: left;
            border-bottom: 1px solid #2a4a6a;
        }
        th {
            background: #0d2137;
            color: #4fc3f7;
            font-weight: 600;
            text-transform: uppercase;
            font-size: 0.8em;
            letter-spacing: 0.5px;
        }
        tr:hover {
            background: rgba(79, 195, 247, 0.1);
        }
        .status-badge {
            padding: 4px 10px;
            border-radius: 20px;
            font-size: 0.8em;
            font-weight: 600;
        }
        .status-exceeds { background: #1b5e20; color: #a5d6a7; }
        .status-meets { background: #e65100; color: #ffcc80; }
        .status-below { background: #b71c1c; color: #ef9a9a; }
        .footer {
            text-align: center;
            padding: 20px;
            color: #607d8b;
            font-size: 0.85em;
        }
        .data-source {
            background: rgba(79, 195, 247, 0.1);
            border-left: 3px solid #4fc3f7;
            padding: 10px 15px;
            margin: 20px 0;
            font-size: 0.9em;
        }
        @media (max-width: 1200px) {
            .kpi-row { grid-template-columns: repeat(2, 1fr); }
            .dashboard-grid { grid-template-columns: 1fr; }
        }
    </style>
</head>
<body>
    <div class="header">
        <h1>🏥 LiveOnNY OPO Analytics Dashboard</h1>
        <p>Organ Procurement & Transplantation Performance Metrics | Data Source: HRSA</p>
    </div>

    <div class="kpi-row">
        <div class="kpi-card">
            <h3>Deceased Donors (KPI_YEAR)</h3>
            <div class="value">KPI_DONORS</div>
            <div class="change positive">↑ KPI_DONORS_CHANGE% vs prior year</div>
        </div>
        <div class="kpi-card">
            <h3>Total Transplants (KPI_YEAR)</h3>
            <div class="value">KPI_TRANSPLANTS</div>
            <div class="change positive">↑ KPI_TRANSPLANTS_CHANGE% vs prior year</div>
        </div>
        <div class="kpi-card">
            <h3>National Avg POTR</h3>
            <div class="value">KPI_POTR%</div>
            <div class="change warning">HRSA Threshold: 75%</div>
        </div>
        <div class="kpi-card">
            <h3>OPOs Below Threshold</h3>
            <div class="value">KPI_BELOW</div>
            <div class="change negative">Require Regulatory Review</div>
        </div>
    </div>

    <div class="dashboard-grid">
        <div class="chart-container">
            <h3>📈 Donation & Transplant Trends (2020-2024)</h3>
            <div id="trend-chart"></div>
        </div>
        <div class="chart-container">
            <h3>🎯 POTR Distribution</h3>
            <div id="potr-dist-chart"></div>
        </div>
    </div>

    <div class="dashboard-grid">
        <div class="chart-container">
            <h3>🏆 Top 10 OPOs by Kidney POTR (KPI_YEAR)</h3>
            <div id="top-opo-chart"></div>
        </div>
        <div class="chart-container">
            <h3>🫀 Transplants by Organ Type</h3>
            <div id="organ-chart"></div>
        </div>
    </div>

    <div class="chart-container full-width">
        <h3>⚠️ OPOs Below 75% POTR Threshold - Regulatory Flag</h3>
        <div class="table-container">
            <table>
                <thead>
                    <tr>
                        <th>OPO</th>
                        <th>Organ</th>
                        <th>POTR %</th>
                        <th>Gap to Threshold</th>
                        <th>Status</th>
                    </tr>
                </thead>
                <tbody id="below-threshold-table">
                </tbody>
            </table>
        </div>
    </div>

    <div class="data-source">
        <strong>📊 Data Source:</strong> HRSA Organ Donation and Transplantation Data<br>
        <strong>📅 Data Period:</strong> January 2020 - August 2025 (HRSA Official)<br>
        <strong>🔄 HRSA Last Refresh:</strong> December 15, 2025<br>
        <strong>📊 Analysis Date:</strong> January 21, 2026<br>
        <strong>👤 Author:</strong> Allen Xu
    </div>

    <div class="footer">
        LiveOnNY OPO Analytics | Built with Python + Plotly.js | Allen Xu
    </div>

    <script>
        // Trend Chart Data
        var trendData = TREND_DATA_PLACEHOLDER;
        
        var trace1 = {
            x: trendData.years,
            y: trendData.donors,
            name: 'Deceased Donors',
            type: 'scatter',
            mode: 'lines+markers',
            line: {color: '#4fc3f7', width: 3},
            marker: {size: 8}
        };
        
        var trace2 = {
            x: trendData.years,
            y: trendData.transplants,
            name: 'Transplants (Deceased)',
            type: 'scatter',
            mode: 'lines+markers',
            line: {color: '#66bb6a', width: 3},
            marker: {size: 8}
        };
        
        var trendLayout = {
            paper_bgcolor: 'rgba(0,0,0,0)',
            plot_bgcolor: 'rgba(0,0,0,0)',
            font: {color: '#90a4ae'},
            legend: {orientation: 'h', y: -0.2},
            margin: {t: 20, r: 20, b: 60, l: 70},
            xaxis: {gridcolor: '#2a4a6a', title: 'Year'},
            yaxis: {gridcolor: '#2a4a6a', title: 'Count'}
        };
        
        Plotly.newPlot('trend-chart', [trace1, trace2], trendLayout, {responsive: true});

        // POTR Distribution
        var potrDistData = POTR_DIST_PLACEHOLDER;
        
        var potrTrace = {
            x: potrDistData.values,
            type: 'histogram',
            marker: {
                color: potrDistData.values.map(v => v < 75 ? '#ef5350' : v < 85 ? '#ffa726' : '#66bb6a')
            },
            nbinsx: 15
        };
        
        var potrLayout = {
            paper_bgcolor: 'rgba(0,0,0,0)',
            plot_bgcolor: 'rgba(0,0,0,0)',
            font: {color: '#90a4ae'},
            margin: {t: 20, r: 20, b: 60, l: 50},
            xaxis: {gridcolor: '#2a4a6a', title: 'POTR %'},
            yaxis: {gridcolor: '#2a4a6a', title: 'Count'},
            shapes: [{
                type: 'line',
                x0: 75, x1: 75,
                y0: 0, y1: 1,
                yref: 'paper',
                line: {color: '#ef5350', width: 2, dash: 'dash'}
            }],
            annotations: [{
                x: 75, y: 1, yref: 'paper',
                text: '75% Threshold',
                showarrow: false,
                font: {color: '#ef5350', size: 10},
                yanchor: 'bottom'
            }]
        };
        
        Plotly.newPlot('potr-dist-chart', [potrTrace], potrLayout, {responsive: true});

        // Top OPOs Chart
        var topOpoData = TOP_OPO_PLACEHOLDER;
        
        var topOpoTrace = {
            y: topOpoData.names,
            x: topOpoData.potr,
            type: 'bar',
            orientation: 'h',
            marker: {
                color: topOpoData.potr.map(v => v >= 90 ? '#66bb6a' : '#4fc3f7')
            },
            text: topOpoData.potr.map(v => v.toFixed(1) + '%'),
            textposition: 'outside',
            textfont: {color: '#90a4ae'}
        };
        
        var topOpoLayout = {
            paper_bgcolor: 'rgba(0,0,0,0)',
            plot_bgcolor: 'rgba(0,0,0,0)',
            font: {color: '#90a4ae'},
            margin: {t: 10, r: 50, b: 40, l: 180},
            xaxis: {gridcolor: '#2a4a6a', range: [0, 105], title: 'POTR %'},
            yaxis: {gridcolor: '#2a4a6a'}
        };
        
        Plotly.newPlot('top-opo-chart', [topOpoTrace], topOpoLayout, {responsive: true});

        // Organ Pie Chart
        var organData = ORGAN_DATA_PLACEHOLDER;
        
        var organTrace = {
            values: organData.values,
            labels: organData.labels,
            type: 'pie',
            hole: 0.4,
            marker: {
                colors: ['#4fc3f7', '#66bb6a', '#ffa726', '#ef5350', '#ab47bc', '#26a69a']
            },
            textinfo: 'label+percent',
            textfont: {color: '#fff', size: 11}
        };
        
        var organLayout = {
            paper_bgcolor: 'rgba(0,0,0,0)',
            font: {color: '#90a4ae'},
            margin: {t: 10, r: 10, b: 10, l: 10},
            showlegend: false
        };
        
        Plotly.newPlot('organ-chart', [organTrace], organLayout, {responsive: true});

        // Below Threshold Table
        var belowData = BELOW_THRESHOLD_PLACEHOLDER;
        var tableBody = document.getElementById('below-threshold-table');
        belowData.forEach(row => {
            var tr = document.createElement('tr');
            var gap = (row.potr - 75).toFixed(1);
            var statusClass = row.potr < 65 ? 'status-below' : 'status-meets';
            var statusText = row.potr < 65 ? 'Critical' : 'Warning';
            tr.innerHTML = `
                <td>${row.opo}</td>
                <td>${row.organ}</td>
                <td>${row.potr.toFixed(1)}%</td>
                <td style="color: #ef5350">${gap}%</td>
                <td><span class="status-badge ${statusClass}">${statusText}</span></td>
            `;
            tableBody.appendChild(tr);
        });
    </script>
</body>
</html>
"""

# ============================================
# Calculate KPIs and prepare data
# ============================================

# Get latest year data
latest_year = int(df_national['Year'].max())
prev_year = latest_year - 1

print(f"\nLatest year in data: {latest_year}")

# KPI: Deceased Donors
donors_latest = df_national[(df_national['Year'] == latest_year) & (df_national['Organ'] == 'All')]['donors'].values
donors_prev = df_national[(df_national['Year'] == prev_year) & (df_national['Organ'] == 'All')]['donors'].values

if len(donors_latest) > 0 and len(donors_prev) > 0 and pd.notna(donors_latest[0]) and pd.notna(donors_prev[0]):
    donors_val = int(donors_latest[0])
    donors_change = ((donors_latest[0] - donors_prev[0]) / donors_prev[0] * 100)
else:
    donors_val = 0
    donors_change = 0

# KPI: Total Transplants
transplants_latest = df_national[(df_national['Year'] == latest_year) & (df_national['Organ'] == 'All')]['transplants_deceased'].values
transplants_prev = df_national[(df_national['Year'] == prev_year) & (df_national['Organ'] == 'All')]['transplants_deceased'].values

if len(transplants_latest) > 0 and len(transplants_prev) > 0 and pd.notna(transplants_latest[0]) and pd.notna(transplants_prev[0]):
    transplants_val = int(transplants_latest[0])
    transplants_change = ((transplants_latest[0] - transplants_prev[0]) / transplants_prev[0] * 100)
else:
    transplants_val = 0
    transplants_change = 0

# KPI: POTR
potr_latest = df_potr[(df_potr['Year'] == latest_year) & (df_potr['OPO'] != 'Average of All OPOs')]['POTR'].dropna()
avg_potr = potr_latest.mean() if len(potr_latest) > 0 else 0
below_threshold = len(potr_latest[potr_latest < 75])

print(f"Donors ({latest_year}): {donors_val:,} ({donors_change:+.1f}%)")
print(f"Transplants ({latest_year}): {transplants_val:,} ({transplants_change:+.1f}%)")
print(f"Avg POTR: {avg_potr:.1f}%")
print(f"OPOs below threshold: {below_threshold}")

# Replace KPIs in HTML
html_content = html_content.replace('KPI_YEAR', str(latest_year))
html_content = html_content.replace('KPI_DONORS', f"{donors_val:,}")
html_content = html_content.replace('KPI_DONORS_CHANGE', f"{abs(donors_change):.1f}")
html_content = html_content.replace('KPI_TRANSPLANTS', f"{transplants_val:,}")
html_content = html_content.replace('KPI_TRANSPLANTS_CHANGE', f"{abs(transplants_change):.1f}")
html_content = html_content.replace('KPI_POTR', f"{avg_potr:.1f}")
html_content = html_content.replace('KPI_BELOW', str(below_threshold))

# ============================================
# Prepare chart data
# ============================================

# Trend data
trend_years = sorted(df_national['Year'].unique())
trend_donors = []
trend_transplants = []

for year in trend_years:
    d = df_national[(df_national['Year'] == year) & (df_national['Organ'] == 'All')]['donors'].values
    trend_donors.append(int(d[0]) if len(d) > 0 and pd.notna(d[0]) else 0)
    
    t = df_national[(df_national['Year'] == year) & (df_national['Organ'] == 'All')]['transplants_deceased'].values
    trend_transplants.append(int(t[0]) if len(t) > 0 and pd.notna(t[0]) else 0)

trend_data = {
    'years': [int(y) for y in trend_years],
    'donors': trend_donors,
    'transplants': trend_transplants
}

html_content = html_content.replace('TREND_DATA_PLACEHOLDER', str(trend_data))

# POTR distribution
potr_values = df_potr[(df_potr['Year'] == latest_year) & (df_potr['OPO'] != 'Average of All OPOs')]['POTR'].dropna().tolist()
html_content = html_content.replace('POTR_DIST_PLACEHOLDER', str({'values': potr_values}))

# Top OPOs (Kidney)
top_opo = df_potr[(df_potr['Year'] == latest_year) & (df_potr['Organ'] == 'Kidney') & (df_potr['OPO'] != 'Average of All OPOs')].dropna(subset=['POTR'])
top_opo = top_opo.nlargest(10, 'POTR')
top_opo_names = [name[:35] + '...' if len(str(name)) > 35 else str(name) for name in top_opo['OPO'].tolist()]
top_opo_data = {
    'names': top_opo_names[::-1],
    'potr': top_opo['POTR'].tolist()[::-1]
}
html_content = html_content.replace('TOP_OPO_PLACEHOLDER', str(top_opo_data))

# Organ breakdown
organ_data = df_national[(df_national['Year'] == latest_year) & (df_national['Organ'] != 'All')]
organ_labels = organ_data['Organ'].tolist()
organ_values = [int(v) if pd.notna(v) else 0 for v in organ_data['transplants_deceased'].tolist()]
organ_dict = {
    'labels': organ_labels,
    'values': organ_values
}
html_content = html_content.replace('ORGAN_DATA_PLACEHOLDER', str(organ_dict))

# Below threshold table
below_df = df_potr[(df_potr['Year'] == latest_year) & (df_potr['POTR'] < 75) & (df_potr['OPO'] != 'Average of All OPOs')].dropna(subset=['POTR'])
below_df = below_df.nsmallest(15, 'POTR')
below_list = []
for _, row in below_df.iterrows():
    opo_name = str(row['OPO'])
    below_list.append({
        'opo': opo_name[:45] + '...' if len(opo_name) > 45 else opo_name,
        'organ': row['Organ'],
        'potr': row['POTR']
    })
html_content = html_content.replace('BELOW_THRESHOLD_PLACEHOLDER', str(below_list))

# ============================================
# Save HTML Dashboard
# ============================================

output_file = OUTPUT_DIR / "LiveOnNY_Dashboard.html"
with open(output_file, 'w', encoding='utf-8') as f:
    f.write(html_content)

print(f"\n{'=' * 60}")
print(f"✅ Dashboard generated successfully!")
print(f"📁 Output: {output_file}")
print(f"{'=' * 60}")
print("\nOpen the HTML file in a browser to view the interactive dashboard.")

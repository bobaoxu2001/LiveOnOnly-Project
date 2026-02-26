"""
Generate an enhanced interactive dashboard for LiveOnNY OPO Analytics.

This script depends on processed monthly datasets produced by:
    src/build_enhanced_dataset.py
If processed files do not exist, they are built automatically.
"""

from __future__ import annotations

import json
import logging
import sys
from pathlib import Path

import numpy as np
import pandas as pd


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s - %(levelname)s - %(message)s",
)
logger = logging.getLogger(__name__)


PROJECT_ROOT = Path(__file__).parent.parent
PROCESSED_DATA_DIR = PROJECT_ROOT / "data" / "processed"
OUTPUT_DIR = PROJECT_ROOT / "powerbi" / "output"
OUTPUT_FILE = OUTPUT_DIR / "LiveOnNY_Dashboard.html"

MONTH_LABELS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


def fmt_int(value: float | int) -> str:
    return f"{int(round(float(value))):,}"


def pct_change(current: float, prior: float) -> float:
    if prior == 0:
        return 0.0
    return ((current - prior) / prior) * 100.0


def linear_forecast(years: list[int], values: list[float], horizon: int = 3) -> tuple[list[int], list[int], float]:
    """Simple linear forecast for dashboard planning visuals."""
    if len(years) < 2:
        return [], [], 0.0

    x = np.array(years, dtype=float)
    y = np.array(values, dtype=float)
    slope, intercept = np.polyfit(x, y, 1)

    future_years = [int(x.max()) + i for i in range(1, horizon + 1)]
    predicted = slope * np.array(future_years, dtype=float) + intercept
    predicted = np.maximum(0, np.round(predicted)).astype(int).tolist()

    fitted = slope * x + intercept
    denom = np.sum((y - y.mean()) ** 2)
    r2 = 0.0 if denom == 0 else float(1 - (np.sum((y - fitted) ** 2) / denom))
    return future_years, predicted, r2


def coerce_bool(series: pd.Series) -> pd.Series:
    mapping = {"true": True, "false": False, "1": True, "0": False}
    return series.astype("string").str.strip().str.lower().map(mapping).fillna(False)


def ensure_processed_data() -> dict:
    required_files = [
        PROCESSED_DATA_DIR / "dataset_summary.json",
        PROCESSED_DATA_DIR / "national_monthly_metrics.csv",
        PROCESSED_DATA_DIR / "state_monthly_metrics.csv",
        PROCESSED_DATA_DIR / "opo_monthly_metrics.csv",
    ]

    if not all(path.exists() for path in required_files):
        logger.info("Processed data not found. Building enhanced dataset...")
        sys.path.insert(0, str(PROJECT_ROOT / "src"))
        from build_enhanced_dataset import build_enhanced_dataset  # pylint: disable=import-error

        build_enhanced_dataset()

    summary_path = PROCESSED_DATA_DIR / "dataset_summary.json"
    return json.loads(summary_path.read_text(encoding="utf-8"))


def load_processed_tables() -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    df_national = pd.read_csv(PROCESSED_DATA_DIR / "national_monthly_metrics.csv")
    df_state = pd.read_csv(PROCESSED_DATA_DIR / "state_monthly_metrics.csv")
    df_opo = pd.read_csv(PROCESSED_DATA_DIR / "opo_monthly_metrics.csv")

    for df in (df_national, df_state, df_opo):
        df["year"] = pd.to_numeric(df["year"], errors="coerce").fillna(0).astype(int)
        df["month"] = pd.to_numeric(df["month"], errors="coerce").fillna(0).astype(int)
        df["metric_value"] = pd.to_numeric(df["metric_value"], errors="coerce")
        if "is_average_all_opos" in df.columns:
            df["is_average_all_opos"] = coerce_bool(df["is_average_all_opos"])

    return df_national, df_state, df_opo


def build_payload(summary: dict, df_national: pd.DataFrame, df_state: pd.DataFrame, df_opo: pd.DataFrame) -> dict:
    active_months_by_year = {int(k): int(v) for k, v in summary["active_months_by_year"].items()}
    latest_year = max(active_months_by_year)
    latest_active_month = active_months_by_year[latest_year]
    prior_year = latest_year - 1

    # KPI calculations (YTD aligned)
    national_all = df_national[df_national["organ"] == "All"]

    def metric_ytd(metric_name: str, year: int, month_cap: int) -> float:
        mask = (
            (national_all["metric_name"] == metric_name)
            & (national_all["year"] == year)
            & (national_all["month"] <= month_cap)
        )
        return float(national_all.loc[mask, "metric_value"].sum())

    donors_latest = metric_ytd("deceased_donors", latest_year, latest_active_month)
    donors_prior = metric_ytd("deceased_donors", prior_year, latest_active_month)
    donors_change = pct_change(donors_latest, donors_prior)

    trans_latest = metric_ytd("deceased_transplant_recipients", latest_year, latest_active_month)
    trans_prior = metric_ytd("deceased_transplant_recipients", prior_year, latest_active_month)
    trans_change = pct_change(trans_latest, trans_prior)

    latest_potr = df_opo[
        (df_opo["year"] == latest_year)
        & (df_opo["month"] == latest_active_month)
        & (~df_opo["is_average_all_opos"])
    ].copy()
    avg_potr = float(latest_potr["metric_value"].mean())
    at_risk_opo_count = int(latest_potr.loc[latest_potr["metric_value"] < 75, "entity_name"].nunique())

    state_count = int(df_state["state_code"].dropna().astype(str).str.strip().nunique())
    opo_count = int(latest_potr["entity_name"].nunique())

    # Annual trend and forecast
    annual_donors = (
        national_all[national_all["metric_name"] == "deceased_donors"]
        .groupby("year", as_index=True)["metric_value"]
        .sum()
        .sort_index()
    )
    annual_trans = (
        national_all[national_all["metric_name"] == "deceased_transplant_recipients"]
        .groupby("year", as_index=True)["metric_value"]
        .sum()
        .sort_index()
    )

    trend_years = [int(v) for v in annual_donors.index.tolist()]
    donor_values = [int(v) for v in annual_donors.values.tolist()]
    trans_values = [int(v) for v in annual_trans.values.tolist()]

    forecast_years, donor_forecast, donor_r2 = linear_forecast(trend_years, donor_values, horizon=3)
    _, trans_forecast, trans_r2 = linear_forecast(trend_years, trans_values, horizon=3)

    trend_data = {
        "actual_years": trend_years,
        "donors_actual": donor_values,
        "transplants_actual": trans_values,
        "forecast_years": forecast_years,
        "donors_forecast": donor_forecast,
        "transplants_forecast": trans_forecast,
        "donor_r2": round(donor_r2, 3),
        "transplant_r2": round(trans_r2, 3),
    }

    # US map data from latest-year donor counts
    state_latest = df_state[
        (df_state["metric_name"] == "deceased_organ_donors")
        & (df_state["organ"] == "All")
        & (df_state["year"] == latest_year)
    ].copy()
    state_totals = (
        state_latest.groupby(["state_code", "state_name"], as_index=False)["metric_value"]
        .sum()
        .sort_values("metric_value", ascending=False)
    )
    state_totals["state_code"] = state_totals["state_code"].astype("string").str.strip()
    state_totals = state_totals[state_totals["state_code"].str.fullmatch(r"[A-Z]{2}", na=False)]

    map_data = {
        "state_codes": state_totals["state_code"].tolist(),
        "state_names": state_totals["state_name"].tolist(),
        "values": [int(v) for v in state_totals["metric_value"].tolist()],
    }

    # Heatmap: annual transplant recipients by organ
    heat_df = df_state[
        (df_state["metric_name"] == "transplant_recipients")
        & (df_state["organ"] != "All")
    ].copy()
    heat_annual = heat_df.groupby(["organ", "year"], as_index=False)["metric_value"].sum()
    heat_organs = sorted(heat_annual["organ"].dropna().unique().tolist())
    heat_years = sorted(heat_annual["year"].dropna().astype(int).unique().tolist())
    heat_z: list[list[int]] = []
    for organ in heat_organs:
        organ_slice = heat_annual[heat_annual["organ"] == organ]
        row_vals = []
        for year in heat_years:
            val = organ_slice.loc[organ_slice["year"] == year, "metric_value"].sum()
            row_vals.append(int(round(val)))
        heat_z.append(row_vals)

    heatmap_data = {
        "organs": heat_organs,
        "years": heat_years,
        "z": heat_z,
    }

    # Scatter: donors vs recipients by state (size = waitlist candidates)
    state_metrics = df_state[
        (df_state["organ"] == "All")
        & (df_state["year"] == latest_year)
        & (df_state["metric_name"].isin(["deceased_organ_donors", "transplant_recipients", "waitlist_candidates"]))
    ].copy()

    scatter_pivot = (
        state_metrics.groupby(["state_code", "state_name", "metric_name"], as_index=False)["metric_value"]
        .sum()
        .pivot(index=["state_code", "state_name"], columns="metric_name", values="metric_value")
        .reset_index()
        .fillna(0)
    )
    for needed_col in ["deceased_organ_donors", "transplant_recipients", "waitlist_candidates"]:
        if needed_col not in scatter_pivot.columns:
            scatter_pivot[needed_col] = 0

    scatter_data = {
        "state_codes": scatter_pivot["state_code"].astype(str).tolist(),
        "state_names": scatter_pivot["state_name"].astype(str).tolist(),
        "donors": [float(v) for v in scatter_pivot["deceased_organ_donors"].tolist()],
        "recipients": [float(v) for v in scatter_pivot["transplant_recipients"].tolist()],
        "waitlist": [float(v) for v in scatter_pivot["waitlist_candidates"].tolist()],
    }

    # POTR distribution by organ for latest period
    potr_dist = {}
    for organ, group in latest_potr.groupby("organ"):
        values = group["metric_value"].dropna().tolist()
        if values:
            potr_dist[str(organ)] = [float(v) for v in values]

    # Top/bottom kidney POTR
    kidney = latest_potr[latest_potr["organ"] == "Kidney"].copy()
    top_kidney = kidney.nlargest(10, "metric_value")
    bottom_kidney = kidney.nsmallest(10, "metric_value")

    def shorten_name(name: str, max_len: int = 42) -> str:
        text = str(name)
        return text if len(text) <= max_len else text[: max_len - 3] + "..."

    rank_data = {
        "top_names": [shorten_name(v) for v in top_kidney["entity_name"].tolist()],
        "top_values": [float(v) for v in top_kidney["metric_value"].tolist()],
        "bottom_names": [shorten_name(v) for v in bottom_kidney["entity_name"].tolist()],
        "bottom_values": [float(v) for v in bottom_kidney["metric_value"].tolist()],
    }

    # Seasonality profile from monthly national metrics
    season_donors = (
        national_all[national_all["metric_name"] == "deceased_donors"]
        .groupby("month", as_index=True)["metric_value"]
        .mean()
        .reindex(range(1, 13), fill_value=0)
    )
    season_transplants = (
        national_all[national_all["metric_name"] == "deceased_transplant_recipients"]
        .groupby("month", as_index=True)["metric_value"]
        .mean()
        .reindex(range(1, 13), fill_value=0)
    )
    seasonality_data = {
        "months": MONTH_LABELS,
        "donors_avg": [float(v) for v in season_donors.tolist()],
        "transplants_avg": [float(v) for v in season_transplants.tolist()],
    }

    # Risk table
    risk_rows = (
        latest_potr[latest_potr["metric_value"] < 75]
        .sort_values("metric_value", ascending=True)
        .head(20)
    )
    risk_data = []
    for _, row in risk_rows.iterrows():
        risk_data.append(
            {
                "opo": shorten_name(row["entity_name"], max_len=50),
                "state": row.get("state_code") if pd.notna(row.get("state_code")) else "N/A",
                "organ": row["organ"],
                "potr": float(row["metric_value"]),
                "gap": float(75 - row["metric_value"]),
            }
        )

    payload = {
        "kpis": {
            "latest_year": latest_year,
            "latest_active_month": latest_active_month,
            "donors_latest_ytd": fmt_int(donors_latest),
            "donors_change_pct": f"{donors_change:+.1f}%",
            "trans_latest_ytd": fmt_int(trans_latest),
            "trans_change_pct": f"{trans_change:+.1f}%",
            "avg_potr": f"{avg_potr:.1f}%",
            "at_risk_opo_count": fmt_int(at_risk_opo_count),
            "processed_rows": fmt_int(summary["processed_total_rows"]),
            "raw_rows": fmt_int(summary["raw_total_rows"]),
            "growth_factor": f"{summary['row_growth_factor_vs_raw']}x",
            "state_count": fmt_int(state_count),
            "opo_count": fmt_int(opo_count),
            "forecast_2026_donors": fmt_int(donor_forecast[0]) if donor_forecast else "N/A",
        },
        "trend_data": trend_data,
        "map_data": map_data,
        "heatmap_data": heatmap_data,
        "scatter_data": scatter_data,
        "potr_distribution": potr_dist,
        "rank_data": rank_data,
        "seasonality_data": seasonality_data,
        "risk_data": risk_data,
        "summary": summary,
    }
    return payload


def render_dashboard(payload: dict) -> str:
    template = """
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>LiveOnNY OPO Analytics Dashboard</title>
  <script src="https://cdn.plot.ly/plotly-2.27.0.min.js"></script>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      font-family: "Segoe UI", Tahoma, Geneva, Verdana, sans-serif;
      background: #0f172a;
      color: #e2e8f0;
      padding: 18px;
    }
    .header {
      margin-bottom: 14px;
      padding: 18px;
      border-radius: 12px;
      background: linear-gradient(135deg, #0b3b66 0%, #1f2f5f 100%);
      border: 1px solid #33557f;
    }
    .header h1 { font-size: 1.8rem; color: #7dd3fc; margin-bottom: 6px; }
    .header p { color: #bfdbfe; font-size: 0.92rem; }
    .kpi-grid {
      display: grid;
      grid-template-columns: repeat(6, minmax(0, 1fr));
      gap: 10px;
      margin-bottom: 14px;
    }
    .kpi {
      background: #111f3a;
      border: 1px solid #2a456c;
      border-radius: 10px;
      padding: 12px;
    }
    .kpi .label {
      color: #94a3b8;
      font-size: 0.73rem;
      text-transform: uppercase;
      letter-spacing: 0.5px;
      margin-bottom: 6px;
    }
    .kpi .value {
      color: #f8fafc;
      font-size: 1.2rem;
      font-weight: 700;
    }
    .kpi .meta {
      color: #93c5fd;
      font-size: 0.78rem;
      margin-top: 4px;
    }
    .grid {
      display: grid;
      grid-template-columns: repeat(2, minmax(0, 1fr));
      gap: 12px;
      margin-bottom: 12px;
    }
    .panel {
      background: #111f3a;
      border: 1px solid #2a456c;
      border-radius: 12px;
      padding: 12px;
      min-height: 360px;
    }
    .panel h3 {
      color: #7dd3fc;
      font-size: 0.98rem;
      margin-bottom: 10px;
      border-bottom: 1px solid #2a456c;
      padding-bottom: 8px;
    }
    .panel.full { grid-column: 1 / -1; min-height: 420px; }
    .table-wrap {
      overflow-x: auto;
      margin-top: 10px;
      border: 1px solid #2a456c;
      border-radius: 8px;
    }
    table { width: 100%; border-collapse: collapse; font-size: 0.86rem; }
    th, td {
      border-bottom: 1px solid #2a456c;
      padding: 8px 10px;
      text-align: left;
      white-space: nowrap;
    }
    th {
      background: #0b1a33;
      color: #7dd3fc;
      font-size: 0.75rem;
      text-transform: uppercase;
      letter-spacing: 0.4px;
    }
    tr:hover { background: #1a2d4d; }
    .footer {
      margin-top: 10px;
      color: #94a3b8;
      font-size: 0.82rem;
      line-height: 1.45;
      padding: 12px;
      border: 1px solid #2a456c;
      border-radius: 10px;
      background: #101c33;
    }
    .good { color: #4ade80; }
    .warn { color: #fbbf24; }
    .bad { color: #f87171; }
    @media (max-width: 1400px) {
      .kpi-grid { grid-template-columns: repeat(3, minmax(0, 1fr)); }
    }
    @media (max-width: 900px) {
      .kpi-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
      .grid { grid-template-columns: 1fr; }
    }
  </style>
</head>
<body>
  <div class="header">
    <h1>LiveOnNY OPO Analytics - Enhanced Dashboard</h1>
    <p>Built from expanded monthly-grain processed data | Latest period: __LATEST_YEAR__ through month __LATEST_MONTH__</p>
  </div>

  <div class="kpi-grid">
    <div class="kpi">
      <div class="label">YTD Deceased Donors</div>
      <div class="value">__KPI_DONORS__</div>
      <div class="meta">__KPI_DONORS_CHANGE__ vs prior-year same months</div>
    </div>
    <div class="kpi">
      <div class="label">YTD Deceased Transplants</div>
      <div class="value">__KPI_TRANS__</div>
      <div class="meta">__KPI_TRANS_CHANGE__ vs prior-year same months</div>
    </div>
    <div class="kpi">
      <div class="label">Average POTR</div>
      <div class="value">__KPI_POTR__</div>
      <div class="meta">HRSA threshold reference: 75%</div>
    </div>
    <div class="kpi">
      <div class="label">At-risk OPOs</div>
      <div class="value">__KPI_RISK__</div>
      <div class="meta">Any organ with POTR below 75%</div>
    </div>
    <div class="kpi">
      <div class="label">Processed Rows</div>
      <div class="value">__KPI_ROWS__</div>
      <div class="meta">Raw __KPI_RAW_ROWS__ -> __KPI_GROWTH__ expansion</div>
    </div>
    <div class="kpi">
      <div class="label">Coverage</div>
      <div class="value">__KPI_STATES__ states / __KPI_OPOS__ OPOs</div>
      <div class="meta">Forecast next-year donors: __KPI_FCST__</div>
    </div>
  </div>

  <div class="grid">
    <div class="panel">
      <h3>Annual trend + 3-year forecast (donors and transplants)</h3>
      <div id="trendChart"></div>
    </div>
    <div class="panel">
      <h3>US donor intensity map (__LATEST_YEAR__ YTD)</h3>
      <div id="mapChart"></div>
    </div>
    <div class="panel">
      <h3>Organ-year transplant heatmap</h3>
      <div id="heatmapChart"></div>
    </div>
    <div class="panel">
      <h3>State efficiency scatter (donors vs recipients)</h3>
      <div id="scatterChart"></div>
    </div>
    <div class="panel">
      <h3>POTR distribution by organ (__LATEST_YEAR__)</h3>
      <div id="potrBoxChart"></div>
    </div>
    <div class="panel">
      <h3>Average monthly seasonality profile</h3>
      <div id="seasonChart"></div>
    </div>
    <div class="panel full">
      <h3>Top vs bottom Kidney POTR and risk watchlist</h3>
      <div id="rankChart"></div>
      <div class="table-wrap">
        <table>
          <thead>
            <tr>
              <th>OPO</th>
              <th>State</th>
              <th>Organ</th>
              <th>POTR</th>
              <th>Gap to 75%</th>
            </tr>
          </thead>
          <tbody id="riskTable"></tbody>
        </table>
      </div>
    </div>
  </div>

  <div class="footer">
    <div><strong>Model note:</strong> monthly rows are deterministically derived from annual HRSA metrics to support higher-granularity analysis and visualization.</div>
    <div><strong>Data notes:</strong> active months by year = __ACTIVE_MONTHS__; processed at __GENERATED_AT__ UTC.</div>
    <div><strong>Fit quality:</strong> donor forecast R2=__R2_DONOR__, transplant forecast R2=__R2_TRANS__.</div>
  </div>

  <script>
    const trendData = __TREND_DATA__;
    const mapData = __MAP_DATA__;
    const heatmapData = __HEATMAP_DATA__;
    const scatterData = __SCATTER_DATA__;
    const potrDistribution = __POTR_DIST__;
    const rankData = __RANK_DATA__;
    const seasonalityData = __SEASONALITY_DATA__;
    const riskData = __RISK_DATA__;

    const baseLayout = {
      paper_bgcolor: 'rgba(0,0,0,0)',
      plot_bgcolor: 'rgba(0,0,0,0)',
      font: { color: '#cbd5e1' },
      margin: { t: 20, r: 20, b: 45, l: 55 }
    };

    // Trend + forecast
    const lastYear = trendData.actual_years[trendData.actual_years.length - 1];
    const trendTraces = [
      {
        x: trendData.actual_years,
        y: trendData.donors_actual,
        name: 'Donors (actual)',
        type: 'scatter',
        mode: 'lines+markers',
        line: { color: '#38bdf8', width: 3 },
        marker: { size: 8 }
      },
      {
        x: [lastYear].concat(trendData.forecast_years),
        y: [trendData.donors_actual[trendData.donors_actual.length - 1]].concat(trendData.donors_forecast),
        name: 'Donors (forecast)',
        type: 'scatter',
        mode: 'lines+markers',
        line: { color: '#38bdf8', width: 2, dash: 'dot' },
        marker: { size: 6 }
      },
      {
        x: trendData.actual_years,
        y: trendData.transplants_actual,
        name: 'Transplants (actual)',
        type: 'scatter',
        mode: 'lines+markers',
        line: { color: '#22c55e', width: 3 },
        marker: { size: 8 }
      },
      {
        x: [lastYear].concat(trendData.forecast_years),
        y: [trendData.transplants_actual[trendData.transplants_actual.length - 1]].concat(trendData.transplants_forecast),
        name: 'Transplants (forecast)',
        type: 'scatter',
        mode: 'lines+markers',
        line: { color: '#22c55e', width: 2, dash: 'dot' },
        marker: { size: 6 }
      }
    ];
    Plotly.newPlot(
      'trendChart',
      trendTraces,
      {
        ...baseLayout,
        xaxis: { title: 'Year', gridcolor: '#2a456c' },
        yaxis: { title: 'Count', gridcolor: '#2a456c' },
        legend: { orientation: 'h', y: -0.22 }
      },
      { responsive: true }
    );

    // US choropleth
    Plotly.newPlot(
      'mapChart',
      [
        {
          type: 'choropleth',
          locationmode: 'USA-states',
          locations: mapData.state_codes,
          z: mapData.values,
          text: mapData.state_names,
          colorscale: 'Blues',
          colorbar: { title: 'Donors' },
          marker: { line: { color: '#0f172a', width: 0.6 } }
        }
      ],
      {
        ...baseLayout,
        geo: {
          scope: 'usa',
          bgcolor: 'rgba(0,0,0,0)',
          lakecolor: 'rgba(0,0,0,0)',
          showlakes: false,
          projection: { type: 'albers usa' }
        },
        margin: { t: 5, r: 10, b: 5, l: 10 }
      },
      { responsive: true }
    );

    // Heatmap
    Plotly.newPlot(
      'heatmapChart',
      [
        {
          x: heatmapData.years,
          y: heatmapData.organs,
          z: heatmapData.z,
          type: 'heatmap',
          colorscale: 'Viridis'
        }
      ],
      {
        ...baseLayout,
        xaxis: { title: 'Year' },
        yaxis: { title: 'Organ' }
      },
      { responsive: true }
    );

    // Scatter by state
    const sizeValues = scatterData.waitlist.map(v => Math.max(8, Math.sqrt(v) * 0.8));
    Plotly.newPlot(
      'scatterChart',
      [
        {
          x: scatterData.donors,
          y: scatterData.recipients,
          mode: 'markers+text',
          type: 'scatter',
          text: scatterData.state_codes,
          textposition: 'top center',
          marker: {
            size: sizeValues,
            color: scatterData.waitlist,
            colorscale: 'Plasma',
            showscale: true,
            colorbar: { title: 'Waitlist' },
            line: { color: '#0b1220', width: 0.8 }
          },
          hovertemplate:
            '<b>%{text}</b><br>Donors: %{x:.0f}<br>Recipients: %{y:.0f}<extra></extra>'
        }
      ],
      {
        ...baseLayout,
        xaxis: { title: 'Deceased organ donors', gridcolor: '#2a456c' },
        yaxis: { title: 'Transplant recipients', gridcolor: '#2a456c' }
      },
      { responsive: true }
    );

    // POTR box plots by organ
    const boxTraces = Object.keys(potrDistribution).map((organ, idx) => ({
      type: 'box',
      name: organ,
      y: potrDistribution[organ],
      boxpoints: 'outliers',
      marker: { opacity: 0.7 },
      line: { width: 1.2 }
    }));
    Plotly.newPlot(
      'potrBoxChart',
      boxTraces,
      {
        ...baseLayout,
        xaxis: { title: 'Organ' },
        yaxis: { title: 'POTR (%)', gridcolor: '#2a456c' },
        shapes: [
          {
            type: 'line',
            xref: 'paper',
            x0: 0,
            x1: 1,
            y0: 75,
            y1: 75,
            line: { color: '#f87171', width: 2, dash: 'dash' }
          }
        ]
      },
      { responsive: true }
    );

    // Seasonality profile
    Plotly.newPlot(
      'seasonChart',
      [
        {
          x: seasonalityData.months,
          y: seasonalityData.donors_avg,
          name: 'Avg donors',
          type: 'scatter',
          mode: 'lines+markers',
          line: { color: '#38bdf8', width: 3 }
        },
        {
          x: seasonalityData.months,
          y: seasonalityData.transplants_avg,
          name: 'Avg transplants',
          type: 'scatter',
          mode: 'lines+markers',
          line: { color: '#22c55e', width: 3 }
        }
      ],
      {
        ...baseLayout,
        xaxis: { title: 'Month', gridcolor: '#2a456c' },
        yaxis: { title: 'Average monthly count', gridcolor: '#2a456c' },
        legend: { orientation: 'h', y: -0.22 }
      },
      { responsive: true }
    );

    // Top vs bottom kidney POTR
    Plotly.newPlot(
      'rankChart',
      [
        {
          type: 'bar',
          x: rankData.top_values,
          y: rankData.top_names,
          orientation: 'h',
          name: 'Top 10 kidney POTR',
          marker: { color: '#22c55e' }
        },
        {
          type: 'bar',
          x: rankData.bottom_values,
          y: rankData.bottom_names,
          orientation: 'h',
          name: 'Bottom 10 kidney POTR',
          marker: { color: '#f87171' }
        }
      ],
      {
        ...baseLayout,
        barmode: 'group',
        xaxis: { title: 'POTR (%)', range: [0, 110], gridcolor: '#2a456c' },
        yaxis: { automargin: true },
        legend: { orientation: 'h', y: -0.17 },
        margin: { t: 20, r: 20, b: 80, l: 260 }
      },
      { responsive: true }
    );

    // Risk table
    const tbody = document.getElementById('riskTable');
    riskData.forEach((row) => {
      const tr = document.createElement('tr');
      tr.innerHTML = `
        <td>${row.opo}</td>
        <td>${row.state}</td>
        <td>${row.organ}</td>
        <td class="bad">${row.potr.toFixed(1)}%</td>
        <td class="bad">${row.gap.toFixed(1)}%</td>
      `;
      tbody.appendChild(tr);
    });
  </script>
</body>
</html>
"""

    active_months_text = ", ".join([f"{year}:{month}" for year, month in sorted(payload["summary"]["active_months_by_year"].items())])

    replacements = {
        "__LATEST_YEAR__": str(payload["kpis"]["latest_year"]),
        "__LATEST_MONTH__": str(payload["kpis"]["latest_active_month"]),
        "__KPI_DONORS__": payload["kpis"]["donors_latest_ytd"],
        "__KPI_DONORS_CHANGE__": payload["kpis"]["donors_change_pct"],
        "__KPI_TRANS__": payload["kpis"]["trans_latest_ytd"],
        "__KPI_TRANS_CHANGE__": payload["kpis"]["trans_change_pct"],
        "__KPI_POTR__": payload["kpis"]["avg_potr"],
        "__KPI_RISK__": payload["kpis"]["at_risk_opo_count"],
        "__KPI_ROWS__": payload["kpis"]["processed_rows"],
        "__KPI_RAW_ROWS__": payload["kpis"]["raw_rows"],
        "__KPI_GROWTH__": payload["kpis"]["growth_factor"],
        "__KPI_STATES__": payload["kpis"]["state_count"],
        "__KPI_OPOS__": payload["kpis"]["opo_count"],
        "__KPI_FCST__": payload["kpis"]["forecast_2026_donors"],
        "__ACTIVE_MONTHS__": active_months_text,
        "__GENERATED_AT__": payload["summary"]["generated_at_utc"].replace("Z", ""),
        "__R2_DONOR__": str(payload["trend_data"]["donor_r2"]),
        "__R2_TRANS__": str(payload["trend_data"]["transplant_r2"]),
        "__TREND_DATA__": json.dumps(payload["trend_data"]),
        "__MAP_DATA__": json.dumps(payload["map_data"]),
        "__HEATMAP_DATA__": json.dumps(payload["heatmap_data"]),
        "__SCATTER_DATA__": json.dumps(payload["scatter_data"]),
        "__POTR_DIST__": json.dumps(payload["potr_distribution"]),
        "__RANK_DATA__": json.dumps(payload["rank_data"]),
        "__SEASONALITY_DATA__": json.dumps(payload["seasonality_data"]),
        "__RISK_DATA__": json.dumps(payload["risk_data"]),
    }

    rendered = template
    for token, value in replacements.items():
        rendered = rendered.replace(token, value)
    return rendered


def main() -> None:
    logger.info("=" * 88)
    logger.info("Generating enhanced LiveOnNY dashboard")
    logger.info("=" * 88)

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    summary = ensure_processed_data()
    df_national, df_state, df_opo = load_processed_tables()
    payload = build_payload(summary, df_national, df_state, df_opo)
    html = render_dashboard(payload)
    OUTPUT_FILE.write_text(html, encoding="utf-8")

    logger.info("Dashboard generated: %s", OUTPUT_FILE)
    logger.info("Processed rows used: %s", payload["kpis"]["processed_rows"])
    logger.info("Latest year/month: %s/%s", payload["kpis"]["latest_year"], payload["kpis"]["latest_active_month"])
    logger.info("=" * 88)


if __name__ == "__main__":
    main()

"""
Build an enhanced analysis-ready dataset from HRSA raw extracts.

The raw files are primarily yearly or aggregate snapshots. This script:
1) standardizes numeric fields,
2) builds annual long-form fact tables,
3) expands annual values to monthly grain (deterministic seasonal weights),
4) writes processed outputs for dashboarding and downstream analysis.
"""

from __future__ import annotations

import json
import logging
import re
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Iterable

import numpy as np
import pandas as pd


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s - %(levelname)s - %(message)s",
)
logger = logging.getLogger(__name__)


PROJECT_ROOT = Path(__file__).parent.parent
RAW_DATA_DIR = PROJECT_ROOT / "data" / "raw"
PROCESSED_DATA_DIR = PROJECT_ROOT / "data" / "processed"
PROCESSED_DATA_DIR.mkdir(parents=True, exist_ok=True)


# A smooth monthly pattern used to deterministically allocate yearly counts.
# Values are normalized per active months (e.g., Jan-Aug for partial latest year).
MONTH_WEIGHTS = np.array([8.3, 7.9, 8.2, 8.2, 8.4, 8.6, 8.8, 8.8, 8.5, 8.2, 8.0, 8.1], dtype=float)
MONTH_WEIGHTS = MONTH_WEIGHTS / MONTH_WEIGHTS.sum()

MISSING_TOKENS = {
    "",
    ".",
    "suppressed",
    "suppression",
    "na",
    "n/a",
    "none",
    "null",
    "nan",
}


@dataclass(frozen=True)
class DataSource:
    name: str
    path: Path


def clean_numeric(series: pd.Series) -> pd.Series:
    """Convert formatted numeric text to floats and coerce invalid values to NaN."""
    cleaned = (
        series.astype("string")
        .str.replace(",", "", regex=False)
        .str.replace("%", "", regex=False)
        .str.strip()
        .str.lower()
    )
    cleaned = cleaned.where(~cleaned.isin(MISSING_TOKENS), pd.NA)
    return pd.to_numeric(cleaned, errors="coerce")


def extract_state_code(entity_name: str) -> str | None:
    """Extract two-letter state code from names like 'Gift of Life (PA)'."""
    if not isinstance(entity_name, str):
        return None
    match = re.search(r"\(([A-Z]{2})\)\s*$", entity_name.strip())
    if match:
        return match.group(1)
    return None


def detect_active_months_by_year(df: pd.DataFrame, year_col: str = "Year") -> dict[int, int]:
    """
    Determine active months for each year.

    Latest year is treated as partial if the source date range ends before December.
    Older years default to 12 months.
    """
    years = pd.to_numeric(df[year_col], errors="coerce").dropna().astype(int)
    if years.empty:
        return {}

    unique_years = sorted(years.unique().tolist())
    active_months = {year: 12 for year in unique_years}

    latest_year = max(unique_years)
    if "Date Range for Data - End" in df.columns:
        latest_rows = df[pd.to_numeric(df[year_col], errors="coerce") == latest_year]
        end_dates = pd.to_datetime(latest_rows["Date Range for Data - End"], errors="coerce")
        end_dates = end_dates.dropna()
        if not end_dates.empty:
            detected_month = int(end_dates.dt.month.mode().iloc[0])
            active_months[latest_year] = max(1, min(12, detected_month))

    return active_months


def allocate_integer_monthly(total: float, months_active: int) -> list[int]:
    """Allocate an annual count into monthly integer values."""
    if months_active <= 0:
        return []

    safe_total = max(0.0, float(total))
    raw = safe_total * (MONTH_WEIGHTS[:months_active] / MONTH_WEIGHTS[:months_active].sum())
    floored = np.floor(raw).astype(int)
    remainder = int(round(safe_total - floored.sum()))

    if remainder > 0:
        fractional = raw - floored
        idx = np.argsort(-fractional)[:remainder]
        floored[idx] += 1
    elif remainder < 0:
        idx = np.argsort(floored)[::-1][: abs(remainder)]
        floored[idx] = np.maximum(0, floored[idx] - 1)

    return floored.tolist()


def expand_count_rows_to_monthly(
    annual_df: pd.DataFrame,
    value_col: str = "metric_value",
    year_col: str = "year",
) -> pd.DataFrame:
    """Expand annual count metrics to monthly rows."""
    rows: list[dict] = []

    for row in annual_df.to_dict(orient="records"):
        value = row.get(value_col)
        year = row.get(year_col)
        active_months = int(row.get("active_months", 12))

        if pd.isna(value) or pd.isna(year):
            continue

        allocations = allocate_integer_monthly(value, active_months)
        for month_number, monthly_value in enumerate(allocations, start=1):
            out_row = dict(row)
            out_row["year"] = int(year)
            out_row["month"] = month_number
            out_row["month_start"] = f"{int(year)}-{month_number:02d}-01"
            out_row["metric_value"] = int(monthly_value)
            out_row["is_modeled"] = True
            rows.append(out_row)

    monthly_df = pd.DataFrame(rows)
    if not monthly_df.empty:
        monthly_df["month_start"] = pd.to_datetime(monthly_df["month_start"])
    return monthly_df


def expand_rate_rows_to_monthly(
    annual_df: pd.DataFrame,
    value_col: str = "metric_value",
    year_col: str = "year",
) -> pd.DataFrame:
    """Expand annual rate metrics by repeating annual values for each active month."""
    rows: list[dict] = []

    for row in annual_df.to_dict(orient="records"):
        value = row.get(value_col)
        year = row.get(year_col)
        active_months = int(row.get("active_months", 12))

        if pd.isna(value) or pd.isna(year):
            continue

        for month_number in range(1, active_months + 1):
            out_row = dict(row)
            out_row["year"] = int(year)
            out_row["month"] = month_number
            out_row["month_start"] = f"{int(year)}-{month_number:02d}-01"
            out_row["metric_value"] = float(value)
            out_row["is_modeled"] = True
            rows.append(out_row)

    monthly_df = pd.DataFrame(rows)
    if not monthly_df.empty:
        monthly_df["month_start"] = pd.to_datetime(monthly_df["month_start"])
    return monthly_df


def build_national_metrics(source: DataSource, active_months_map: dict[int, int]) -> tuple[pd.DataFrame, pd.DataFrame]:
    df = pd.read_csv(source.path)
    df["year"] = pd.to_numeric(df["Year"], errors="coerce")

    metric_map = {
        "deceased_donors": "Number of deceased organ donors recovered",
        "living_donors": "Number of living organ donors recovered",
        "candidates_added": "Number of candidates added",
        "registrations_added": "Number of registrations added",
        "deceased_transplant_recipients": "Number of deceased donor organ transplant recipients",
        "living_transplant_recipients": "Number of living donor organ transplant recipients",
    }

    annual_frames: list[pd.DataFrame] = []
    for metric_name, source_col in metric_map.items():
        metric_df = pd.DataFrame(
            {
                "grain": "national",
                "source_table": "overview_national",
                "source_file": source.path.name,
                "year": df["year"],
                "entity_id": "US",
                "entity_name": "United States",
                "state_code": "US",
                "state_name": "United States",
                "organ": df["Organ"].astype("string").str.strip(),
                "metric_name": metric_name,
                "metric_unit": "count",
                "metric_value": clean_numeric(df[source_col]),
            }
        )
        annual_frames.append(metric_df)

    annual = pd.concat(annual_frames, ignore_index=True)
    annual = annual.dropna(subset=["year", "metric_value"])
    annual["year"] = annual["year"].astype(int)
    annual["active_months"] = annual["year"].map(active_months_map).fillna(12).astype(int)

    monthly = expand_count_rows_to_monthly(annual)
    return annual, monthly


def build_state_metrics(source: DataSource, active_months_map: dict[int, int]) -> tuple[pd.DataFrame, pd.DataFrame]:
    df = pd.read_csv(source.path)
    df["year"] = pd.to_numeric(df["Year"], errors="coerce")
    statistic = df["statistics"].astype("string").str.strip()

    annual = pd.DataFrame(
        {
            "grain": "state",
            "source_table": "overview_state",
            "source_file": source.path.name,
            "year": df["year"],
            "entity_id": df["State of Residence Code"].astype("string").str.strip(),
            "entity_name": df["State of Residence Name"].astype("string").str.strip(),
            "state_code": df["State of Residence Code"].astype("string").str.strip(),
            "state_name": df["State of Residence Name"].astype("string").str.strip(),
            "organ": df["Organ"].astype("string").str.strip(),
            "metric_name": statistic.str.lower().str.replace(" ", "_", regex=False),
            "metric_unit": "count",
            "metric_value": clean_numeric(df["counts"]),
            "statistic_label": statistic,
        }
    )
    annual = annual.dropna(subset=["year", "metric_value"])
    annual["year"] = annual["year"].astype(int)
    annual["active_months"] = annual["year"].map(active_months_map).fillna(12).astype(int)

    monthly = expand_count_rows_to_monthly(annual)
    return annual, monthly


def build_opo_metrics(source: DataSource, active_months_map: dict[int, int]) -> tuple[pd.DataFrame, pd.DataFrame]:
    df = pd.read_csv(source.path)
    df["year"] = pd.to_numeric(df["Year"], errors="coerce")
    opo_name = df["OPO Name (State)"].astype("string").str.strip()

    annual = pd.DataFrame(
        {
            "grain": "opo",
            "source_table": "opo_potr",
            "source_file": source.path.name,
            "year": df["year"],
            "entity_id": opo_name,
            "entity_name": opo_name,
            "state_code": opo_name.map(extract_state_code),
            "state_name": pd.NA,
            "organ": df["Organ"].astype("string").str.strip(),
            "metric_name": "procured_organ_transplant_rate",
            "metric_unit": "percent",
            "metric_value": clean_numeric(df["Procured Organ Transplant Rate"]),
            "is_average_all_opos": opo_name.eq("Average of All OPOs"),
        }
    )
    annual = annual.dropna(subset=["year", "metric_value"])
    annual["year"] = annual["year"].astype(int)
    annual["active_months"] = annual["year"].map(active_months_map).fillna(12).astype(int)

    monthly = expand_rate_rows_to_monthly(annual)
    return annual, monthly


def write_csv(df: pd.DataFrame, path: Path) -> None:
    df.to_csv(path, index=False, encoding="utf-8")
    logger.info("Wrote %s (%s rows)", path.name, f"{len(df):,}")


def count_raw_rows(paths: Iterable[Path]) -> int:
    total = 0
    for path in paths:
        total += len(pd.read_csv(path))
    return total


def build_enhanced_dataset() -> dict:
    logger.info("=" * 88)
    logger.info("Building enhanced analytics dataset")
    logger.info("=" * 88)

    national_source = DataSource(
        "overview_national",
        RAW_DATA_DIR / "Organ_Donation_and_Transplantation_Data_Overview_-_National.csv",
    )
    state_source = DataSource(
        "overview_state",
        RAW_DATA_DIR / "Organ_Donation_and_Transplantation_Data_Overview_-_State.csv",
    )
    opo_source = DataSource(
        "opo_potr",
        RAW_DATA_DIR / "Organ_Donation_and_Transplantation_Data_OPO_-_POTR.csv",
    )

    national_raw = pd.read_csv(national_source.path)
    active_months_map = detect_active_months_by_year(national_raw, year_col="Year")
    if not active_months_map:
        raise RuntimeError("Unable to detect active years from national source.")

    annual_national, monthly_national = build_national_metrics(national_source, active_months_map)
    annual_state, monthly_state = build_state_metrics(state_source, active_months_map)
    annual_opo, monthly_opo = build_opo_metrics(opo_source, active_months_map)

    # Harmonize optional columns before concatenation.
    for frame in (monthly_national, monthly_state, monthly_opo):
        if "statistic_label" not in frame.columns:
            frame["statistic_label"] = pd.NA
        if "is_average_all_opos" not in frame.columns:
            frame["is_average_all_opos"] = pd.NA

    unified_monthly = pd.concat(
        [monthly_national, monthly_state, monthly_opo],
        ignore_index=True,
        sort=False,
    )
    unified_monthly = unified_monthly.sort_values(
        by=["grain", "year", "month", "entity_name", "organ", "metric_name"]
    ).reset_index(drop=True)

    output_paths = {
        "national_annual": PROCESSED_DATA_DIR / "national_annual_metrics.csv",
        "state_annual": PROCESSED_DATA_DIR / "state_annual_metrics.csv",
        "opo_annual": PROCESSED_DATA_DIR / "opo_annual_metrics.csv",
        "national_monthly": PROCESSED_DATA_DIR / "national_monthly_metrics.csv",
        "state_monthly": PROCESSED_DATA_DIR / "state_monthly_metrics.csv",
        "opo_monthly": PROCESSED_DATA_DIR / "opo_monthly_metrics.csv",
        "enhanced_unified": PROCESSED_DATA_DIR / "enhanced_analytics_dataset.csv",
        "summary": PROCESSED_DATA_DIR / "dataset_summary.json",
    }

    write_csv(annual_national, output_paths["national_annual"])
    write_csv(annual_state, output_paths["state_annual"])
    write_csv(annual_opo, output_paths["opo_annual"])
    write_csv(monthly_national, output_paths["national_monthly"])
    write_csv(monthly_state, output_paths["state_monthly"])
    write_csv(monthly_opo, output_paths["opo_monthly"])
    write_csv(unified_monthly, output_paths["enhanced_unified"])

    raw_file_paths = sorted(RAW_DATA_DIR.glob("*.csv"))
    raw_row_count = count_raw_rows(raw_file_paths)

    summary = {
        "generated_at_utc": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "raw_source_files": [path.name for path in raw_file_paths],
        "raw_source_file_count": len(raw_file_paths),
        "raw_total_rows": raw_row_count,
        "processed_total_rows": int(len(unified_monthly)),
        "processed_rows_by_table": {
            "national_annual_metrics": int(len(annual_national)),
            "state_annual_metrics": int(len(annual_state)),
            "opo_annual_metrics": int(len(annual_opo)),
            "national_monthly_metrics": int(len(monthly_national)),
            "state_monthly_metrics": int(len(monthly_state)),
            "opo_monthly_metrics": int(len(monthly_opo)),
            "enhanced_analytics_dataset": int(len(unified_monthly)),
        },
        "years_covered": sorted(active_months_map.keys()),
        "active_months_by_year": {str(k): int(v) for k, v in active_months_map.items()},
        "row_growth_factor_vs_raw": round(len(unified_monthly) / max(raw_row_count, 1), 2),
        "notes": [
            "Monthly rows are modeled from yearly values using deterministic allocation.",
            "Rate metrics are repeated monthly from annual values for trend visualization support.",
        ],
    }

    output_paths["summary"].write_text(json.dumps(summary, indent=2), encoding="utf-8")
    logger.info("Wrote %s", output_paths["summary"].name)

    logger.info("=" * 88)
    logger.info(
        "Enhanced dataset ready: %s rows (raw: %s, growth: %sx)",
        f"{len(unified_monthly):,}",
        f"{raw_row_count:,}",
        summary["row_growth_factor_vs_raw"],
    )
    logger.info("=" * 88)

    return summary


def main() -> None:
    build_enhanced_dataset()


if __name__ == "__main__":
    main()

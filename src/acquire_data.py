"""
Data Acquisition Script for LiveOnNY OPO Analytics Project

This script downloads real, public, authoritative healthcare data from HRSA/OPTN.
All data sources are publicly accessible without login or API keys.

Data Sources:
1. HRSA Organ Donation and Transplantation Data
   - URL: https://data.hrsa.gov/DataDownload/DD_Files/Organ_Donation_and_Transplantation_Data.xlsx
   - Content: Organ Transplantation Centers and Organ Procurement Organizations
   - Update Frequency: Periodic updates by HRSA
   - File Size: ~820 KB

2. Additional sources to be added as identified

Author: Allen Xu
Date: 2026-01-21
Purpose: Download and export HRSA organ transplantation data
"""

import pandas as pd
import requests
from pathlib import Path
from datetime import datetime
import logging

# Setup logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

# Define paths
PROJECT_ROOT = Path(__file__).parent.parent
RAW_DATA_DIR = PROJECT_ROOT / 'data' / 'raw'
RAW_DATA_DIR.mkdir(parents=True, exist_ok=True)

# Data source configuration
DATA_SOURCES = {
    'organ_donation_transplantation': {
        'url': 'https://data.hrsa.gov/DataDownload/DD_Files/Organ_Donation_and_Transplantation_Data.xlsx',
        'filename': 'Organ_Donation_and_Transplantation_Data.xlsx',
        'description': 'HRSA Organ Transplantation Centers and OPO data',
        'source': 'HRSA Healthcare Systems Bureau',
        'official_page': 'https://data.hrsa.gov/topics/health-systems/organ-donation/'
    }
}


def download_file(url: str, destination: Path, description: str) -> bool:
    """
    Download a file from a URL to a destination path.

    Args:
        url: Source URL
        destination: Local file path to save to
        description: Description of the file being downloaded

    Returns:
        True if successful, False otherwise
    """
    try:
        logger.info(f"Downloading: {description}")
        logger.info(f"From: {url}")

        response = requests.get(url, timeout=60)
        response.raise_for_status()

        with open(destination, 'wb') as f:
            f.write(response.content)

        file_size = destination.stat().st_size / 1024  # KB
        logger.info(f"Successfully downloaded: {destination.name} ({file_size:.1f} KB)")
        return True

    except Exception as e:
        logger.error(f"Failed to download {description}: {str(e)}")
        return False


def inspect_excel_file(filepath: Path) -> dict:
    """
    Inspect an Excel file and return metadata about its structure.

    Args:
        filepath: Path to Excel file

    Returns:
        Dictionary containing file metadata
    """
    try:
        xl_file = pd.ExcelFile(filepath)

        metadata = {
            'filename': filepath.name,
            'sheets': [],
            'inspection_date': datetime.now().isoformat()
        }

        for sheet_name in xl_file.sheet_names:
            df = pd.read_excel(filepath, sheet_name=sheet_name)

            sheet_info = {
                'sheet_name': sheet_name,
                'rows': len(df),
                'columns': len(df.columns),
                'column_names': list(df.columns),
                'dtypes': {col: str(dtype) for col, dtype in df.dtypes.items()},
                'null_counts': df.isnull().sum().to_dict(),
                'sample_data': df.head(3).to_dict('records')
            }

            metadata['sheets'].append(sheet_info)

            logger.info(f"Sheet: {sheet_name}")
            logger.info(f"  Rows: {len(df)}, Columns: {len(df.columns)}")
            logger.info(f"  Columns: {', '.join(df.columns[:10])}{'...' if len(df.columns) > 10 else ''}")

        return metadata

    except Exception as e:
        logger.error(f"Failed to inspect {filepath.name}: {str(e)}")
        return {}


def export_to_csv(excel_path: Path, output_dir: Path):
    """
    Export all sheets from an Excel file to individual CSV files.

    Args:
        excel_path: Path to Excel file
        output_dir: Directory to save CSV files
    """
    try:
        xl_file = pd.ExcelFile(excel_path)
        base_name = excel_path.stem

        for sheet_name in xl_file.sheet_names:
            df = pd.read_excel(excel_path, sheet_name=sheet_name)

            # Clean sheet name for filename
            safe_sheet_name = sheet_name.replace(' ', '_').replace('/', '_')
            csv_filename = f"{base_name}_{safe_sheet_name}.csv"
            csv_path = output_dir / csv_filename

            df.to_csv(csv_path, index=False, encoding='utf-8')
            logger.info(f"Exported: {csv_filename} ({len(df)} rows)")

    except Exception as e:
        logger.error(f"Failed to export {excel_path.name} to CSV: {str(e)}")


def main():
    """Main data acquisition workflow"""
    logger.info("="*80)
    logger.info("LiveOnNY OPO Analytics - Data Acquisition")
    logger.info("="*80)

    # Download data files
    for source_key, source_info in DATA_SOURCES.items():
        destination = RAW_DATA_DIR / source_info['filename']

        # Skip if already exists
        if destination.exists():
            logger.info(f"File already exists: {source_info['filename']}")
        else:
            success = download_file(
                source_info['url'],
                destination,
                source_info['description']
            )

            if not success:
                logger.warning(f"Skipping {source_key} due to download failure")
                continue

        # Inspect the file
        logger.info(f"\nInspecting: {source_info['filename']}")
        metadata = inspect_excel_file(destination)

        # Export to CSV for easier SQL Server import
        logger.info(f"\nExporting to CSV format...")
        export_to_csv(destination, RAW_DATA_DIR)

    logger.info("\n" + "="*80)
    logger.info("Data acquisition complete")
    logger.info(f"Raw data location: {RAW_DATA_DIR}")
    logger.info("="*80)


if __name__ == '__main__':
    main()

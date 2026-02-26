# Power BI / Visualization Layer - LiveOnNY OPO Analytics

This folder contains the dashboard model definitions and an enhanced HTML dashboard generator that demonstrates interactive Power BI-style analytics with HRSA public data.

## Key files

| File | Purpose |
|---|---|
| `generate_visualizations.py` | Builds the enhanced dashboard HTML from processed monthly data |
| `output/LiveOnNY_Dashboard.html` | Generated interactive dashboard |
| `measures.dax` | DAX calculation examples |
| `data_model.json` | Star-schema model reference |

---

## What is new in this enhancement

The visualization flow now uses a larger processed dataset built by:

```bash
python3 src/build_enhanced_dataset.py
```

Then generates the dashboard:

```bash
python3 powerbi/generate_visualizations.py
```

### Enhanced visuals included

1. Annual trend and 3-year forecast (donors, transplants)
2. US choropleth map for state-level donor intensity
3. Organ-year transplant heatmap
4. State efficiency scatter (donors vs recipients, waitlist encoded)
5. POTR distribution by organ (box plots + threshold line)
6. Monthly seasonality profile
7. Top and bottom Kidney POTR comparison
8. Risk watchlist table for low POTR entities

---

## Running locally

```bash
# Build processed data (monthly-grain analytics layer)
python3 src/build_enhanced_dataset.py

# Generate dashboard HTML
python3 powerbi/generate_visualizations.py

# Serve output
python3 -m http.server 8888 --directory powerbi/output
# Open: http://localhost:8888/LiveOnNY_Dashboard.html
```

---

## Data note

The processed monthly dataset is generated deterministically from yearly HRSA public metrics to support higher-granularity trend analysis and richer visualization.

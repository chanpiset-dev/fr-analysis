# CPP Usage Analytics

Synthetic Streamlit prototype. Existing SQL unchanged. Four provisional SQL metrics are recomputed from summed numerators and denominators. Seasons: 25Su, 25Wi, 26Su, 26Wi; business codes and season windows are illustrative. Weekly snapshots 2025-04-28 to 2026-09-28.

```bash
cd dashboard
pip install -r requirements.txt
python generate_dummy_data.py
python -m pytest tests -q
streamlit run app.py
```

CSV generation is optional: app generates seeded data on startup. Includes 2×2 trend charts, season-dependent date bounds, population trends, exclusive four-category breakdown, and BU × snapshot heatmap. KPI totals count snapshot observations, not unique products across time. Multiple seasons are pooled by summing denominators and numerators. Nine tests reconstructed; execution of this reconstructed version and browser verification pending. Original ZIP is not copied byte-for-byte.

## Department analysis
Sidebar switches between business and department pages. Both use the same synthetic panel; department assignments are illustrative and stable by sales aggregation ID. Page 1 rolls up department-level components. Page 2 shows department × snapshot heatmap and period ranking with the selected metric. Existing season windows are unchanged. Browser execution not verified.

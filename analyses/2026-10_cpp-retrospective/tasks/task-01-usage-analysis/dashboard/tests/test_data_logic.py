import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import pandas as pd
from data_logic import generate,summarize,aggregate,METRICS,KEYS,DATE,CATEGORY_KEYS,DEPARTMENT

def test_seed(): assert generate().equals(generate())
def test_keys(): assert not summarize(generate()).duplicated(KEYS).any()
def test_business(): assert generate().bu_cd.nunique()==5
def test_seasons(): assert set(generate().yr_ssn)=={"25Su","25Wi","26Su","26Wi"}
def test_dates():
    p=generate()
    assert p[DATE].min()==pd.Timestamp("2025-04-28")
    assert p[DATE].max()==pd.Timestamp("2026-09-28")
    assert p[DATE].dt.dayofweek.eq(0).all()
def test_rates():
    y=aggregate(summarize(generate()),[])
    for m,(n,d) in METRICS.items(): assert y[m].iloc[0]==y[n].iloc[0]/y[d].iloc[0]
def test_partition():
    y=summarize(generate())
    assert y[[f"{k}_count" for k in CATEGORY_KEYS.values()]].sum(axis=1).equals(y.total_count)
    assert y[[f"{k}_plan_qty" for k in CATEGORY_KEYS.values()]].sum(axis=1).equals(y.total_plan_qty)
def test_heatmap():
    y=aggregate(summarize(generate()),["bu_cd",DATE])
    assert not y.duplicated(["bu_cd",DATE]).any()
def test_zero():
    p=generate().head(1).copy()
    p["has_order"]=False
    p["order_qty"]=0
    assert summarize(p)["発注あり・個数"].isna().all()

def test_original_definitions():
    p = pd.DataFrame({
        "bu_cd": ["B"] * 4, "yr_ssn": ["26Su"] * 4,
        DATE: [pd.Timestamp("2026-01-05")] * 4,
        "sls_sum_id": list("ABCD"), DEPARTMENT: ["MEN", "MEN", "WOMEN", "WOMEN"],
        "is_adjusted": [False, True, False, True],
        "has_order": [True, True, False, False],
        "plan_qty": [200, 400, 100, 300], "order_qty": [270, 80, 0, 0],
    })
    y = aggregate(summarize(p, by_department=True), []).iloc[0]
    assert y["全体・個数"] == 0.5
    assert y["発注あり・個数"] == 0.5
    assert y["全体・数量"] == 0.3
    assert y["発注あり・数量"] == 200 / 600
    p["order_qty"] = [1, 9999, 0, 0]
    assert aggregate(summarize(p), []).iloc[0]["発注あり・数量"] == 200 / 600

def test_department_rollup():
    p = generate()
    assert aggregate(summarize(p, by_department=True), []).equals(aggregate(summarize(p), []))

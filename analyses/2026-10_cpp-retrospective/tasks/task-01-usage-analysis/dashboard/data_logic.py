import numpy as np
import pandas as pd

DATE = "if_mt_oprn_date"
KEYS = ["bu_cd", "yr_ssn", DATE]
DEPARTMENT = "department_cd"
DEPARTMENTS = ["MEN", "WOMEN", "KIDS", "BABY", "OTHER"]
METRICS = {
    "発注あり・個数": ("utilized_count", "ordered_count"),
    "発注あり・数量": ("utilized_order_qty", "ordered_qty"),
    "全体・個数": ("utilized_count", "total_count"),
    "全体・数量": ("utilized_plan_qty", "total_plan_qty"),
}
def generate(seed=42):
    rng = np.random.default_rng(seed)
    rows = []
    for b in ["UQJP", "UQUS", "UQKR", "UQEU", "UQAU"]:
        for s, start, end in [
            ("25Su","2025-04-28","2025-09-29"),
            ("25Wi","2025-04-28","2026-03-30"),
            ("26Su","2025-09-29","2026-09-28"),
            ("26Wi","2026-04-06","2026-09-28")]:
            for t, d in enumerate(pd.date_range(start,end,freq="W-MON")):
                for i in range(16):
                    manual = rng.random() < .35
                    order = rng.random() < .65
                    q = int(rng.integers(100,5000))
                    rows.append((b,s,d,f"{s}-{i:03d}",manual,order,q,int(rng.integers(10,1000)) if order else 0))
    p = pd.DataFrame(rows,columns=KEYS+["sls_sum_id","plan_used","has_order","plan_qty","order_qty"])
    p[DEPARTMENT] = p.sls_sum_id.str.rsplit("-", n=1).str[-1].astype(int).map(lambda i: DEPARTMENTS[i % len(DEPARTMENTS)])
    p["is_utilized"] = ~p.plan_used & p.has_order
    return p

def summarize(p, by_department=False):
    if by_department and p[DEPARTMENT].isna().any():
        raise ValueError("Missing department")
    if p.duplicated(["bu_cd", "sls_sum_id", DATE]).any():
        raise ValueError("Duplicate sales aggregation snapshot")
    if p[["plan_used","has_order","is_utilized","plan_qty","order_qty"]].isna().any().any():
        raise ValueError("Missing required values")
    if not p.is_utilized.eq(~p.plan_used & p.has_order).all():
        raise ValueError("Inconsistent utilization flags")
    if (p[["plan_qty","order_qty"]] < 0).any().any():
        raise ValueError("Negative quantity")
    x=p.assign(total_count=1, ordered_count=p.has_order.astype(int),
        utilized_count=p.is_utilized.astype(int), unadjusted_count=(~p.plan_used).astype(int),
        total_plan_qty=p.plan_qty, unadjusted_plan_qty=p.plan_qty.where(~p.plan_used,0),
        utilized_plan_qty=p.plan_qty.where(p.is_utilized,0),
        ordered_qty=p.order_qty.where(p.has_order,0),
        utilized_order_qty=p.order_qty.where(p.is_utilized,0))
    return aggregate(x,KEYS + ([DEPARTMENT] if by_department else []))

def aggregate(x, keys):
    cols=["total_count","ordered_count","utilized_count","unadjusted_count","total_plan_qty","unadjusted_plan_qty","utilized_plan_qty","ordered_qty","utilized_order_qty"]
    y=x.groupby(keys,as_index=False)[cols].sum() if keys else pd.DataFrame([x[cols].sum()])
    for name,(n,d) in METRICS.items():
        y[name]=y[n].div(y[d].replace(0,np.nan))
    y["活用"]=y.utilized_count
    y["意思入れあり・発注あり"]=y.ordered_count-y.utilized_count
    y["意思入れなし・発注なし"]=y.unadjusted_count-y.utilized_count
    y["意思入れあり・発注なし"]=y.total_count-y.ordered_count-y.unadjusted_count+y.utilized_count
    return y

def heatmap_matrix(x, metric):
    y = aggregate(x, ["bu_cd", DATE])
    return y.pivot(index="bu_cd", columns=DATE, values=metric).reindex(
        columns=pd.date_range(y[DATE].min(), y[DATE].max(), freq="W-MON"))

import numpy as np
import pandas as pd

DATE = "if_mt_oprn_date"
KEYS = ["bu_cd", "yr_ssn", DATE]
METRICS = {
    "発注あり・個数": ("utilized_count", "ordered_count"),
    "発注あり・数量": ("utilized_order_qty", "ordered_qty"),
    "全体・個数": ("utilized_count", "total_count"),
    "全体・数量": ("utilized_plan_qty", "total_plan_qty"),
}
def generate(seed=42):
    rng = np.random.default_rng(seed)
    rows = []
    for b in ["JP", "US", "KR", "EU", "AU"]:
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
                    rows.append((b,s,d,i,manual,order,q,int(rng.integers(10,1000)) if order else 0))
    p = pd.DataFrame(rows,columns=KEYS+["sls_sum_id","plan_used","has_order","plan_qty","order_qty"])
    p["is_utilized"] = ~p.plan_used & p.has_order
    return p

def summarize(p):
    x=p.assign(total_count=1, ordered_count=p.has_order.astype(int),
        utilized_count=p.is_utilized.astype(int), unadjusted_count=(~p.plan_used).astype(int),
        total_plan_qty=p.plan_qty, unadjusted_plan_qty=p.plan_qty.where(~p.plan_used,0),
        utilized_plan_qty=p.plan_qty.where(p.is_utilized,0),
        ordered_qty=p.order_qty.where(p.has_order,0),
        utilized_order_qty=p.order_qty.where(p.is_utilized,0))
    return aggregate(x,KEYS)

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

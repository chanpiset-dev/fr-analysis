import streamlit as st
import plotly.express as px
import plotly.graph_objects as go
import pandas as pd
import numpy as np
from data_logic import generate, summarize, aggregate, METRICS, DATE, DEPARTMENT

st.set_page_config(page_title="CPP活用状況分析", layout="wide")
BG, PANEL, INK, MUTED, GRID = "#111b2c", "#1c293c", "#edf3fb", "#a4b5cb", "#34445a"
BUS = dict(zip(["UQJP","UQUS","UQKR","UQEU","UQAU"], ["#73b6f4","#52c5b2","#e4bc70","#b4a1e5","#df919f"]))
NAMES = dict(zip(METRICS, ["発注あり（個数ベース）","発注あり（数量ベース）","全体（個数ベース）","全体（数量ベース）"]))
LABELS = {"bu_cd":"事業","yr_ssn":"シーズン",DATE:"計画断面日",DEPARTMENT:"部門",
    "total_count":"全対象件数","ordered_count":"発注あり件数","utilized_count":"活用件数",
    "unadjusted_count":"意思入れなし件数","total_plan_qty":"全計画数量",
    "unadjusted_plan_qty":"意思入れなし計画数量","utilized_plan_qty":"活用計画数量",
    "ordered_qty":"全発注数量","utilized_order_qty":"活用発注数量", **NAMES}
CATS = ["活用","意思入れあり・発注あり","意思入れなし・発注なし","意思入れあり・発注なし"]
STATUS = dict(zip(CATS, ["#52c5b2","#e4bc70","#73b6f4","#8795aa"]))
st.markdown("""<style>
[data-testid="stMetric"] {background:#1c293c;border:1px solid #34445a;border-radius:10px;padding:16px;}
[data-testid="stMetricValue"] {font-variant-numeric:tabular-nums;color:#73b6f4;}
[data-testid="stMetricLabel"] {color:#a4b5cb;}
[data-testid="stSidebar"] h3 {color:#73b6f4;}
[data-testid="stHeadingWithActionElements"] h2 {font-size:1.65rem;}
[data-testid="stHeadingWithActionElements"] h3 {font-size:1.3rem;}
[data-testid="stVerticalBlock"] {gap:0.85rem;}
</style>""", unsafe_allow_html=True)

@st.cache_data
def load():
    return summarize(generate(), by_department=True)

def chart(fig, height=330, percent=False):
    fig.update_layout(template="plotly_dark", paper_bgcolor=PANEL, plot_bgcolor=PANEL,
        font=dict(color=INK,size=14), height=height, margin=dict(l=30,r=30,t=48,b=38),
        legend=dict(orientation="h",y=1.02,yanchor="bottom",title_text="",font=dict(size=12)),
        hoverlabel=dict(bgcolor=PANEL,font_color=INK))
    fig.update_xaxes(gridcolor=GRID,tickfont=dict(size=12,color=MUTED),automargin=True)
    if any(pd.api.types.is_datetime64_any_dtype(pd.Series(trace.x)) for trace in fig.data if getattr(trace,"x",None) is not None):
        values=sorted({pd.Timestamp(v) for trace in fig.data if getattr(trace,"x",None) is not None for v in trace.x})
        fig.update_xaxes(tickformat="%y/%m/%d",tickmode="array",tickvals=values[::max(1,(len(values)+9)//10)])
    fig.update_yaxes(gridcolor=GRID,tickfont=dict(size=12,color=MUTED),automargin=True)
    if percent:
        fig.update_yaxes(range=[0,1],tickformat=".0%")
    st.plotly_chart(fig,use_container_width=True,config={"displaylogo":False,"displayModeBar":False})

def metric_choice(key):
    return st.selectbox("活用率指標",list(METRICS),format_func=NAMES.get,key=key)

def detail(frame, filename):
    with st.expander("集計明細・CSVダウンロード"):
        display = frame.rename(columns=LABELS).copy()
        if LABELS[DATE] in display:
            display[LABELS[DATE]]=pd.to_datetime(display[LABELS[DATE]]).dt.strftime("%Y/%m/%d")
        cfg = {label:st.column_config.NumberColumn(label,format="percent") for label in NAMES.values()}
        st.dataframe(display,use_container_width=True,hide_index=True,column_config=cfg)
        st.download_button("CSVをダウンロード",display.to_csv(index=False).encode("utf-8-sig"),filename)

def number_mode(key, columns, cells):
    mode=st.radio("数値表示",["自動","表示","非表示"],horizontal=True,key=key)
    return mode=="表示" or (mode=="自動" and columns<=26 and cells<=260)

def heatmap(x, dimension, m, key):
    n,d = METRICS[m]
    y = aggregate(x,[dimension,DATE])
    weeks = pd.date_range(y[DATE].min(),y[DATE].max(),freq="W-MON")
    h = y.pivot(index=dimension,columns=DATE,values=m).reindex(columns=weeks)
    def matrix(col):
        return y.pivot(index=dimension,columns=DATE,values=col).reindex(index=h.index,columns=weeks).values
    show = number_mode(key,len(weeks),h.size)
    z=h.values
    fig=go.Figure(go.Heatmap(z=np.where(np.isnan(z),1,np.nan),x=weeks,y=h.index,
        colorscale=[[0,"#596477"],[1,"#596477"]],showscale=False,hoverinfo="skip"))
    fig.add_trace(go.Heatmap(z=z,x=weeks,y=h.index,zmin=0,zmax=1,
        colorscale=[[0,"#e0efff"],[.5,"#629bd0"],[1,"#123e73"]],
        colorbar=dict(tickformat=".0%",title="活用率"),xgap=1,ygap=1,
        customdata=np.stack([matrix(n),matrix(d)],axis=-1),
        hovertemplate=LABELS[dimension]+": %{y}<br>断面: %{x|%Y/%m/%d}<br>活用率: %{z:.1%}<br>"+LABELS[n]+": %{customdata[0]:,.0f}<br>"+LABELS[d]+": %{customdata[1]:,.0f}<extra></extra>"))
    if show:
        for i,row in enumerate(z):
            for j,v in enumerate(row):
                if np.isfinite(v):
                    fig.add_annotation(x=weeks[j],y=h.index[i],text=f"{v:.0%}",showarrow=False,
                        font=dict(size=11 if len(weeks)<=16 else 9,color=BG if v<.6 else INK))
    fig.update_xaxes(title="計画断面",tickformat="%y/%m/%d",nticks=min(12,len(weeks)))
    fig.update_yaxes(title=LABELS[dimension],autorange="reversed")
    chart(fig,height=max(300,100+len(h)*43))
    if np.isnan(z).any():
        st.caption("灰色：データなし、または分母がゼロ。")

st.title("CPP活用状況分析")
st.caption("サンプルデータ")
st.sidebar.markdown("### 分析メニュー")
if "analysis_page" not in st.session_state:
    st.session_state.analysis_page = "事業別分析"
for name in ["事業別分析","部門別分析"]:
    if st.sidebar.button(name, key="nav_"+name, use_container_width=True,
                         type="primary" if st.session_state.analysis_page==name else "secondary"):
        st.session_state.analysis_page=name
        st.rerun()
page=st.session_state.analysis_page
x=load()
st.sidebar.header("絞り込み")
b=st.sidebar.multiselect("事業",sorted(x.bu_cd.unique()),default=sorted(x.bu_cd.unique()))
s=st.sidebar.multiselect("シーズン",sorted(x.yr_ssn.unique()),default=["26Su"])
x=x[x.bu_cd.isin(b)&x.yr_ssn.isin(s)]
if x.empty:
    st.info("事業とシーズンを選択してください。")
    st.stop()
lo,hi=x[DATE].min().date(),x[DATE].max().date()
dates=st.sidebar.date_input("計画断面日",(lo,hi),min_value=lo,max_value=hi,key=f"dates-{lo}-{hi}")
if len(dates)!=2:
    st.stop()
x=x[x[DATE].dt.date.between(*dates)]
if x.empty:
    st.info("対象データなし")
    st.stop()
st.header(page)
st.caption(f"事業：{'、'.join(b)} ｜ シーズン：{'、'.join(s)} ｜ 計画断面：{dates[0]:%Y/%m/%d} ～ {dates[1]:%Y/%m/%d}")
st.markdown("**:green[活用]：意思入れなし、かつ発注あり**")
with st.expander("活用率の定義"):
    for m,(n,d) in METRICS.items():
        st.markdown(f"**{NAMES[m]}**：{LABELS[n]} / {LABELS[d]}")
    st.caption("件数は販売集約×計画断面の延べ件数。複数断面・事業・シーズンの活用率は分子・分母をそれぞれ合算して算出。")

if page=="部門別分析":
    scope=st.segmented_control("集計対象",["発注あり","全体"],default="発注あり",key="department_scope") or "発注あり"
    metrics=[m for m in METRICS if m.startswith(scope)]
    rank=aggregate(x,[DEPARTMENT])
    for c,m in zip(st.columns(2),metrics):
        valid=rank.dropna(subset=[m]).sort_values(m,ascending=False)
        n,d=METRICS[m]
        if valid.empty:
            c.metric(NAMES[m]+"・最高","—")
        else:
            top=valid.iloc[0]
            tied=valid.loc[valid[m].eq(top[m]),DEPARTMENT].astype(str)
            c.metric(NAMES[m]+"・最高",f"{top[m]:.1%}")
            c.caption("、".join(tied)+f" ｜ {top[n]:,.0f} / {top[d]:,.0f} "+("件" if "個数" in m else "点"))
    st.subheader("部門別ランキング（選択期間全体）")
    for c,m in zip(st.columns(2),metrics):
        with c:
            n,d=METRICS[m]
            ordered=rank.sort_values(m,ascending=False,na_position="last")
            st.markdown("**"+NAMES[m]+"**")
            fig=px.bar(ordered,x=m,y=DEPARTMENT,orientation="h",hover_data=[n,d],labels=LABELS,
                text=ordered[m].map(lambda v:f"{v:.1%}" if pd.notna(v) else ""),
                color_discrete_sequence=["#73b6f4" if "個数" in m else "#52c5b2"])
            fig.update_traces(textposition="auto",textfont_size=13)
            fig.update_yaxes(autorange="reversed",title=None,showgrid=False)
            fig.update_xaxes(range=[0,1],tickformat=".0%",title=None)
            chart(fig)
    fields=list(dict.fromkeys([DEPARTMENT]+[col for m in METRICS for col in [m,*METRICS[m]]]))
    st.dataframe(rank.sort_values(metrics[0],ascending=False)[fields].rename(columns=LABELS),
        hide_index=True,use_container_width=True,column_config={NAMES[m]:st.column_config.NumberColumn(format="percent") for m in METRICS})
    st.subheader("部門 × 計画断面")
    m=metric_choice("department_heat_metric")
    heatmap(x,DEPARTMENT,m,"department_labels")
    detail(x,"department_summary.csv")
    st.stop()

x=aggregate(x,["bu_cd","yr_ssn",DATE])
k=aggregate(x,[]).iloc[0]
st.subheader("選択期間全体の活用率")
for c,m in zip(st.columns(4),METRICS):
    n,d=METRICS[m]
    c.metric(NAMES[m],f"{k[m]:.1%}" if pd.notna(k[m]) else "—")
    c.caption(f"{k[n]:,.0f} / {k[d]:,.0f} {'件' if '個数' in m else '点'}")
trend=aggregate(x,[DATE,"bu_cd"])
st.subheader("活用率の推移")
for i in range(0,4,2):
    for c,m in zip(st.columns(2),list(METRICS)[i:i+2]):
        with c:
            st.markdown("**"+NAMES[m]+"**")
            fig=px.line(trend,x=DATE,y=m,color="bu_cd",labels=LABELS,color_discrete_map=BUS,markers=True)
            fig.update_traces(marker_size=4)
            chart(fig,percent=True)
w=aggregate(x,[DATE])
st.subheader("対象規模の推移")
basis=st.segmented_control("表示基準",["個数ベース","数量ベース"],default="個数ベース",key="population_basis") or "個数ベース"
fields=["total_count","ordered_count","utilized_count"] if basis=="個数ベース" else ["total_plan_qty","ordered_qty","utilized_plan_qty","utilized_order_qty"]
fig=px.line(w.rename(columns=LABELS),x=LABELS[DATE],y=[LABELS[c] for c in fields],
    labels={"value":"件数" if basis=="個数ベース" else "数量（点）","variable":"区分"},
    color_discrete_sequence=["#a4b5cb","#73b6f4","#52c5b2","#e4bc70"])
chart(fig)
if basis=="数量ベース":
    st.caption("計画数量と発注数量は異なる数量です。大小関係は保証されません。")

st.subheader("活用・非活用の内訳")
basis=st.segmented_control("表示基準",["個数ベース","数量ベース"],default="個数ベース",key="composition_basis") or "個数ベース"
if basis=="個数ベース":
    amounts=w.set_index(DATE)[CATS]
    unit="件"
else:
    # The four plan-quantity categories cannot be recovered from existing summary totals.
    # Derive only this presentation breakdown from the same underlying sample rows.
    raw=generate()
    raw=raw[raw.bu_cd.isin(b)&raw.yr_ssn.isin(s)&raw[DATE].dt.date.between(*dates)]
    category=np.select([raw.is_utilized,raw.plan_used & raw.has_order,~raw.plan_used & ~raw.has_order],CATS[:3],default=CATS[3])
    amounts=raw.assign(category=category).pivot_table(index=DATE,columns="category",values="plan_qty",aggfunc="sum",fill_value=0).reindex(columns=CATS,fill_value=0)
    unit="点"
shares=amounts.div(amounts.sum(axis=1).replace(0,np.nan),axis=0)
show=number_mode("composition_labels",len(shares),shares.size)
fig=go.Figure()
for cat in CATS:
    vals=shares[cat]
    fig.add_bar(x=shares.index,y=vals,name=cat,marker_color=STATUS[cat],
        customdata=amounts[cat],text=[f"{v:.0%}" if show and pd.notna(v) and v>=.05 else "" for v in vals],
        textposition="inside",textfont=dict(color=BG,size=10),
        hovertemplate=cat+"<br>断面: %{x|%Y/%m/%d}<br>割合: %{y:.1%}<br>"+("件数" if unit=="件" else "計画数量")+": %{customdata:,.0f} "+unit+"<extra></extra>")
fig.update_layout(barmode="stack",uniformtext_minsize=9,uniformtext_mode="hide",legend_traceorder="normal")
fig.update_yaxes(title="割合")
chart(fig,percent=True)
st.caption("分母：各断面の"+("全対象件数" if unit=="件" else "全計画数量"))
st.subheader("事業 × 計画断面")
m=metric_choice("business_metric")
heatmap(x,"bu_cd",m,"business_labels")
st.subheader("事業・シーズン比較")
scope=st.segmented_control("集計対象",["発注あり","全体"],default="発注あり",key="business_comparison_scope") or "発注あり"
c=aggregate(x,["bu_cd","yr_ssn"])
metrics=[m for m in METRICS if m.startswith(scope)]
for col,m in zip(st.columns(2),metrics):
    with col:
        st.markdown("**"+NAMES[m]+"**")
        n,d=METRICS[m]
        fig=px.bar(c,x="bu_cd",y=m,color="yr_ssn",barmode="group",labels=LABELS,hover_data=[n,d],
            text=c[m].map(lambda v:f"{v:.1%}" if pd.notna(v) else ""),color_discrete_sequence=list(BUS.values()))
        fig.update_traces(textposition="auto",textfont_size=13)
        fig.update_yaxes(title="活用率")
        chart(fig,percent=True)
detail(x,"usage_summary.csv")

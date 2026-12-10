import streamlit as st
import plotly.express as px
from data_logic import generate,summarize,aggregate,METRICS,DATE,heatmap_matrix,DEPARTMENT

st.set_page_config(page_title="CPP Usage Analytics",layout="wide")
st.title("CPP Usage Analytics")
st.caption("合成データ・暫定SQL指標。実績ではありません。")
@st.cache_data
def load():
    return summarize(generate(), by_department=True)
page = st.sidebar.radio("分析ページ", ["事業別分析", "部門別分析"])
x=load()
b=st.sidebar.multiselect("事業",sorted(x.bu_cd.unique()),default=sorted(x.bu_cd.unique()))
s=st.sidebar.multiselect("イヤーシーズン",sorted(x.yr_ssn.unique()),default=["26Su"])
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
if page == "部門別分析":
    import plotly.graph_objects as go
    import pandas as pd
    st.header("部門別分析")
    m = st.sidebar.selectbox("活用率指標", list(METRICS), key="department_metric")
    n, d = METRICS[m]
    y = aggregate(x, [DEPARTMENT, DATE])
    weeks = pd.date_range(y[DATE].min(), y[DATE].max(), freq="W-MON")
    h = y.pivot(index=DEPARTMENT, columns=DATE, values=m).reindex(columns=weeks)
    numer = y.pivot(index=DEPARTMENT, columns=DATE, values=n).reindex(index=h.index, columns=weeks)
    denom = y.pivot(index=DEPARTMENT, columns=DATE, values=d).reindex(index=h.index, columns=weeks)
    import numpy as np
    fig = go.Figure(go.Heatmap(z=h.values, x=h.columns, y=h.index,
        customdata=np.stack([numer.values, denom.values], axis=-1),
        zmin=0, zmax=1, colorscale="Blues", colorbar=dict(tickformat=".0%"),
        hovertemplate="部門: %{y}<br>断面: %{x|%Y-%m-%d}<br>活用率: %{z:.1%}<br>分子: %{customdata[0]:,.0f}<br>分母: %{customdata[1]:,.0f}<extra></extra>"))
    fig.update_layout(xaxis_title="計画断面", yaxis_title="部門", height=420)
    st.plotly_chart(fig, use_container_width=True)
    st.caption("空白はデータなし、または分母ゼロ。複数事業・シーズンは分子と分母を合算。")
    st.subheader("部門別ランキング（選択期間全体）")
    rank = aggregate(x, [DEPARTMENT]).sort_values(m, ascending=False, na_position="last")
    fig = px.bar(rank, x=m, y=DEPARTMENT, orientation="h", hover_data=[n,d], labels={DEPARTMENT:"部門"})
    fig.update_yaxes(autorange="reversed")
    fig.update_xaxes(range=[0,1], tickformat=".0%")
    st.plotly_chart(fig, use_container_width=True)
    st.dataframe(rank[[DEPARTMENT,m,n,d]], use_container_width=True)
    st.stop()
# Page 1: preserve existing business-level input grain.
x = aggregate(x, ["bu_cd", "yr_ssn", DATE])
k=aggregate(x,[]).iloc[0]
for c,m in zip(st.columns(4),METRICS):
    c.metric(m,f"{k[m]:.1%}" if k[m]==k[m] else "—")
trend=aggregate(x,[DATE,"bu_cd"])
st.subheader("活用率の推移")
for i in range(0,4,2):
    for c,m in zip(st.columns(2),list(METRICS)[i:i+2]):
        fig=px.line(trend,x=DATE,y=m,color="bu_cd",title=m,color_discrete_map={"UQJP":"#3978b9","UQUS":"#15988b","UQKR":"#c18b35","UQEU":"#8269ae","UQAU":"#a65b65"})
        fig.update_yaxes(range=[0,1],tickformat=".0%")
        c.plotly_chart(fig,use_container_width=True)
w=aggregate(x,[DATE])
st.subheader("母集団の推移")
st.plotly_chart(px.line(w,x=DATE,y=["total_count","ordered_count","utilized_count"],labels={"value":"件数","variable":"区分"}),use_container_width=True)
st.subheader("活用・非活用の内訳")
cats=["活用","意思入れあり・発注あり","意思入れなし・発注なし","意思入れあり・発注なし"]
st.plotly_chart(px.bar(w,x=DATE,y=cats,barmode="stack",labels={"value":"件数","variable":"区分"},color_discrete_sequence=["#15988b","#c18b35","#3978b9","#a9adb5"]),use_container_width=True)
st.subheader("事業 × 計画断面")
m=st.selectbox("指標",list(METRICS))
h=heatmap_matrix(x,m)
fig=px.imshow(h,zmin=0,zmax=1,aspect="auto",color_continuous_scale="Blues")
fig.update_coloraxes(colorbar_tickformat=".0%")
st.plotly_chart(fig,use_container_width=True)
comparison, detail, definitions = st.tabs(["事業・シーズン比較","集計明細","指標定義"])
with comparison:
    c = aggregate(x, ["bu_cd","yr_ssn"])
    st.plotly_chart(px.bar(c,x="bu_cd",y=m,color="yr_ssn",barmode="group"),use_container_width=True)
with detail:
    st.dataframe(x,use_container_width=True)
    st.download_button("CSV",x.to_csv(index=False),"usage_summary.csv")
with definitions:
    st.caption("活用 = 意思入れなし AND 発注あり。複数断面の件数は断面別観測数。")
    for label,(n,d) in METRICS.items():
        st.write(label, n + " / " + d)


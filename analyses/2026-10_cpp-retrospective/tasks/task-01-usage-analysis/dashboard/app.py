import streamlit as st
import plotly.express as px
from data_logic import generate,summarize,aggregate,METRICS,DATE

st.set_page_config(page_title="CPP Usage Analytics",layout="wide")
st.title("CPP Usage Analytics")
st.caption("合成データ・暫定SQL指標。実績ではありません。")
@st.cache_data
def load():
    return summarize(generate())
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
k=aggregate(x,[]).iloc[0]
for c,m in zip(st.columns(4),METRICS):
    c.metric(m,f"{k[m]:.1%}" if k[m]==k[m] else "—")
trend=aggregate(x,[DATE,"bu_cd"])
st.subheader("活用率の推移")
for i in range(0,4,2):
    for c,m in zip(st.columns(2),list(METRICS)[i:i+2]):
        fig=px.line(trend,x=DATE,y=m,color="bu_cd",title=m)
        fig.update_yaxes(range=[0,1],tickformat=".0%")
        c.plotly_chart(fig,use_container_width=True)
w=aggregate(x,[DATE])
st.subheader("母集団の推移")
st.plotly_chart(px.line(w,x=DATE,y=["total_count","ordered_count","utilized_count"]),use_container_width=True)
st.subheader("活用・非活用の内訳")
cats=["活用","意思入れあり・発注あり","意思入れなし・発注なし","意思入れあり・発注なし"]
st.plotly_chart(px.bar(w,x=DATE,y=cats,barmode="stack"),use_container_width=True)
st.subheader("事業 × 計画断面")
m=st.selectbox("指標",list(METRICS))
h=trend.pivot(index="bu_cd",columns=DATE,values=m)
fig=px.imshow(h,zmin=0,zmax=1,aspect="auto",color_continuous_scale="Blues")
fig.update_coloraxes(colorbar_tickformat=".0%")
st.plotly_chart(fig,use_container_width=True)
st.subheader("集計明細")
st.dataframe(x,use_container_width=True)
st.download_button("CSV",x.to_csv(index=False),"usage_summary.csv")

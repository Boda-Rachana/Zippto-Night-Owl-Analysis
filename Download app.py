import streamlit as st
import pandas as pd
import numpy as np

st.set_page_config(page_title="Zippto Night Owl", layout="wide")
st.title("Zippto Night Owl | Business Dashboard")
st.caption("Delivered orders only • Times in IST • Night 00:00-03:59 • Since 28 Sep 2026")

@st.cache_data
def load_data():
    data = pd.read_csv("zippto_orders_with_margin.csv.gz",compression="gzip",parse_dates=["created_at_ist"])
    assignments = pd.read_csv("experiment_assignment.csv", usecols=["customer_id", "experiment_group"])
    if "experiment_group" not in data.columns:
        data = data.merge(assignments, on="customer_id", how="left", validate="many_to_one")
    required = ["order_id", "city_clean", "hour_band", "gmv", "net_gmv", "contribution_margin", "created_at_ist", "customer_id", "delivered_minutes", "promised_minutes", "experiment_group"]
    absent = sorted(set(required) - set(data.columns))
    if absent:
        raise ValueError(f"Missing columns: {absent}. Use the Step 4 exported margin dataset.")
    if data.order_id.duplicated().any():
        raise ValueError("Duplicate delivered order IDs detected in margin data.")
    if data.experiment_group.isna().any():
        raise ValueError("Some orders have no experiment assignment.")
    data = data.loc[data.created_at_ist >= pd.Timestamp("2026-09-28")].copy()
    data["week"] = ((data.created_at_ist - pd.Timestamp("2026-09-28")).dt.days // 7 + 1).astype(int)
    data["on_time"] = data.delivered_minutes <= data.promised_minutes
    data["date"] = data.created_at_ist.dt.date
    return data

try:
    data = load_data()
except Exception as err:
    st.error(f"Cannot load dashboard data: {err}")
    st.stop()

st.sidebar.header("Filters")
cities = st.sidebar.multiselect("City", sorted(data.city_clean.unique()), default=sorted(data.city_clean.unique()))
bands = st.sidebar.multiselect("Hour band", ["Day", "Night"], default=["Day", "Night"])
weeks = st.sidebar.multiselect("Week since launch", sorted(data.week.unique()), default=sorted(data.week.unique()))
groups = st.sidebar.multiselect("Experiment group", sorted(data.experiment_group.unique()), default=sorted(data.experiment_group.unique()))
filtered = data.loc[data.city_clean.isin(cities) & data.hour_band.isin(bands) & data.week.isin(weeks) & data.experiment_group.isin(groups)].copy()
if filtered.empty:
    st.warning("No orders match the selected filters. Adjust your selections.")
    st.stop()

repeat_counts = filtered.groupby("customer_id").size()
repeat_rate = 100 * repeat_counts.ge(2).mean() if len(repeat_counts) else 0
# Repeat rate here means 2+ orders among customers with selected orders; for night repeat select Night only.
metrics = {
    "Delivered orders": f"{len(filtered):,}",
    "Net GMV": f"₹{filtered.net_gmv.sum():,.0f}",
    "AOV (gross GMV)": f"₹{filtered.gmv.mean():,.2f}",
    "CM / order": f"₹{filtered.contribution_margin.mean():,.2f}",
    "Repeat rate": f"{repeat_rate:.1f}%",
    "On-time delivery": f"{100 * filtered.on_time.mean():.1f}%",
}
row1 = st.columns(3)
row2 = st.columns(3)
for (name, value), column in zip(metrics.items(), row1 + row2):
    column.metric(name, value)
st.caption("Repeat: share of customers with ≥2 delivered orders within the current filter. For the assignment's night repeat rate, filter to Night and all weeks.")
st.caption("CM/order is the mean of store-night-allocated order contribution. Filtering does not reallocate fixed costs; filtered total margin is not a standalone P&L for the selected subset.")

left, right = st.columns(2)
with left:
    st.subheader("Orders by week and hour band")
    weekly = filtered.groupby(["week", "hour_band"]).size().unstack(fill_value=0)
    st.bar_chart(weekly)
with right:
    st.subheader("Contribution margin / order by city")
    city_margin = filtered.groupby("city_clean").contribution_margin.mean().sort_values()
    st.bar_chart(city_margin)

left, right = st.columns(2)
with left:
    st.subheader("Order count by hour (IST)")
    by_hour = filtered.groupby(filtered.created_at_ist.dt.hour).size().reindex(range(24), fill_value=0)
    by_hour.index.name = "IST hour"
    st.line_chart(by_hour)
with right:
    st.subheader("Experiment group comparison (selected orders)")
    exp = filtered.groupby("experiment_group").agg(
        orders=("order_id", "size"), aov=("gmv", "mean"),
        margin_per_order=("contribution_margin", "mean"), net_gmv=("net_gmv", "sum"))
    st.dataframe(exp.style.format({"aov": "₹{:,.2f}", "margin_per_order": "₹{:,.2f}", "net_gmv": "₹{:,.2f}"}), use_container_width=True)
    st.caption("This comparison is conditional on ordering, not the intent-to-treat experiment estimate. See the A/B analysis notebook for per-assigned-user metrics and CIs.")

st.subheader("Drill-down: city / week / hour band")
drill = filtered.groupby(["city_clean", "week", "hour_band"], as_index=False).agg(
    orders=("order_id", "size"), gross_gmv=("gmv", "sum"), net_gmv=("net_gmv", "sum"),
    aov=("gmv", "mean"), margin_total=("contribution_margin", "sum"),
    margin_per_order=("contribution_margin", "mean"), on_time_pct=("on_time", "mean"))
drill["on_time_pct"] *= 100
st.dataframe(drill.round(2), use_container_width=True, hide_index=True)
with st.expander("See filtered delivered orders"):
    cols = ["order_id", "created_at_ist", "city_clean", "hour_band", "experiment_group", "gmv", "net_gmv", "contribution_margin", "on_time"]
    st.dataframe(filtered[cols].sort_values("created_at_ist", ascending=False), use_container_width=True, hide_index=True)

st.download_button("Download filtered orders as CSV", filtered.to_csv(index=False).encode("utf-8"), "zippto_filtered_orders.csv", mime="text/csv")
st.caption("Source: Zippto Night Owl v1.1; cleaning and cost assumptions documented in the accompanying notebook.")

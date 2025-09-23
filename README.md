# SQL-Based Customer Segmentation and KPI Rollup

This project implements a SQL workflow to segment customers based on recent activity and compute daily performance metrics.

---

## Goal

The goal is to classify users into meaningful behavioral segments—such as **New Customer**, **Loyal**, **Champion**, **Churned**, etc.—based on their **purchase activity across rolling time windows** (30, 90, and 91+ days). Then, it aggregates key business metrics (GMV, orders, costs) by segment and day to enable strategic decision-making.

---

## What It Does

- Builds customer segments based on order recency and frequency
- Aggregates KPIs by `segment`, `overall_segment` (active vs inactive), and `dateid`
- Supports classification logic like:
  - **New Customer**: 1st order in last 30 days
  - **Loyal / Engaged / Champion**: based on # of recent repeat orders
  - **Lapsed / Churned**: inactivity windows with lifetime context
- Calculates metrics including:
  - GMV
  - Order count
  - Organic order share
  - Total, marketing, voucher, and promotional costs

---

## Technologies

- T-SQL (SQL Server syntax)
- Temp tables & set-based operations
- Optional stored procedure version for reusability
- Designed for performance and clarity

---

## Use Cases

- User lifecycle analysis
- Marketing and re-engagement strategy
- Cohort tracking over time
- KPI dashboards by segment

---

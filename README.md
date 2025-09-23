# Portfolio

Customer Segmentation & KPI Rollup (SQL)

This repo contains a T‑SQL workflow that classifies users into behavioral segments over rolling time windows (30 / 90 / 91+ days) and produces daily KPI rollups (GMV, orders, organic orders, costs). It’s designed to be easy to read, runnable on a small demo dataset, and extensible for production.

What it does

Builds user segments based on recent ordering activity:

New Customer — first order in last 30 days

Engaged — 1 repeat order in last 30 days

Loyal — 2–3 repeat orders in last 30 days

Champion — ≥4 repeat orders in last 30 days

Lapsed — orders in 31–90 days ago (and >1 lifetime order)

Churned — only historical orders 91+ days ago (and >1 lifetime order)

In-Active NC — only one lifetime order outside the recent windows

Maps segments → overview buckets: Active vs In-Active.

Aggregates KPIs by dateid × segment × overview_segment: GMV, orders, organic_orders, total_cost, marketing_cost, voucher_cost, jetmart_promotion_cost.

Files

sample_data.sql — creates minimal demo tables (Jet, JetUnitedSales, optional vwDateAll) and inserts sample rows.

segmentation.sql — the core logic (temp tables, windows, unions, daily rollup).
Optional: you can use the provided stored‑procedure skeleton if you prefer a parameterized version.

If you used the stored‑procedure version from the chat, save it as dbo.BuildUserSegments.sql.

Data model (minimal)

Jet (orders / line items):

user_id, order_id, o_CreatedDateId (INT yyyymmdd), OrderRN (1 = first order), DigiStatus (70 = completed),
GMV, discount, voucher_discount, voucher_code_id (−1 = organic), businestypeid.

JetUnitedSales (for lifetime counts):

same keys as Jet (subset is fine), used to compute lifetime orders up to a given day.

vwDateAll (optional): calendar helper if you want monthly rollups.

How to run (quick start)

Create sample data

-- Run first
:r sample_data.sql


Set the as‑of date (matches the sample)

DECLARE @ddd DATETIME = CAST('20220823' AS DATETIME);


Run the segmentation script

-- temp-table version
:r segmentation.sql

-- or, if using the stored procedure version:
EXEC dbo.BuildUserSegments @as_of_date = '2022-08-23', @days_back = 0;


See the results

SELECT * FROM #seg ORDER BY dateid, overview_segment, segment;


Expected columns:

dateid | segment | overview_segment | gmv | orders | organic_orders | total_cost | marketing_cost | voucher_cost | jetmart_promotion_cost

Key logic & windows

30‑day window (D−31 to D−2):

OrderRN = 1 ⇒ New Customer

OrderRN <> 1 ⇒ bucket by number of repeat orders:

Engaged (1), Loyal (2–3), Champion (≥4)

90‑day window (D−91 to D−32): users not seen in 30‑day sets

lifetime_orders = 1 ⇒ In-Active NC

lifetime_orders > 1 ⇒ Lapsed

Before 90 days (<= D−92): users not seen in 30/90 sets

lifetime_orders = 1 ⇒ In-Active NC

lifetime_orders > 1 ⇒ Churned

Overview mapping

Active: Champion, Loyal, Engaged, New Customer, and users with no segment but activity that day

In-Active: Lapsed, Churned, In-Active NC

KPIs

Computed per dateid × user_id, then rolled up:

GMV: SUM(GMV)

Orders: distinct order_id

Organic orders: distinct order_id where voucher_code_id = -1

Total cost: SUM(discount)

Marketing cost: SUM(CASE WHEN businestypeid <> 1 THEN voucher_discount ELSE discount END)

Voucher cost: SUM(voucher_discount)

JetMart promo cost: marketing_cost - voucher_cost

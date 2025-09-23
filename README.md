# Customer Segmentation & KPI Rollup (SQL)

This project classifies users into behavioral **segments** over rolling windows (30 / 90 / 91+ days) and produces **daily KPI rollups** (GMV, orders, organic orders, and cost breakdowns). It’s written in T‑SQL and ships with runnable sample data.

---

## ✨ Features

- **Behavioral Segments**
  - `New Customer` — first order in last 30 days  
  - `Engaged` — 1 repeat order in last 30 days  
  - `Loyal` — 2–3 repeat orders in last 30 days  
  - `Champion` — ≥4 repeat orders in last 30 days  
  - `Lapsed` — activity 31–90 days ago (and >1 lifetime order)  
  - `Churned` — only historical activity 91+ days ago (and >1 lifetime order)  
  - `In-Active NC` — only one lifetime order outside recent windows
- **Overview buckets**: `Active` vs `In-Active`
- **KPI rollups** by `dateid × segment × overview_segment`:
  - `gmv`, `orders`, `organic_orders`, `total_cost`, `marketing_cost`, `voucher_cost`, `jetmart_promotion_cost`

---

## 📁 Files

- `sample_data.sql` – creates demo tables and inserts sample rows.
- `segmentation.sql` – core logic (temp tables, windows, unions, daily rollup).
- *(Optional)* `dbo.BuildUserSegments.sql` – stored‑procedure version with parameters.

---

## 🗃️ Minimal Data Model

**Jet** (orders or order‑level facts)
- `user_id INT`, `order_id INT`, `o_CreatedDateId INT (yyyymmdd)`, `OrderRN INT` (1 = first order), `DigiStatus INT` (e.g., 70 = completed),
  `GMV FLOAT`, `discount FLOAT`, `voucher_discount FLOAT`, `voucher_code_id INT` (−1 = organic), `businestypeid INT`.

**JetUnitedSales** (for lifetime counts)
- Same keys as `Jet` are sufficient; used to compute lifetime orders up to a given day.

**vwDateAll** *(optional)*
- Calendar helper if you want month/week rollups.

---

## 🚀 Quick Start

> Assumes SQL Server or a T‑SQL‑compatible engine.

1) **Create sample data**

```sql
-- sample_data.sql
DROP TABLE IF EXISTS Jet;
CREATE TABLE Jet (
    user_id INT,
    order_id INT,
    o_CreatedDateId INT,
    OrderRN INT,
    DigiStatus INT,
    GMV FLOAT,
    discount FLOAT,
    voucher_discount FLOAT,
    voucher_code_id INT,
    businestypeid INT
);

INSERT INTO Jet VALUES
-- User 1: 1 order in past 30 days → New Customer
(1, 101, 20220815, 1, 70, 100, 10, 5, -1, 1),

-- User 2: 2 orders in past 30 days → Loyal
(2, 201, 20220810, 2, 70, 120, 15, 10, 10, 2),
(2, 202, 20220812, 2, 70, 130, 20, 10, 20, 2),

-- User 3: 1 order in 31–90 days ago → Lapsed
(3, 301, 20220710, 2, 70, 200, 25, 10, 5, 2),

-- User 4: 1 order 91+ days ago → Churned
(4, 401, 20220601, 2, 70, 150, 15, 5, 5, 2),

-- User 5: 4 orders in 30 days → Champion
(5, 501, 20220805, 2, 70, 110, 10, 2, -1, 1),
(5, 502, 20220806, 2, 70, 120, 5, 2, -1, 1),
(5, 503, 20220807, 2, 70, 130, 10, 5, -1, 1),
(5, 504, 20220808, 2, 70, 140, 15, 6, -1, 1),

-- User 6: a recent repeat order (not NC)
(6, 601, 20220813, 2, 70, 105, 7, 3, -1, 1);

DROP TABLE IF EXISTS JetUnitedSales;
CREATE TABLE JetUnitedSales (
    user_id INT,
    order_id INT,
    o_CreatedDateId INT,
    DigiStatus INT
);

INSERT INTO JetUnitedSales
SELECT user_id, order_id, o_CreatedDateId, DigiStatus FROM Jet;

-- Optional calendar (if you need monthly rollups)
DROP TABLE IF EXISTS vwDateAll;
CREATE TABLE vwDateAll (
    DateId INT,
    PersianDate VARCHAR(10),
    PersianYear INT,
    PersianMonthYear VARCHAR(10),
    PersianMonthNumber INT,
    PersianWeekNumberOfYear INT
);

INSERT INTO vwDateAll VALUES
(20220805, '1401/05/14', 1401, '1401/05', 5, 32),
(20220810, '1401/05/19', 1401, '1401/05', 5, 32),
(20220815, '1401/05/24', 1401, '1401/05', 5, 33),
(20220823, '1401/06/01', 1401, '1401/06', 6, 34);

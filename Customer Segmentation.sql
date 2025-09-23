CREATE OR ALTER PROCEDURE dbo.BuildUserSegments
  @as_of_date DATE,
  @days_back  INT = 0 -- build for as_of_date - @days_back .. as_of_date
AS
BEGIN
  SET NOCOUNT ON;

  -- Target table
  IF OBJECT_ID('tempdb..#seg') IS NOT NULL DROP TABLE #seg;
  CREATE TABLE #seg (
    dateid            INT,
    segment           VARCHAR(30),
    overview_segment  VARCHAR(40),
    gmv               BIGINT,
    orders            BIGINT,
    organic_orders    BIGINT,
    total_cost        BIGINT,
    marketing_cost    BIGINT,
    voucher_cost      BIGINT,
    jetmart_promo_cost BIGINT
  );

  DECLARE @d DATE = @as_of_date;
  DECLARE @offset INT = 0;

  WHILE @offset <= @days_back
  BEGIN
    DECLARE @day DATE = DATEADD(DAY, -@offset, @d);
    DECLARE @dayid INT = CONVERT(INT, FORMAT(@day, 'yyyyMMdd'));

    -- Lifetime orders
    IF OBJECT_ID('tempdb..#lt') IS NOT NULL DROP TABLE #lt;
    SELECT jus.user_id,
           COUNT(DISTINCT jus.order_id) AS lifetime_orders
    INTO #lt
    FROM dbo.JetUnitedSales AS jus
    WHERE jus.DigiStatus = 70
      AND jus.o_CreatedDateId <= @dayid
    GROUP BY jus.user_id;
    CREATE INDEX ix_lt_user ON #lt(user_id);

    -- Windows
    IF OBJECT_ID('tempdb..#win30_nc') IS NOT NULL DROP TABLE #win30_nc;
    SELECT j.user_id,
           COUNT(DISTINCT j.order_id) AS window_orders,
           'New Customer' AS segment
    INTO #win30_nc
    FROM dbo.Jet AS j
    WHERE j.DigiStatus = 70
      AND j.OrderRN = 1
      AND j.o_CreatedDateId BETWEEN CONVERT(INT, FORMAT(DATEADD(DAY, -31, @day), 'yyyyMMdd'))
                                AND CONVERT(INT, FORMAT(DATEADD(DAY,  -2, @day), 'yyyyMMdd'))
    GROUP BY j.user_id;
    CREATE INDEX ix_win30nc_user ON #win30_nc(user_id);

    IF OBJECT_ID('tempdb..#win30_rc') IS NOT NULL DROP TABLE #win30_rc;
    WITH rc30 AS (
      SELECT j.user_id,
             COUNT(DISTINCT j.order_id) AS window_orders
      FROM dbo.Jet AS j
      WHERE j.DigiStatus = 70
        AND j.OrderRN <> 1
        AND j.o_CreatedDateId BETWEEN CONVERT(INT, FORMAT(DATEADD(DAY, -31, @day), 'yyyyMMdd'))
                                  AND CONVERT(INT, FORMAT(DATEADD(DAY,  -2, @day), 'yyyyMMdd'))
      GROUP BY j.user_id
    )
    SELECT r.user_id,
           r.window_orders,
           CASE WHEN r.window_orders = 1 THEN 'Engaged'
                WHEN r.window_orders BETWEEN 2 AND 3 THEN 'Loyal'
                WHEN r.window_orders >= 4 THEN 'Champion' END AS segment
    INTO #win30_rc
    FROM rc30 AS r
    WHERE NOT EXISTS (SELECT 1 FROM #win30_nc n WHERE n.user_id = r.user_id);
    CREATE INDEX ix_win30rc_user ON #win30_rc(user_id);

    -- 90‑day window for users not in 30‑day sets
    IF OBJECT_ID('tempdb..#win90') IS NOT NULL DROP TABLE #win90;
    WITH rc90 AS (
      SELECT j.user_id,
             COUNT(DISTINCT j.order_id) AS window_orders
      FROM dbo.Jet AS j
      WHERE j.DigiStatus = 70
        AND j.o_CreatedDateId BETWEEN CONVERT(INT, FORMAT(DATEADD(DAY, -91, @day), 'yyyyMMdd'))
                                  AND CONVERT(INT, FORMAT(DATEADD(DAY, -32, @day), 'yyyyMMdd'))
      GROUP BY j.user_id
    )
    SELECT r.user_id,
           r.window_orders,
           CASE WHEN lt.lifetime_orders = 1 THEN 'In-Active NC'
                ELSE 'Lapsed' END AS segment
    INTO #win90
    FROM rc90 r
    JOIN #lt lt ON lt.user_id = r.user_id
    WHERE NOT EXISTS (SELECT 1 FROM #win30_rc x WHERE x.user_id = r.user_id)
      AND NOT EXISTS (SELECT 1 FROM #win30_nc x WHERE x.user_id = r.user_id);
    CREATE INDEX ix_win90_user ON #win90(user_id);

    -- Before‑90‑days (churn)
    IF OBJECT_ID('tempdb..#pre90') IS NOT NULL DROP TABLE #pre90;
    WITH pre AS (
      SELECT j.user_id,
             COUNT(DISTINCT j.order_id) AS window_orders
      FROM dbo.Jet AS j
      WHERE j.DigiStatus = 70
        AND j.o_CreatedDateId <= CONVERT(INT, FORMAT(DATEADD(DAY, -92, @day), 'yyyyMMdd'))
      GROUP BY j.user_id
    )
    SELECT p.user_id,
           p.window_orders,
           CASE WHEN lt.lifetime_orders > 1 THEN 'Churned'
                ELSE 'In-Active NC' END AS segment
    INTO #pre90
    FROM pre p
    JOIN #lt lt ON lt.user_id = p.user_id
    WHERE NOT EXISTS (SELECT 1 FROM #win30_rc x WHERE x.user_id = p.user_id)
      AND NOT EXISTS (SELECT 1 FROM #win30_nc x WHERE x.user_id = p.user_id)
      AND NOT EXISTS (SELECT 1 FROM #win90   x WHERE x.user_id = p.user_id);
    CREATE INDEX ix_pre90_user ON #pre90(user_id);

    -- Unified segments
    IF OBJECT_ID('tempdb..#user_segments') IS NOT NULL DROP TABLE #user_segments;
    SELECT user_id, window_orders, segment INTO #user_segments FROM #win30_nc
    UNION ALL
    SELECT user_id, window_orders, segment FROM #win30_rc
    UNION ALL
    SELECT user_id, window_orders, segment FROM #win90
    UNION ALL
    SELECT user_id, window_orders, segment FROM #pre90;
    CREATE INDEX ix_usrseg_user ON #user_segments(user_id);

    -- KPI rollup for the day
    IF OBJECT_ID('tempdb..#day_details') IS NOT NULL DROP TABLE #day_details;
    SELECT
      j.o_CreatedDateId AS dateid,
      j.user_id,
      SUM(j.GMV) AS gmv_in_day,
      COUNT(DISTINCT j.order_id) AS orders_in_day,
      COUNT(DISTINCT CASE WHEN j.voucher_code_id = -1 THEN j.order_id END) AS organic_orders,
      SUM(j.discount) AS total_cost,
      SUM(CASE WHEN j.businestypeid <> 1 THEN j.voucher_discount ELSE j.discount END) AS marketing_cost,
      SUM(j.voucher_discount) AS voucher_cost,
      SUM(CASE WHEN j.businestypeid <> 1 THEN j.voucher_discount ELSE j.discount END) - SUM(j.voucher_discount) AS jetmart_promo_cost
    INTO #day_details
    FROM dbo.Jet j
    WHERE j.DigiStatus = 70
      AND j.o_CreatedDateId = @dayid
    GROUP BY j.o_CreatedDateId, j.user_id;

    INSERT INTO #seg(dateid, segment, overview_segment, gmv, orders, organic_orders, total_cost, marketing_cost, voucher_cost, jetmart_promo_cost)
    SELECT
      d.dateid,
      ISNULL(s.segment, 'Not on jet') AS segment,
      CASE WHEN s.segment IN ('Champion','New Customer','Engaged','Loyal') OR s.segment IS NULL THEN 'Active' ELSE 'In-Active' END AS overview_segment,
      SUM(d.gmv_in_day),
      SUM(d.orders_in_day),
      SUM(d.organic_orders),
      SUM(d.total_cost),
      SUM(d.marketing_cost),
      SUM(d.voucher_cost),
      SUM(d.jetmart_promo_cost)
    FROM #day_details d
    LEFT JOIN #user_segments s ON s.user_id = d.user_id
    GROUP BY d.dateid, ISNULL(s.segment,'Not on jet'),
      CASE WHEN s.segment IN ('Champion','New Customer','Engaged','Loyal') OR s.segment IS NULL THEN 'Active' ELSE 'In-Active' END;

    SET @offset += 1;
  END

  SELECT * FROM #seg;
END
GO

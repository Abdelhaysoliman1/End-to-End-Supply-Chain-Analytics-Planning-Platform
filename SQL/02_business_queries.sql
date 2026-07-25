/* =====================================================================
   SUPPLY CHAIN ANALYTICS — 30 BUSINESS QUERIES
   02_business_queries.sql
   Target: Microsoft SQL Server 2019+  |  Uses SupplyChainDB (normalized)
   ===================================================================== */

USE SupplyChainDB;
GO

-- =====================================================================
-- SECTION 1: INVENTORY TURNOVER (Q1-Q3)
-- =====================================================================

-- Q1. Overall inventory turnover ratio (Annual COGS / Average Inventory Value)
SELECT
    ROUND(SUM(od.COGS), 2) AS AnnualCOGS,
    ROUND(AVG(i.OnHandQty * i.UnitCost), 2) AS AvgInventoryValue,
    ROUND(SUM(od.COGS) / NULLIF(AVG(i.OnHandQty * i.UnitCost), 0), 2) AS InventoryTurnoverRatio
FROM dbo.OrderDetails od
JOIN dbo.Inventory i ON i.ProductID = od.ProductID;

-- Q2. Inventory turnover by product category
SELECT
    p.Category,
    SUM(od.COGS) AS AnnualCOGS,
    AVG(i.OnHandQty * i.UnitCost) AS AvgInventoryValue,
    ROUND(SUM(od.COGS) / NULLIF(AVG(i.OnHandQty * i.UnitCost), 0), 2) AS InventoryTurnoverRatio
FROM dbo.OrderDetails od
JOIN dbo.Products p ON p.ProductID = od.ProductID
JOIN dbo.Inventory i ON i.ProductID = p.ProductID
GROUP BY p.Category
ORDER BY InventoryTurnoverRatio DESC;

-- Q3. Inventory turnover by warehouse (identifies slow warehouses)
SELECT
    w.WarehouseName,
    SUM(od.COGS) AS AnnualCOGS,
    AVG(i.InventoryValue) AS AvgInventoryValue,
    ROUND(SUM(od.COGS) / NULLIF(AVG(i.OnHandQty * i.UnitCost), 0), 2) AS InventoryTurnoverRatio
FROM dbo.Orders o
JOIN dbo.OrderDetails od ON od.OrderID = o.OrderID
JOIN dbo.Warehouse w ON w.WarehouseID = o.WarehouseID
JOIN dbo.Inventory i ON i.WarehouseID = w.WarehouseID AND i.ProductID = od.ProductID
GROUP BY w.WarehouseName
ORDER BY InventoryTurnoverRatio DESC;

-- =====================================================================
-- SECTION 2: ABC ANALYSIS (Q4-Q6)
-- =====================================================================

-- Q4. ABC classification by revenue contribution (Pareto 70/20/10)
WITH ProductRevenue AS (
    SELECT od.ProductID, SUM(od.Revenue) AS TotalRevenue
    FROM dbo.OrderDetails od
    GROUP BY od.ProductID
),
Ranked AS (
    SELECT ProductID, TotalRevenue,
        SUM(TotalRevenue) OVER (ORDER BY TotalRevenue DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningRevenue,
        SUM(TotalRevenue) OVER () AS GrandTotal
    FROM ProductRevenue
)
SELECT
    ProductID, TotalRevenue,
    ROUND(RunningRevenue * 100.0 / GrandTotal, 2) AS CumulativePct,
    CASE
        WHEN RunningRevenue * 100.0 / GrandTotal <= 70 THEN 'A'
        WHEN RunningRevenue * 100.0 / GrandTotal <= 90 THEN 'B'
        ELSE 'C'
    END AS ABC_Class
FROM Ranked
ORDER BY TotalRevenue DESC;

-- Q5. Count of products and revenue share per ABC class (summary view)
WITH ProductRevenue AS (
    SELECT od.ProductID, SUM(od.Revenue) AS TotalRevenue
    FROM dbo.OrderDetails od GROUP BY od.ProductID
),
Ranked AS (
    SELECT ProductID, TotalRevenue,
        SUM(TotalRevenue) OVER (ORDER BY TotalRevenue DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningRevenue,
        SUM(TotalRevenue) OVER () AS GrandTotal
    FROM ProductRevenue
),
Classified AS (
    SELECT *,
        CASE WHEN RunningRevenue * 100.0 / GrandTotal <= 70 THEN 'A'
             WHEN RunningRevenue * 100.0 / GrandTotal <= 90 THEN 'B'
             ELSE 'C' END AS ABC_Class
    FROM Ranked
)
SELECT ABC_Class, COUNT(*) AS ProductCount, SUM(TotalRevenue) AS ClassRevenue,
       ROUND(SUM(TotalRevenue) * 100.0 / MAX(GrandTotal), 1) AS RevenueSharePct
FROM Classified
GROUP BY ABC_Class
ORDER BY ABC_Class;

-- Q6. ABC classification joined with current stock (prioritize A-class replenishment)
WITH ProductRevenue AS (
    SELECT od.ProductID, SUM(od.Revenue) AS TotalRevenue
    FROM dbo.OrderDetails od GROUP BY od.ProductID
),
Ranked AS (
    SELECT ProductID, TotalRevenue,
        SUM(TotalRevenue) OVER (ORDER BY TotalRevenue DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningRevenue,
        SUM(TotalRevenue) OVER () AS GrandTotal
    FROM ProductRevenue
)
SELECT p.ProductID, p.ProductName,
    CASE WHEN r.RunningRevenue * 100.0 / r.GrandTotal <= 70 THEN 'A'
         WHEN r.RunningRevenue * 100.0 / r.GrandTotal <= 90 THEN 'B'
         ELSE 'C' END AS ABC_Class,
    SUM(i.OnHandQty) AS CurrentStock
FROM Ranked r
JOIN dbo.Products p ON p.ProductID = r.ProductID
JOIN dbo.Inventory i ON i.ProductID = p.ProductID
GROUP BY p.ProductID, p.ProductName, r.RunningRevenue, r.GrandTotal
HAVING CASE WHEN r.RunningRevenue * 100.0 / r.GrandTotal <= 70 THEN 'A'
            WHEN r.RunningRevenue * 100.0 / r.GrandTotal <= 90 THEN 'B'
            ELSE 'C' END = 'A'
ORDER BY CurrentStock ASC;

-- =====================================================================
-- SECTION 3: SUPPLIER PERFORMANCE (Q7-Q10)
-- =====================================================================

-- Q7. Supplier performance scorecard (on-time %, lead time, cost variance, spend)
SELECT
    s.SupplierID, s.SupplierName,
    COUNT(pod.PODetailID) AS TotalPOLines,
    ROUND(AVG(CAST(pod.OnTimeDelivery AS FLOAT)) * 100, 1) AS OnTimeDeliveryPct,
    ROUND(AVG(CAST(pod.ActualLeadTimeDays AS FLOAT)), 1) AS AvgActualLeadTime,
    ROUND(AVG(pod.ActualUnitCost - pod.StandardUnitCost), 2) AS AvgCostVariance,
    SUM(pod.TotalValue) AS TotalSpend,
    s.ReliabilityScore
FROM dbo.PODetails pod
JOIN dbo.PurchaseOrders po ON po.PurchaseOrderID = pod.PurchaseOrderID
JOIN dbo.Suppliers s ON s.SupplierID = po.SupplierID
GROUP BY s.SupplierID, s.SupplierName, s.ReliabilityScore
ORDER BY OnTimeDeliveryPct DESC;

-- Q8. Supplier performance trend by quarter (on-time % over time)
SELECT
    s.SupplierName,
    DATEPART(YEAR, po.OrderDate) AS OrderYear,
    DATEPART(QUARTER, po.OrderDate) AS OrderQuarter,
    ROUND(AVG(CAST(pod.OnTimeDelivery AS FLOAT)) * 100, 1) AS OnTimeDeliveryPct
FROM dbo.PODetails pod
JOIN dbo.PurchaseOrders po ON po.PurchaseOrderID = pod.PurchaseOrderID
JOIN dbo.Suppliers s ON s.SupplierID = po.SupplierID
WHERE po.Status = 'Received'
GROUP BY s.SupplierName, DATEPART(YEAR, po.OrderDate), DATEPART(QUARTER, po.OrderDate)
ORDER BY s.SupplierName, OrderYear, OrderQuarter;

-- Q9. Supplier ranking: combined spend + reliability + on-time performance
SELECT
    s.SupplierName,
    SUM(pod.TotalValue) AS TotalSpend,
    s.ReliabilityScore,
    ROUND(AVG(CAST(pod.OnTimeDelivery AS FLOAT)) * 100, 1) AS OnTimeDeliveryPct,
    RANK() OVER (ORDER BY SUM(pod.TotalValue) DESC) AS SpendRank,
    RANK() OVER (ORDER BY AVG(CAST(pod.OnTimeDelivery AS FLOAT)) DESC) AS ReliabilityRank
FROM dbo.PODetails pod
JOIN dbo.PurchaseOrders po ON po.PurchaseOrderID = pod.PurchaseOrderID
JOIN dbo.Suppliers s ON s.SupplierID = po.SupplierID
GROUP BY s.SupplierName, s.ReliabilityScore
ORDER BY SpendRank;

-- Q10. Underperforming suppliers (below 80% on-time, for corrective action)
SELECT
    s.SupplierID, s.SupplierName,
    ROUND(AVG(CAST(pod.OnTimeDelivery AS FLOAT)) * 100, 1) AS OnTimeDeliveryPct,
    COUNT(pod.PODetailID) AS TotalPOLines
FROM dbo.PODetails pod
JOIN dbo.PurchaseOrders po ON po.PurchaseOrderID = pod.PurchaseOrderID
JOIN dbo.Suppliers s ON s.SupplierID = po.SupplierID
WHERE po.Status = 'Received'
GROUP BY s.SupplierID, s.SupplierName
HAVING AVG(CAST(pod.OnTimeDelivery AS FLOAT)) < 0.80
ORDER BY OnTimeDeliveryPct ASC;

-- =====================================================================
-- SECTION 4: LEAD TIME ANALYSIS (Q11-Q13)
-- =====================================================================

-- Q11. Promised vs actual lead time variance by supplier
SELECT
    s.SupplierName,
    AVG(pod.PromisedLeadTimeDays) AS AvgPromisedLeadTime,
    AVG(pod.ActualLeadTimeDays) AS AvgActualLeadTime,
    AVG(pod.ActualLeadTimeDays - pod.PromisedLeadTimeDays) AS AvgVarianceDays
FROM dbo.PODetails pod
JOIN dbo.PurchaseOrders po ON po.PurchaseOrderID = pod.PurchaseOrderID
JOIN dbo.Suppliers s ON s.SupplierID = po.SupplierID
WHERE po.Status = 'Received'
GROUP BY s.SupplierName
ORDER BY AvgVarianceDays DESC;

-- Q12. Lead time distribution by product category
SELECT
    p.Category,
    AVG(pod.ActualLeadTimeDays) AS AvgLeadTime,
    MIN(pod.ActualLeadTimeDays) AS MinLeadTime,
    MAX(pod.ActualLeadTimeDays) AS MaxLeadTime
FROM dbo.PODetails pod
JOIN dbo.Products p ON p.ProductID = pod.ProductID
WHERE pod.ActualLeadTimeDays IS NOT NULL
GROUP BY p.Category
ORDER BY AvgLeadTime DESC;

-- Q13. Products/suppliers with highest lead time volatility (risk indicator)
SELECT TOP 15
    p.ProductID, p.ProductName, s.SupplierName,
    AVG(CAST(pod.ActualLeadTimeDays AS FLOAT)) AS AvgLeadTime,
    STDEV(pod.ActualLeadTimeDays) AS LeadTimeStdDev
FROM dbo.PODetails pod
JOIN dbo.Products p ON p.ProductID = pod.ProductID
JOIN dbo.PurchaseOrders po ON po.PurchaseOrderID = pod.PurchaseOrderID
JOIN dbo.Suppliers s ON s.SupplierID = po.SupplierID
WHERE pod.ActualLeadTimeDays IS NOT NULL
GROUP BY p.ProductID, p.ProductName, s.SupplierName
HAVING COUNT(*) >= 3
ORDER BY LeadTimeStdDev DESC;

-- =====================================================================
-- SECTION 5: FILL RATE (Q14-Q16)
-- =====================================================================

-- Q14. Overall fill rate
SELECT
    ROUND(SUM(CAST(FullyShipped AS FLOAT)) * 100.0 / COUNT(*), 2) AS FillRatePct,
    COUNT(*) AS TotalShipments
FROM dbo.Shipments;

-- Q15. Fill rate by warehouse
SELECT
    w.WarehouseName,
    COUNT(*) AS TotalShipments,
    ROUND(SUM(CAST(s.FullyShipped AS FLOAT)) * 100.0 / COUNT(*), 2) AS FillRatePct
FROM dbo.Shipments s
JOIN dbo.Warehouse w ON w.WarehouseID = s.WarehouseID
GROUP BY w.WarehouseName
ORDER BY FillRatePct ASC;

-- Q16. Fill rate trend by month (are we improving over time?)
SELECT
    FORMAT(s.ShipDate, 'yyyy-MM') AS YearMonth,
    COUNT(*) AS TotalShipments,
    ROUND(SUM(CAST(s.FullyShipped AS FLOAT)) * 100.0 / COUNT(*), 2) AS FillRatePct
FROM dbo.Shipments s
GROUP BY FORMAT(s.ShipDate, 'yyyy-MM')
ORDER BY YearMonth;

-- =====================================================================
-- SECTION 6: OTIF — ON TIME IN FULL (Q17-Q19)
-- =====================================================================

-- Q17. Overall OTIF rate
SELECT
    ROUND(AVG(CAST(OTIF AS FLOAT)) * 100, 2) AS OTIFPct,
    COUNT(*) AS TotalShipments
FROM dbo.Shipments;

-- Q18. OTIF rate by carrier (identify best/worst shipping partners)
SELECT
    Carrier,
    COUNT(*) AS TotalShipments,
    ROUND(AVG(CAST(OTIF AS FLOAT)) * 100, 2) AS OTIFPct
FROM dbo.Shipments
GROUP BY Carrier
ORDER BY OTIFPct DESC;

-- Q19. OTIF by customer segment (which segments get the worst service?)
SELECT
    c.Segment,
    COUNT(s.ShipmentID) AS TotalShipments,
    ROUND(AVG(CAST(s.OTIF AS FLOAT)) * 100, 2) AS OTIFPct
FROM dbo.Shipments s
JOIN dbo.Orders o ON o.OrderID = s.OrderID
JOIN dbo.Customers c ON c.CustomerID = o.CustomerID
GROUP BY c.Segment
ORDER BY OTIFPct ASC;

-- =====================================================================
-- SECTION 7: STOCKOUT ANALYSIS (Q20-Q22)
-- =====================================================================

-- Q20. Products currently at or below zero stock (active stockouts)
SELECT
    p.ProductID, p.ProductName, i.WarehouseID, i.OnHandQty, i.ReorderPoint
FROM dbo.Inventory i
JOIN dbo.Products p ON p.ProductID = i.ProductID
WHERE i.OnHandQty <= 0
ORDER BY p.ProductName;

-- Q21. Products below reorder point (at risk of stockout soon)
SELECT
    p.ProductID, p.ProductName, i.WarehouseID,
    i.OnHandQty, i.ReorderPoint, i.SafetyStockUnits,
    ROUND(i.OnHandQty / NULLIF(i.AvgDailySalesUnits, 0), 1) AS DaysUntilStockout
FROM dbo.Inventory i
JOIN dbo.Products p ON p.ProductID = i.ProductID
WHERE i.OnHandQty <= i.ReorderPoint
ORDER BY DaysUntilStockout ASC;

-- Q22. Stockout impact estimate: lost revenue potential (avg daily revenue x days out)
SELECT
    p.ProductID, p.ProductName,
    i.OnHandQty,
    ROUND(AVG(od.Revenue / NULLIF(od.Quantity,0)), 2) AS AvgSellingPricePerUnit,
    i.AvgDailySalesUnits,
    ROUND(i.AvgDailySalesUnits * AVG(od.Revenue / NULLIF(od.Quantity,0)), 2) AS EstDailyRevenueAtRisk
FROM dbo.Inventory i
JOIN dbo.Products p ON p.ProductID = i.ProductID
JOIN dbo.OrderDetails od ON od.ProductID = p.ProductID
WHERE i.OnHandQty <= 0
GROUP BY p.ProductID, p.ProductName, i.OnHandQty, i.AvgDailySalesUnits
ORDER BY EstDailyRevenueAtRisk DESC;

-- =====================================================================
-- SECTION 8: MONTHLY PROCUREMENT (Q23-Q25)
-- =====================================================================

-- Q23. Monthly procurement spend trend
SELECT
    FORMAT(po.OrderDate, 'yyyy-MM') AS YearMonth,
    COUNT(DISTINCT po.PurchaseOrderID) AS TotalPOs,
    SUM(pod.TotalValue) AS TotalSpend
FROM dbo.PurchaseOrders po
JOIN dbo.PODetails pod ON pod.PurchaseOrderID = po.PurchaseOrderID
GROUP BY FORMAT(po.OrderDate, 'yyyy-MM')
ORDER BY YearMonth;

-- Q24. Monthly procurement spend by category
SELECT
    FORMAT(po.OrderDate, 'yyyy-MM') AS YearMonth,
    p.Category,
    SUM(pod.TotalValue) AS CategorySpend
FROM dbo.PurchaseOrders po
JOIN dbo.PODetails pod ON pod.PurchaseOrderID = po.PurchaseOrderID
JOIN dbo.Products p ON p.ProductID = pod.ProductID
GROUP BY FORMAT(po.OrderDate, 'yyyy-MM'), p.Category
ORDER BY YearMonth, CategorySpend DESC;

-- Q25. Month-over-month procurement growth %
WITH Monthly AS (
    SELECT FORMAT(po.OrderDate, 'yyyy-MM') AS YearMonth, SUM(pod.TotalValue) AS Spend
    FROM dbo.PurchaseOrders po
    JOIN dbo.PODetails pod ON pod.PurchaseOrderID = po.PurchaseOrderID
    GROUP BY FORMAT(po.OrderDate, 'yyyy-MM')
)
SELECT
    YearMonth, Spend,
    LAG(Spend) OVER (ORDER BY YearMonth) AS PriorMonthSpend,
    ROUND((Spend - LAG(Spend) OVER (ORDER BY YearMonth)) * 100.0
        / NULLIF(LAG(Spend) OVER (ORDER BY YearMonth), 0), 2) AS MoM_GrowthPct
FROM Monthly
ORDER BY YearMonth;

-- =====================================================================
-- SECTION 9: TOP SUPPLIERS (Q26-Q27)
-- =====================================================================

-- Q26. Top 10 suppliers by total purchase spend
SELECT TOP 10
    s.SupplierID, s.SupplierName, s.Country,
    SUM(pod.TotalValue) AS TotalSpend,
    COUNT(DISTINCT po.PurchaseOrderID) AS TotalPOs
FROM dbo.PurchaseOrders po
JOIN dbo.PODetails pod ON pod.PurchaseOrderID = po.PurchaseOrderID
JOIN dbo.Suppliers s ON s.SupplierID = po.SupplierID
GROUP BY s.SupplierID, s.SupplierName, s.Country
ORDER BY TotalSpend DESC;

-- Q27. Top 10 suppliers by number of distinct products supplied (diversification)
SELECT TOP 10
    s.SupplierID, s.SupplierName,
    COUNT(DISTINCT p.ProductID) AS DistinctProductsSupplied
FROM dbo.Products p
JOIN dbo.Suppliers s ON s.SupplierID = p.SupplierID
GROUP BY s.SupplierID, s.SupplierName
ORDER BY DistinctProductsSupplied DESC;

-- =====================================================================
-- SECTION 10: SLOW MOVING ITEMS (Q28-Q30)
-- =====================================================================

-- Q28. Slow moving items: no sales in the last 180 days but still in stock
SELECT
    p.ProductID, p.ProductName, i.WarehouseID, i.OnHandQty,
    i.OnHandQty * i.UnitCost AS InventoryValue,
    MAX(od.OrderDetailID) AS LastOrderLineID,
    MAX(o.OrderDate) AS LastSaleDate,
    DATEDIFF(DAY, MAX(o.OrderDate), (SELECT MAX(OrderDate) FROM dbo.Orders)) AS DaysSinceLastSale
FROM dbo.Inventory i
JOIN dbo.Products p ON p.ProductID = i.ProductID
LEFT JOIN dbo.OrderDetails od ON od.ProductID = i.ProductID
LEFT JOIN dbo.Orders o ON o.OrderID = od.OrderID
GROUP BY p.ProductID, p.ProductName, i.WarehouseID, i.OnHandQty, i.UnitCost
HAVING MAX(o.OrderDate) IS NULL
    OR DATEDIFF(DAY, MAX(o.OrderDate), (SELECT MAX(OrderDate) FROM dbo.Orders)) > 180
ORDER BY InventoryValue DESC;

-- Q29. Slow moving items ranked by tied-up capital (top 20 for markdown/liquidation review)
SELECT TOP 20
    p.ProductID, p.ProductName, p.Category,
    SUM(i.OnHandQty) AS TotalOnHandUnits,
    SUM(i.OnHandQty * i.UnitCost) AS TiedUpCapital,
    COALESCE(SUM(od.Quantity), 0) AS UnitsSoldAllTime
FROM dbo.Inventory i
JOIN dbo.Products p ON p.ProductID = i.ProductID
LEFT JOIN dbo.OrderDetails od ON od.ProductID = p.ProductID
GROUP BY p.ProductID, p.ProductName, p.Category
HAVING COALESCE(SUM(od.Quantity), 0) < 50   -- business threshold for "slow"
ORDER BY TiedUpCapital DESC;

-- Q30. Slow moving % of total inventory value, by category (executive summary)
WITH ProductSales AS (
    SELECT ProductID, SUM(Quantity) AS UnitsSold
    FROM dbo.OrderDetails GROUP BY ProductID
),
InventoryWithSales AS (
    SELECT p.ProductID, p.Category, i.OnHandQty * i.UnitCost AS InvValue,
        COALESCE(ps.UnitsSold, 0) AS UnitsSold
    FROM dbo.Inventory i
    JOIN dbo.Products p ON p.ProductID = i.ProductID
    LEFT JOIN ProductSales ps ON ps.ProductID = p.ProductID
)
SELECT
    Category,
    SUM(InvValue) AS TotalInventoryValue,
    SUM(CASE WHEN UnitsSold < 50 THEN InvValue ELSE 0 END) AS SlowMovingValue,
    ROUND(SUM(CASE WHEN UnitsSold < 50 THEN InvValue ELSE 0 END) * 100.0
        / NULLIF(SUM(InvValue), 0), 1) AS SlowMovingPct
FROM InventoryWithSales
GROUP BY Category
ORDER BY SlowMovingPct DESC;

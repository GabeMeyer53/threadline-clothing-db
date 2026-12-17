/* Run after files 01-03. Read-only: safe to run repeatedly. */
USE ThreadlineClothing;
GO
-- 1. Shop catalog: SKU identifies a specific style, color, and size.
SELECT SKU,ProductName,CategoryName,ColorName,SizeLabel,Material,UnitPrice
FROM catalog.vProductCatalog ORDER BY ProductName,ColorName,SizeSortOrder;
-- 2. Order totals: aggregate items and payments separately to avoid join fan-out.
SELECT * FROM sales.vOrderSummary ORDER BY OrderID;
-- 3. Detailed customer receipt.
SELECT o.OrderID,c.FirstName,c.LastName,pc.SKU,pc.ProductName,pc.ColorName,pc.SizeLabel,
       i.Quantity,i.UnitPrice,i.LineTotal,o.OrderStatus
FROM sales.Orders o JOIN sales.Customers c ON c.CustomerID=o.CustomerID
JOIN sales.OrderItems i ON i.OrderID=o.OrderID
JOIN catalog.vProductCatalog pc ON pc.VariantID=i.VariantID
WHERE o.OrderID=1;
-- 4. Reorder list per warehouse (East starts below its reorder point).
SELECT * FROM inventory.vReorderReport ORDER BY WarehouseCode,SKU;
-- 5. Monthly booked merchandise sales, excluding tax and shipping.
SELECT DATEFROMPARTS(YEAR(o.OrderedAt),MONTH(o.OrderedAt),1) AS SalesMonth,
       SUM(i.Quantity) AS UnitsSold,SUM(i.LineTotal) AS MerchandiseSales,
       SUM(i.LineTotal - i.Quantity*i.UnitCost) AS MerchandiseGrossProfit
FROM sales.Orders o JOIN sales.OrderItems i ON i.OrderID=o.OrderID
GROUP BY DATEFROMPARTS(YEAR(o.OrderedAt),MONTH(o.OrderedAt),1);
-- 6. Bestselling styles (booked sales, not cash collected).
SELECT p.ProductName,SUM(i.Quantity) AS UnitsSold,SUM(i.LineTotal) AS MerchandiseSales,
       DENSE_RANK() OVER (ORDER BY SUM(i.Quantity) DESC) AS SalesRank
FROM sales.OrderItems i JOIN catalog.ProductVariants v ON v.VariantID=i.VariantID
JOIN catalog.Products p ON p.ProductID=v.ProductID
GROUP BY p.ProductName ORDER BY SalesRank,p.ProductName;
-- 7. Customers with unpaid balances. Pending payments are excluded.
SELECT OrderID,FirstName,LastName,OrderTotal,CapturedAmount,BalanceDue
FROM sales.vOrderSummary WHERE BalanceDue>0;
-- 8. Shipment tracking and elapsed days, using a fixed demo reporting date.
SELECT o.OrderID,o.OrderStatus,s.Carrier,s.TrackingNumber,s.ShippedAt,s.DeliveredAt,
       DATEDIFF(day,s.ShippedAt,COALESCE(s.DeliveredAt,CONVERT(datetime2(0),'20261115',112))) AS TransitDays
FROM sales.Orders o LEFT JOIN sales.Shipments s ON s.OrderID=o.OrderID ORDER BY o.OrderID;
-- 9. Stock reconciliation: zero rows means the ledger matches stock.
SELECT st.WarehouseID,st.VariantID,st.QuantityOnHand,SUM(m.QuantityChange) AS LedgerQuantity
FROM inventory.Stock st LEFT JOIN inventory.StockMovements m
 ON m.WarehouseID=st.WarehouseID AND m.VariantID=st.VariantID
GROUP BY st.WarehouseID,st.VariantID,st.QuantityOnHand
HAVING st.QuantityOnHand <> COALESCE(SUM(m.QuantityChange),0);
GO

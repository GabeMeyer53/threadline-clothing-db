/* Run SECOND. This file can be rerun after successful schema creation. */
USE ThreadlineClothing;
GO
IF TYPE_ID(N'sales.OrderLineInput') IS NULL
    EXEC(N'CREATE TYPE sales.OrderLineInput AS TABLE (
        VariantID int NOT NULL PRIMARY KEY,
        Quantity int NOT NULL CHECK (Quantity > 0)
    );');
GO
CREATE OR ALTER VIEW catalog.vProductCatalog AS
SELECT v.VariantID, v.SKU, p.ProductName, c.CategoryName, co.ColorName,
       s.SizeLabel, s.SortOrder AS SizeSortOrder, p.Material,
       p.CareInstructions, p.Season, v.UnitPrice, v.UnitCost,
       p.IsActive AS ProductIsActive, v.IsActive AS VariantIsActive
FROM catalog.ProductVariants v
JOIN catalog.Products p ON p.ProductID = v.ProductID
JOIN catalog.Categories c ON c.CategoryID = p.CategoryID
JOIN catalog.Colors co ON co.ColorID = v.ColorID
JOIN catalog.Sizes s ON s.SizeID = v.SizeID;
GO
CREATE OR ALTER VIEW sales.vOrderSummary AS
WITH ItemTotals AS (
    SELECT OrderID, SUM(LineTotal) AS MerchandiseTotal,
           SUM(CONVERT(decimal(19,2), Quantity * UnitCost)) AS MerchandiseCost,
           SUM(Quantity) AS Units
    FROM sales.OrderItems GROUP BY OrderID
), PaymentTotals AS (
    SELECT OrderID, SUM(CASE WHEN PaymentStatus = 'Captured' THEN Amount ELSE 0 END) AS CapturedAmount
    FROM sales.Payments GROUP BY OrderID
)
SELECT o.OrderID, o.CustomerID, c.FirstName, c.LastName, o.OrderedAt,
       o.OrderStatus, i.Units, i.MerchandiseTotal, i.MerchandiseCost,
       i.MerchandiseTotal - i.MerchandiseCost AS MerchandiseGrossProfit,
       o.ShippingAmount, o.TaxAmount,
       i.MerchandiseTotal + o.ShippingAmount + o.TaxAmount AS OrderTotal,
       COALESCE(pt.CapturedAmount, 0) AS CapturedAmount,
       i.MerchandiseTotal + o.ShippingAmount + o.TaxAmount - COALESCE(pt.CapturedAmount, 0) AS BalanceDue
FROM sales.Orders o
JOIN sales.Customers c ON c.CustomerID = o.CustomerID
JOIN ItemTotals i ON i.OrderID = o.OrderID
LEFT JOIN PaymentTotals pt ON pt.OrderID = o.OrderID;
GO
CREATE OR ALTER VIEW inventory.vReorderReport AS
SELECT w.WarehouseCode, c.SKU, c.ProductName, c.ColorName, c.SizeLabel,
       st.QuantityOnHand, st.ReorderPoint,
       st.ReorderPoint * 2 - st.QuantityOnHand AS SuggestedReorderQuantity
FROM inventory.Stock st
JOIN inventory.Warehouses w ON w.WarehouseID = st.WarehouseID
JOIN catalog.vProductCatalog c ON c.VariantID = st.VariantID
WHERE st.QuantityOnHand <= st.ReorderPoint
  AND c.ProductIsActive = 1 AND c.VariantIsActive = 1;
GO
CREATE OR ALTER PROCEDURE sales.uspPlaceOrder
    @CustomerID int,
    @AddressID int,
    @WarehouseID int,
    @Lines sales.OrderLineInput READONLY,
    @OrderID int OUTPUT,
    @ShippingAmount decimal(10,2) = 0,
    @TaxAmount decimal(10,2) = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @OrderID = NULL;
    -- Own the transaction: caller must not wrap this procedure in another transaction.
    IF @@TRANCOUNT <> 0
        THROW 51001, 'Call uspPlaceOrder outside an existing transaction.', 1;
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM @Lines)
            THROW 51002, 'An order needs at least one line.', 1;
        IF @ShippingAmount IS NULL OR @TaxAmount IS NULL OR @ShippingAmount < 0 OR @TaxAmount < 0
            THROW 51003, 'Shipping and tax must be nonnegative amounts.', 1;
        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM sales.CustomerAddresses
                       WHERE CustomerID = @CustomerID AND AddressID = @AddressID)
            THROW 51004, 'Shipping address must belong to the customer.', 1;
        IF NOT EXISTS (SELECT 1 FROM inventory.Warehouses WHERE WarehouseID = @WarehouseID)
            THROW 51005, 'Warehouse does not exist.', 1;
        IF EXISTS (
            SELECT 1 FROM @Lines l
            LEFT JOIN catalog.ProductVariants v WITH (HOLDLOCK) ON v.VariantID = l.VariantID
            LEFT JOIN catalog.Products p WITH (HOLDLOCK) ON p.ProductID = v.ProductID
            WHERE v.VariantID IS NULL OR v.IsActive = 0 OR p.IsActive = 0
        ) THROW 51006, 'Order contains an unknown or inactive product variant.', 1;
        -- Update/range locks are held until commit, preventing concurrent overselling.
        IF EXISTS (
            SELECT 1 FROM @Lines l
            LEFT JOIN inventory.Stock st WITH (UPDLOCK, HOLDLOCK)
              ON st.VariantID = l.VariantID AND st.WarehouseID = @WarehouseID
            WHERE st.VariantID IS NULL OR st.QuantityOnHand < l.Quantity
        ) THROW 51007, 'Insufficient stock at the selected warehouse.', 1;

        INSERT sales.Orders(CustomerID, WarehouseID, ShippingName, ShippingAddressLine1,
            ShippingCity, ShippingRegion, ShippingPostalCode, ShippingCountryCode,
            ShippingAmount, TaxAmount)
        SELECT c.CustomerID, @WarehouseID, c.FirstName + N' ' + c.LastName,
            a.AddressLine1, a.City, a.Region, a.PostalCode, a.CountryCode,
            @ShippingAmount, @TaxAmount
        FROM sales.Customers c
        JOIN sales.CustomerAddresses a ON a.CustomerID = c.CustomerID
        WHERE c.CustomerID = @CustomerID AND a.AddressID = @AddressID;
        IF @@ROWCOUNT <> 1 THROW 51008, 'Customer address changed; retry order.', 1;
        SET @OrderID = CONVERT(int, SCOPE_IDENTITY());
        INSERT sales.OrderItems(OrderID, VariantID, Quantity, UnitPrice, UnitCost)
        SELECT @OrderID, l.VariantID, l.Quantity, v.UnitPrice, v.UnitCost
        FROM @Lines l JOIN catalog.ProductVariants v ON v.VariantID = l.VariantID;
        UPDATE st SET QuantityOnHand = st.QuantityOnHand - l.Quantity
        FROM inventory.Stock st JOIN @Lines l ON l.VariantID = st.VariantID
        WHERE st.WarehouseID = @WarehouseID;
        INSERT inventory.StockMovements(WarehouseID, VariantID, OrderID, QuantityChange, Reason)
        SELECT @WarehouseID, VariantID, @OrderID, -Quantity, 'Sale' FROM @Lines;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        SET @OrderID = NULL;
        THROW;
    END CATCH;
END;
GO

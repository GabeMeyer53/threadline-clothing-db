/* Run THIRD, once on a fresh schema. All people and companies are fictional.
   Stable IDs are explicit for easy-to-follow classroom examples. */
USE ThreadlineClothing;
GO
SET XACT_ABORT ON;
BEGIN TRY
    IF EXISTS (SELECT 1 FROM catalog.Categories)
        THROW 51020, 'Sample data already exists. Do not seed twice.', 1;
    BEGIN TRANSACTION;
    INSERT catalog.Categories(CategoryName) VALUES (N'Tops'),(N'Bottoms'),(N'Outerwear'),(N'Accessories');
    INSERT catalog.Suppliers(SupplierName,ContactEmail,CountryCode) VALUES
      (N'Cotton Ridge Supply',N'sales@cottonridge.example','US'),
      (N'North Loom Textiles',N'orders@northloom.example','CA');
    INSERT catalog.Colors(ColorName,HexCode) VALUES
      (N'Black','#151515'),(N'White','#FFFFFF'),(N'Navy','#182A46'),(N'Sage','#8A9A86');
    INSERT catalog.Sizes(SizeLabel,SortOrder) VALUES
      (N'XS',1),(N'S',2),(N'M',3),(N'L',4),(N'XL',5),(N'One Size',6);
    INSERT catalog.Products(CategoryID,SupplierID,ProductName,Material,CareInstructions,Season) VALUES
      (1,1,N'Everyday Tee',N'100% cotton',N'Machine wash cold; tumble dry low.',N'All season'),
      (1,1,N'Essential Hoodie',N'80% cotton / 20% polyester',N'Wash cold inside out; hang dry.',N'Fall/Winter'),
      (2,2,N'Trail Jogger',N'95% cotton / 5% elastane',N'Machine wash cold; hang dry.',N'All season'),
      (3,2,N'City Overshirt',N'100% cotton twill',N'Wash cold; low iron.',N'Spring/Fall'),
      (4,1,N'Canvas Cap',N'100% cotton canvas',N'Spot clean only.',N'All season'),
      (4,2,N'Rib Knit Beanie',N'100% recycled polyester',N'Hand wash cold; lay flat.',N'Fall/Winter');
    -- Each apparel product has two colors and S/M/L/XL; accessories use One Size.
    INSERT catalog.ProductVariants(ProductID,ColorID,SizeID,SKU,UnitCost,UnitPrice)
    SELECT p.ProductID, c.ColorID, s.SizeID,
      CONCAT('TL-',RIGHT('00'+CONVERT(varchar(2),p.ProductID),2),'-',
        CASE c.ColorID WHEN 1 THEN 'BLK' WHEN 2 THEN 'WHT' WHEN 3 THEN 'NVY' ELSE 'SAG' END,'-',s.SizeLabel),
      CASE p.ProductID WHEN 1 THEN 8 WHEN 2 THEN 22 WHEN 3 THEN 19 WHEN 4 THEN 28 WHEN 5 THEN 7 ELSE 6 END,
      CASE p.ProductID WHEN 1 THEN 24 WHEN 2 THEN 58 WHEN 3 THEN 49 WHEN 4 THEN 74 WHEN 5 THEN 22 ELSE 19 END
    FROM catalog.Products p CROSS JOIN catalog.Colors c CROSS JOIN catalog.Sizes s
    WHERE (p.ProductID <= 4 AND s.SizeID BETWEEN 2 AND 5 AND c.ColorID IN (1,3))
       OR (p.ProductID >= 5 AND s.SizeID = 6 AND c.ColorID IN (1,4));
    INSERT inventory.Warehouses(WarehouseCode,WarehouseName) VALUES
      ('MAIN',N'Main Fulfillment Center'),('EAST',N'East Fulfillment Center');
    INSERT inventory.Stock(WarehouseID,VariantID,QuantityOnHand,ReorderPoint)
    SELECT w.WarehouseID,v.VariantID,
      CASE WHEN w.WarehouseID = 1 THEN 30 ELSE 8 END,10
    FROM inventory.Warehouses w CROSS JOIN catalog.ProductVariants v;
    INSERT inventory.StockMovements(WarehouseID,VariantID,QuantityChange,Reason,MovedAt)
    SELECT WarehouseID,VariantID,QuantityOnHand,'Opening',CONVERT(datetime2(0),'20261031',112) FROM inventory.Stock;
    INSERT sales.Customers(FirstName,LastName,Email) VALUES
      (N'Avery',N'Lane',N'avery.lane@example.com'),(N'Jordan',N'Reed',N'jordan.reed@example.com'),
      (N'Morgan',N'Chen',N'morgan.chen@example.com'),(N'Casey',N'Brooks',N'casey.brooks@example.com'),
      (N'Riley',N'Patel',N'riley.patel@example.com'),(N'Taylor',N'Ross',N'taylor.ross@example.com');
    INSERT sales.CustomerAddresses(CustomerID,AddressLine1,City,Region,PostalCode,CountryCode) VALUES
      (1,N'101 Demo Lane',N'Madison',N'WI',N'53703','US'),
      (2,N'202 Sample Avenue',N'Chicago',N'IL',N'60601','US'),
      (3,N'303 Example Street',N'Minneapolis',N'MN',N'55401','US'),
      (4,N'404 Mock Road',N'Denver',N'CO',N'80202','US'),
      (5,N'505 Practice Court',N'Columbus',N'OH',N'43215','US'),
      (6,N'606 Test Way',N'Austin',N'TX',N'78701','US');
    COMMIT;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    THROW;
END CATCH;
-- Each procedure call owns its transaction. Seeded dates are fixed for repeatable reporting.
DECLARE @Lines sales.OrderLineInput, @OrderID int, @CustomerID int = 1;
WHILE @CustomerID <= 6
BEGIN
    DELETE FROM @Lines;
    INSERT @Lines(VariantID,Quantity)
    SELECT VariantID,2 FROM catalog.ProductVariants WHERE SKU = 'TL-01-BLK-M';
    INSERT @Lines(VariantID,Quantity)
    SELECT VariantID,1 FROM catalog.ProductVariants WHERE SKU = 'TL-02-NVY-L';
    EXEC sales.uspPlaceOrder @CustomerID=@CustomerID,@AddressID=@CustomerID,
      @WarehouseID=1,@Lines=@Lines,@OrderID=@OrderID OUTPUT,@ShippingAmount=5,@TaxAmount=8.88;
    UPDATE sales.Orders
    SET OrderedAt = DATEADD(day, @CustomerID-1, CONVERT(datetime2(0),'20261101',112)),
        OrderStatus = CASE WHEN @CustomerID <= 3 THEN 'Completed' WHEN @CustomerID <= 5 THEN 'Shipped' ELSE 'Placed' END
    WHERE OrderID = @OrderID;
    UPDATE inventory.StockMovements SET MovedAt = DATEADD(day,@CustomerID-1,CONVERT(datetime2(0),'20261101',112))
    WHERE OrderID = @OrderID;
    INSERT sales.Payments(OrderID,PaymentReference,Method,PaymentStatus,Amount,PaidAt)
    SELECT OrderID,CONCAT('DEMO-PAY-',OrderID),'Card','Captured',OrderTotal,OrderedAt
    FROM sales.vOrderSummary WHERE OrderID=@OrderID AND @CustomerID <= 5;
    IF @CustomerID <= 5
        INSERT sales.Shipments(OrderID,Carrier,TrackingNumber,ShippedAt,DeliveredAt)
        SELECT OrderID,N'Mock Parcel',CONCAT('DEMO-TRACK-',OrderID),DATEADD(day,1,OrderedAt),
            CASE WHEN @CustomerID <= 3 THEN DATEADD(day,3,OrderedAt) ELSE NULL END
        FROM sales.Orders WHERE OrderID=@OrderID;
    SET @CustomerID += 1;
END;
-- An extra pending payment must not inflate captured revenue.
INSERT sales.Payments(OrderID,PaymentReference,Method,PaymentStatus,Amount,PaidAt)
SELECT OrderID,'DEMO-PENDING-6','PayPal','Pending',OrderTotal,OrderedAt
FROM sales.vOrderSummary WHERE OrderID=6;
PRINT 'Sample data ready: 6 products, 36 variants, 72 stock rows, 6 customers, 6 orders.';
GO

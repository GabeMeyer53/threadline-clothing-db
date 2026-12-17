/* Run after 01-03 on untouched sample data. No lasting table data changes.
   Expected rejected orders may consume IDENTITY values; gaps are normal.
   THROW stops a failed check. A successful run prints ALL CHECKS PASSED. */
USE ThreadlineClothing;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped=0) <> 15
    THROW 51100, 'Expected 15 tables.', 1;
IF (SELECT COUNT(*) FROM catalog.ProductVariants) <> 36
    THROW 51101, 'Expected 36 variants.', 1;
IF (SELECT COUNT(*) FROM inventory.Stock) <> 72
    THROW 51102, 'Expected 72 warehouse/variant combinations.', 1;
IF (SELECT COUNT(*) FROM sales.Orders) <> 6
    THROW 51103, 'Expected 6 sample orders. Run validation on the initial sample dataset.', 1;
IF (SELECT SUM(OrderTotal) FROM sales.vOrderSummary) <> 719.28
    THROW 51104, 'Order totals should sum to 719.28.', 1;
IF (SELECT SUM(CapturedAmount) FROM sales.vOrderSummary) <> 599.40
    THROW 51105, 'Captured payments should total 599.40.', 1;
IF (SELECT SUM(BalanceDue) FROM sales.vOrderSummary) <> 119.88
    THROW 51106, 'Pending payment must not reduce balance due.', 1;
IF EXISTS (
    SELECT 1 FROM inventory.Stock s LEFT JOIN inventory.StockMovements m
      ON m.WarehouseID=s.WarehouseID AND m.VariantID=s.VariantID
    GROUP BY s.WarehouseID,s.VariantID,s.QuantityOnHand
    HAVING s.QuantityOnHand <> COALESCE(SUM(m.QuantityChange),0)
) THROW 51107, 'Stock ledger does not reconcile.', 1;
PRINT 'PASS: sample counts, money totals, pending payment, stock reconciliation.';

DECLARE @Lines sales.OrderLineInput, @OrderID int,
        @BeforeOrders int=(SELECT COUNT(*) FROM sales.Orders),
        @BeforeUnits int=(SELECT SUM(QuantityOnHand) FROM inventory.Stock),
        @BeforeMovements int=(SELECT COUNT(*) FROM inventory.StockMovements),
        @Tee int=(SELECT VariantID FROM catalog.ProductVariants WHERE SKU='TL-01-BLK-M');
INSERT @Lines VALUES (@Tee,9999);
BEGIN TRY
    EXEC sales.uspPlaceOrder @CustomerID=1,@AddressID=1,@WarehouseID=1,
        @Lines=@Lines,@OrderID=@OrderID OUTPUT;
    THROW 51108, 'Overselling was accepted.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51007 THROW;
    PRINT 'PASS: overselling rejected.';
END CATCH;
DELETE FROM @Lines;
INSERT @Lines VALUES (@Tee,1);
BEGIN TRY
    EXEC sales.uspPlaceOrder @CustomerID=1,@AddressID=2,@WarehouseID=1,
        @Lines=@Lines,@OrderID=@OrderID OUTPUT;
    THROW 51109, 'Another customer address was accepted.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51004 THROW;
    PRINT 'PASS: address ownership enforced.';
END CATCH;
DELETE FROM @Lines;
BEGIN TRY
    EXEC sales.uspPlaceOrder @CustomerID=1,@AddressID=1,@WarehouseID=1,
        @Lines=@Lines,@OrderID=@OrderID OUTPUT;
    THROW 51110, 'Empty order was accepted.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51002 THROW;
    PRINT 'PASS: empty order rejected.';
END CATCH;
IF (SELECT COUNT(*) FROM sales.Orders) <> @BeforeOrders
 OR (SELECT SUM(QuantityOnHand) FROM inventory.Stock) <> @BeforeUnits
 OR (SELECT COUNT(*) FROM inventory.StockMovements) <> @BeforeMovements
 OR @@TRANCOUNT <> 0
    THROW 51111, 'Rejected orders left unexpected changes or an open transaction.', 1;

-- Check unique SKU and nonnegative stock constraints in rolled-back transactions.
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT catalog.ProductVariants(ProductID,ColorID,SizeID,SKU,UnitCost,UnitPrice)
    SELECT ProductID,ColorID,SizeID,SKU,UnitCost,UnitPrice
    FROM catalog.ProductVariants WHERE VariantID=@Tee;
    ROLLBACK;
    THROW 51112, 'Duplicate variant was accepted.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    IF ERROR_NUMBER() NOT IN (2601,2627) THROW;
    PRINT 'PASS: duplicate SKU/variant rejected.';
END CATCH;
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE inventory.Stock SET QuantityOnHand=-1 WHERE WarehouseID=1 AND VariantID=@Tee;
    ROLLBACK;
    THROW 51113, 'Negative inventory was accepted.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    IF ERROR_NUMBER() <> 547 THROW;
    PRINT 'PASS: negative inventory rejected.';
END CATCH;
PRINT 'ALL CHECKS PASSED';
GO

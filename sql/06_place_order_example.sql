/* OPTIONAL: creates a real demo order and decreases MAIN stock.
   Run 05_validation.sql first: its baseline expects the original 6 orders.
   Every execution creates another order. No payment/shipment is created. */
USE ThreadlineClothing;
GO
DECLARE @Lines sales.OrderLineInput, @NewOrderID int;
INSERT @Lines(VariantID,Quantity)
SELECT VariantID,1 FROM catalog.ProductVariants WHERE SKU='TL-01-BLK-M';
INSERT @Lines(VariantID,Quantity)
SELECT VariantID,1 FROM catalog.ProductVariants WHERE SKU='TL-05-SAG-One Size';
EXEC sales.uspPlaceOrder @CustomerID=1,@AddressID=1,@WarehouseID=1,
    @Lines=@Lines,@OrderID=@NewOrderID OUTPUT,@ShippingAmount=5,@TaxAmount=3.68;
SELECT * FROM sales.vOrderSummary WHERE OrderID=@NewOrderID;
SELECT * FROM inventory.StockMovements WHERE OrderID=@NewOrderID;
GO

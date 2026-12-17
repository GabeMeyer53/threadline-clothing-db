/* Threadline Clothing: run FIRST in SSMS against a development SQL Server.
   Creates a new database only. Never drops or overwrites an existing database.
   GO is an SSMS batch separator. Run the whole file with F5. */
USE master;
GO
IF DB_ID(N'ThreadlineClothing') IS NULL
    EXEC(N'CREATE DATABASE ThreadlineClothing;');
GO
USE ThreadlineClothing;
GO
SET XACT_ABORT ON;
GO
-- Guard against accidentally reinstalling into an existing database.
IF EXISTS (SELECT 1 FROM sys.tables WHERE is_ms_shipped = 0)
    THROW 51000, 'Database already contains tables. Use the existing install or choose a new database name in all scripts.', 1;
-- All schema creation occurs in this batch, so the guard stops all of it.
BEGIN TRANSACTION;
EXEC(N'CREATE SCHEMA catalog AUTHORIZATION dbo;');
EXEC(N'CREATE SCHEMA sales AUTHORIZATION dbo;');
EXEC(N'CREATE SCHEMA inventory AUTHORIZATION dbo;');

CREATE TABLE catalog.Categories (
    CategoryID int IDENTITY PRIMARY KEY,
    CategoryName nvarchar(60) NOT NULL UNIQUE
);
CREATE TABLE catalog.Suppliers (
    SupplierID int IDENTITY PRIMARY KEY,
    SupplierName nvarchar(120) NOT NULL UNIQUE,
    ContactEmail nvarchar(254) NOT NULL,
    CountryCode char(2) NOT NULL
);
CREATE TABLE catalog.Colors (
    ColorID int IDENTITY PRIMARY KEY,
    ColorName nvarchar(40) NOT NULL UNIQUE,
    HexCode char(7) NOT NULL,
    CONSTRAINT CK_Colors_Hex CHECK (HexCode LIKE '#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]')
);
CREATE TABLE catalog.Sizes (
    SizeID int IDENTITY PRIMARY KEY,
    SizeLabel nvarchar(12) NOT NULL UNIQUE,
    SortOrder int NOT NULL UNIQUE
);
CREATE TABLE catalog.Products (
    ProductID int IDENTITY PRIMARY KEY,
    CategoryID int NOT NULL REFERENCES catalog.Categories(CategoryID),
    SupplierID int NOT NULL REFERENCES catalog.Suppliers(SupplierID),
    ProductName nvarchar(120) NOT NULL UNIQUE,
    Material nvarchar(100) NOT NULL,
    CareInstructions nvarchar(250) NOT NULL,
    Season nvarchar(30) NOT NULL,
    IsActive bit NOT NULL DEFAULT 1
);
CREATE TABLE catalog.ProductVariants (
    VariantID int IDENTITY PRIMARY KEY,
    ProductID int NOT NULL REFERENCES catalog.Products(ProductID),
    ColorID int NOT NULL REFERENCES catalog.Colors(ColorID),
    SizeID int NOT NULL REFERENCES catalog.Sizes(SizeID),
    SKU varchar(40) NOT NULL UNIQUE,
    UnitCost decimal(10,2) NOT NULL,
    UnitPrice decimal(10,2) NOT NULL,
    IsActive bit NOT NULL DEFAULT 1,
    CONSTRAINT UQ_Variant_Combination UNIQUE (ProductID, ColorID, SizeID),
    CONSTRAINT CK_Variant_Cost CHECK (UnitCost >= 0),
    CONSTRAINT CK_Variant_Price CHECK (UnitPrice > 0)
);
CREATE TABLE inventory.Warehouses (
    WarehouseID int IDENTITY PRIMARY KEY,
    WarehouseCode varchar(12) NOT NULL UNIQUE,
    WarehouseName nvarchar(100) NOT NULL
);
CREATE TABLE inventory.Stock (
    WarehouseID int NOT NULL REFERENCES inventory.Warehouses(WarehouseID),
    VariantID int NOT NULL REFERENCES catalog.ProductVariants(VariantID),
    QuantityOnHand int NOT NULL DEFAULT 0,
    ReorderPoint int NOT NULL DEFAULT 10,
    CONSTRAINT PK_Stock PRIMARY KEY (WarehouseID, VariantID),
    CONSTRAINT CK_Stock_Nonnegative CHECK (QuantityOnHand >= 0 AND ReorderPoint >= 0)
);
CREATE TABLE sales.Customers (
    CustomerID int IDENTITY PRIMARY KEY,
    FirstName nvarchar(60) NOT NULL,
    LastName nvarchar(60) NOT NULL,
    Email nvarchar(254) NOT NULL UNIQUE,
    CreatedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE TABLE sales.CustomerAddresses (
    AddressID int IDENTITY PRIMARY KEY,
    CustomerID int NOT NULL REFERENCES sales.Customers(CustomerID),
    AddressLine1 nvarchar(120) NOT NULL,
    City nvarchar(80) NOT NULL,
    Region nvarchar(60) NOT NULL,
    PostalCode nvarchar(20) NOT NULL,
    CountryCode char(2) NOT NULL,
    CONSTRAINT UQ_Address_Owner UNIQUE (CustomerID, AddressID)
);
CREATE TABLE sales.Orders (
    OrderID int IDENTITY PRIMARY KEY,
    CustomerID int NOT NULL REFERENCES sales.Customers(CustomerID),
    WarehouseID int NOT NULL REFERENCES inventory.Warehouses(WarehouseID),
    OrderedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    OrderStatus varchar(12) NOT NULL DEFAULT 'Placed',
    ShippingName nvarchar(121) NOT NULL,
    ShippingAddressLine1 nvarchar(120) NOT NULL,
    ShippingCity nvarchar(80) NOT NULL,
    ShippingRegion nvarchar(60) NOT NULL,
    ShippingPostalCode nvarchar(20) NOT NULL,
    ShippingCountryCode char(2) NOT NULL,
    ShippingAmount decimal(10,2) NOT NULL DEFAULT 0,
    TaxAmount decimal(10,2) NOT NULL DEFAULT 0,
    CONSTRAINT CK_Orders_Status CHECK (OrderStatus IN ('Placed','Shipped','Completed')),
    CONSTRAINT CK_Orders_Charges CHECK (ShippingAmount >= 0 AND TaxAmount >= 0)
);
CREATE TABLE sales.OrderItems (
    OrderID int NOT NULL REFERENCES sales.Orders(OrderID),
    VariantID int NOT NULL REFERENCES catalog.ProductVariants(VariantID),
    Quantity int NOT NULL,
    UnitPrice decimal(10,2) NOT NULL, -- historical price, not current catalog price
    UnitCost decimal(10,2) NOT NULL, -- historical cost for gross margin reports
    LineTotal AS CONVERT(decimal(19,2), Quantity * UnitPrice) PERSISTED,
    CONSTRAINT PK_OrderItems PRIMARY KEY (OrderID, VariantID),
    CONSTRAINT CK_Items_Values CHECK (Quantity > 0 AND UnitPrice > 0 AND UnitCost >= 0)
);
CREATE TABLE sales.Payments (
    PaymentID int IDENTITY PRIMARY KEY,
    OrderID int NOT NULL REFERENCES sales.Orders(OrderID),
    PaymentReference varchar(50) NOT NULL UNIQUE,
    Method varchar(16) NOT NULL,
    PaymentStatus varchar(12) NOT NULL,
    Amount decimal(12,2) NOT NULL,
    PaidAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_Payment_Method CHECK (Method IN ('Card','GiftCard','PayPal')),
    CONSTRAINT CK_Payment_Status CHECK (PaymentStatus IN ('Pending','Captured','Failed')),
    CONSTRAINT CK_Payment_Amount CHECK (Amount > 0)
    -- Mock references only: never store card numbers or credentials.
);
CREATE TABLE sales.Shipments (
    ShipmentID int IDENTITY PRIMARY KEY,
    OrderID int NOT NULL UNIQUE REFERENCES sales.Orders(OrderID),
    Carrier nvarchar(40) NOT NULL,
    TrackingNumber varchar(60) NOT NULL UNIQUE,
    ShippedAt datetime2(0) NOT NULL,
    DeliveredAt datetime2(0) NULL,
    CONSTRAINT CK_Shipment_Dates CHECK (DeliveredAt IS NULL OR DeliveredAt >= ShippedAt)
);
CREATE TABLE inventory.StockMovements (
    MovementID int IDENTITY PRIMARY KEY,
    WarehouseID int NOT NULL,
    VariantID int NOT NULL,
    OrderID int NULL REFERENCES sales.Orders(OrderID),
    QuantityChange int NOT NULL,
    Reason varchar(12) NOT NULL,
    MovedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_Movement_Stock FOREIGN KEY (WarehouseID, VariantID)
        REFERENCES inventory.Stock(WarehouseID, VariantID),
    CONSTRAINT CK_Movement_Reason CHECK (
        (Reason = 'Opening' AND QuantityChange > 0 AND OrderID IS NULL)
        OR (Reason = 'Sale' AND QuantityChange < 0 AND OrderID IS NOT NULL))
);
CREATE INDEX IX_Orders_CustomerDate ON sales.Orders(CustomerID, OrderedAt);
CREATE INDEX IX_OrderItems_Variant ON sales.OrderItems(VariantID) INCLUDE (Quantity, UnitPrice);
CREATE INDEX IX_Payments_Order ON sales.Payments(OrderID) INCLUDE (Amount, PaymentStatus);
CREATE INDEX IX_Movements_Stock ON inventory.StockMovements(WarehouseID, VariantID);
COMMIT;
PRINT 'Schema created: 15 tables across catalog, sales, and inventory.';
GO

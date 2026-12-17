# Database design

## Relationships

```mermaid
erDiagram
    Categories ||--o{ Products : groups
    Suppliers ||--o{ Products : supplies
    Products ||--o{ ProductVariants : has
    Colors ||--o{ ProductVariants : colors
    Sizes ||--o{ ProductVariants : sizes
    ProductVariants ||--o{ Stock : stocked
    Warehouses ||--o{ Stock : holds
    Customers ||--o{ CustomerAddresses : owns
    Customers ||--o{ Orders : places
    Warehouses ||--o{ Orders : fulfills
    Orders ||--|{ OrderItems : contains
    ProductVariants ||--o{ OrderItems : purchased
    Orders ||--o{ Payments : receives
    Orders ||--o| Shipments : ships
    Stock ||--o{ StockMovements : records
    Orders o|--o{ StockMovements : causes
```

The procedure enforces that a placed order has at least one item. SQL foreign keys alone do not enforce a minimum number of child rows. Address data is copied into Orders instead of linking to a mutable saved address.

## Table dictionary

| Schema.Table | Key | Purpose and notable rules |
| --- | --- | --- |
| catalog.Categories | CategoryID | Unique product category name |
| catalog.Suppliers | SupplierID | Fictional sourcing company, contact, country |
| catalog.Colors | ColorID | Unique color name and hex display value |
| catalog.Sizes | SizeID | Unique size label and display sort order |
| catalog.Products | ProductID | Style, category, supplier, fabric, care, season, active flag |
| catalog.ProductVariants | VariantID | Unique SKU and unique product/color/size combination; current price and cost |
| inventory.Warehouses | WarehouseID | Unique warehouse code and name |
| inventory.Stock | WarehouseID + VariantID | Nonnegative quantity and reorder point per warehouse/SKU |
| sales.Customers | CustomerID | Customer name, unique email, UTC creation timestamp |
| sales.CustomerAddresses | AddressID | Saved shipping address belonging to a customer |
| sales.Orders | OrderID | Customer, fulfillment warehouse, shipping snapshot, supplied shipping/tax, status |
| sales.OrderItems | OrderID + VariantID | Positive quantity, historical price/cost, computed line total |
| sales.Payments | PaymentID | Order, unique mock payment reference, method, status, amount |
| sales.Shipments | ShipmentID | At most one shipment per order; carrier, unique mock tracking, dates |
| inventory.StockMovements | MovementID | Opening stock or negative sale movement; optional order reference |

## Normalization and snapshots

Category, supplier, color, and size data are shared lookup rows. Stock uses a composite key because a SKU can be held in multiple warehouses. OrderItems resolves the many-to-many relationship between orders and variants. An OrderItems primary key permits a variant only once per order; its Quantity captures multiple units.

Historical prices, costs, and shipping fields are deliberate snapshots. Current catalog prices and saved addresses can change without changing old receipts. Order totals are calculated from items and charges rather than stored in another editable column. Monetary fields use decimal types; timestamps are UTC except the intentionally fixed demo timestamps.

## Order transaction

`sales.uspPlaceOrder` accepts a table-valued list of variants and quantities and returns an OrderID. It checks that the address belongs to the customer, the warehouse exists, the products are active, and every line has sufficient stock. It holds update/range locks on the matching stock records through commit so competing orders cannot both spend the same inventory. Orders, item snapshots, stock decrements, and sale movements commit together or roll back together.

The procedure owns its transaction and rejects an existing caller transaction. Deadlocks are still possible under concurrency; a real application should retry deadlock victims. Direct edits are not protected by these workflow checks. The sample database does not provision application users or implement full permission management.

## Reporting definitions

- **Booked merchandise sales:** sum of quantity × historical unit price, excluding shipping and tax. All orders in this model are placed, shipped, or completed; no cancellation model is provided.
- **Merchandise gross profit:** merchandise sales less historical product cost. This excludes shipping expense, returns, labor, and other operating expenses.
- **Captured payments:** only rows with PaymentStatus = Captured. Pending or failed rows do not settle an order.
- **Balance due:** merchandise + shipping + tax − captured payments.
- **Reorder alert:** active SKU with stock at or below its reorder point. Suggested reorder brings stock to twice the reorder point; it is a simple classroom rule.

Items and payments are aggregated separately before joining, avoiding inflated totals when an order has multiple items and multiple payment records. The ledger is a demonstration reconciliation mechanism, not a general accounting ledger. Opening stock is seeded before sample sales; inventory currently supports opening and sale movements only.

## Deliberate limits and next steps

There is one supplier per style, one warehouse per order, and one shipment per order. Size labels are a single apparel size scale; jeans with waist/inseam dimensions would need a richer size model. A production system would need audited stock receiving and adjustments, returns/refunds, payment reconciliation and amount limits, order status transitions, country-specific address handling, tax calculation, and more detailed permissions. There are no real credentials, customer records, payment card numbers, or workplace exports in this project.

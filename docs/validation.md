# Validation notes

## Preparation status

The project was prepared on a Mac without a SQL Server engine or SSMS. All six SQL files passed SQLFluff 4.1.0 parsing with the T-SQL dialect (zero parse violations). Independent checks confirmed the 15 table declarations, foreign-key targets, 36 generated variants, sample financial arithmetic, stock totals, and local documentation links, but **SQL Server runtime verification is pending**. Successful static checks do not establish that deployment, permissions, transactions, or concurrent execution work on an actual server.

Run `01_schema.sql`, `02_logic.sql`, and `03_sample_data.sql` in SSMS, then run `05_validation.sql` before adding orders or editing data. The validation file raises an error on a failed assertion and prints `ALL CHECKS PASSED` only if every check completes. It tests expected rejections and rolls back its constraint probes; identity sequence gaps can occur and are harmless.

## Expected initial results

| Check | Expected |
| --- | --- |
| User tables | 15 |
| Products / variants | 6 / 36 |
| Warehouse stock rows | 72 |
| Customers / addresses | 6 / 6 |
| Orders / order lines | 6 / 12 |
| Payment rows / captured / pending | 6 / 5 / 1 |
| Shipments | 5 |
| Total merchandise | $636.00 |
| Total shipping / tax | $30.00 / $53.28 |
| Total order value | $719.28 |
| Captured payments / outstanding balance | $599.40 / $119.88 |
| Merchandise gross profit | $408.00 |
| Remaining units across both warehouses | 1,350 |
| Stock movements | 84 (72 opening + 12 sales) |
| Reorder report | 36 rows, all EAST |
| Ledger reconciliation query | 0 mismatches |

Each order buys two Everyday Tees at $24 and one Essential Hoodie at $58. Its merchandise cost is 2 × $8 + $22 = $38; merchandise gross profit is $68. MAIN starts with 1,080 units and EAST with 288; the six orders remove 18 units from MAIN.

## Runtime checks included

`05_validation.sql` checks baseline row counts and financial totals, ignores pending payments in captured totals, reconciles stock to the movement ledger, rejects overselling, rejects another customer's address, rejects an empty order, verifies rejected orders leave no order/stock/movement changes, and probes duplicate variant and negative stock constraints.

`06_place_order_example.sql` demonstrates a successful post-setup order and its stock movements. It changes data and is optional. Do not rerun baseline validation afterward unless you are using a fresh sample database.

## Manual concurrency check (optional)

Use a disposable development copy and two SSMS query windows. Submit orders through `sales.uspPlaceOrder` for the same SKU and warehouse whose combined requested quantity exceeds stock. Only orders supported by the available quantity should succeed; a competing request should wait and then fail with insufficient stock (or be chosen as a deadlock victim). Confirm stock stays nonnegative and the reconciliation query still returns no rows. This concurrency scenario has not been run during preparation.

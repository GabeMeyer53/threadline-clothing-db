# Threadline Clothing Database

This is a mock database for a clothing company called Threadline Clothing. It keeps track of products, customers, orders, and inventory at two warehouses. The idea is to show how a clothing company could organize its information and keep track of different colors, sizes, and SKUs without mixing them up. It also shows how the tables work together when a customer places an order.

## About the database

The project uses SQL Server and T-SQL, and the files can be opened in SQL Server Management Studio (SSMS). There are 15 tables split into three groups: catalog, sales, and inventory. These are schemas inside one database.

The sample products include shirts, hoodies, joggers, overshirts, caps, and beanies. Each color and size combination has its own SKU, price, and cost. Products also have information like their material, supplier, and care instructions.

There are six sample customers and six sample orders. The database tracks payments, shipping addresses, shipments, and how much stock is left. When an order is placed through the order procedure, it checks the stock and updates the related tables together. It also keeps the price from the time of the order, so changing a product's price later does not change an old order.


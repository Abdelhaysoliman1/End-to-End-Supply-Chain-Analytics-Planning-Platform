/* =====================================================================
   SUPPLY CHAIN ANALYTICS — NORMALIZED DATABASE (3NF)
   01_normalized_schema.sql
   Target: Microsoft SQL Server 2019+
   =====================================================================
   NORMALIZATION NOTES
   - 1NF: every column atomic, no repeating groups, every table has a PK.
   - 2NF: every non-key column depends on the WHOLE primary key (relevant
     for OrderDetails / PODetails / Inventory which use surrogate keys
     precisely to avoid partial dependency on composite keys).
   - 3NF: no transitive dependencies — e.g. Product margin is NOT stored,
     it's derived (UnitPrice - UnitCost) at query time; Supplier country
     is not duplicated on Products, only SupplierID (FK) is stored.
   - Orders and PurchaseOrders are split into HEADER + DETAIL tables to
     remove repeating groups (previously CustomerID/OrderDate repeated
     per product line).
   ===================================================================== */

IF DB_ID('SupplyChainDB') IS NULL
    CREATE DATABASE SupplyChainDB;
GO
USE SupplyChainDB;
GO

-- ---------------------------------------------------------------------
-- Drop in child-to-parent order (safe re-run)
-- ---------------------------------------------------------------------
IF OBJECT_ID('dbo.Inventory','U')        IS NOT NULL DROP TABLE dbo.Inventory;
IF OBJECT_ID('dbo.PODetails','U')        IS NOT NULL DROP TABLE dbo.PODetails;
IF OBJECT_ID('dbo.PurchaseOrders','U')   IS NOT NULL DROP TABLE dbo.PurchaseOrders;
IF OBJECT_ID('dbo.Shipments','U')        IS NOT NULL DROP TABLE dbo.Shipments;
IF OBJECT_ID('dbo.OrderDetails','U')     IS NOT NULL DROP TABLE dbo.OrderDetails;
IF OBJECT_ID('dbo.Orders','U')           IS NOT NULL DROP TABLE dbo.Orders;
IF OBJECT_ID('dbo.Products','U')         IS NOT NULL DROP TABLE dbo.Products;
IF OBJECT_ID('dbo.Suppliers','U')        IS NOT NULL DROP TABLE dbo.Suppliers;
IF OBJECT_ID('dbo.Warehouse','U')        IS NOT NULL DROP TABLE dbo.Warehouse;
IF OBJECT_ID('dbo.Customers','U')        IS NOT NULL DROP TABLE dbo.Customers;
GO

-- =======================================================================
-- 1. CUSTOMERS  (independent entity)
-- =======================================================================
CREATE TABLE dbo.Customers (
    CustomerID      VARCHAR(12)   NOT NULL,
    CustomerName    VARCHAR(100)  NOT NULL,
    Segment         VARCHAR(30)   NULL,
    Region          VARCHAR(50)   NULL,
    Country         VARCHAR(50)   NULL,
    JoinDate        DATE          NULL,
    Email           VARCHAR(100)  NULL,
    CreditLimit     DECIMAL(12,2) NULL,
    CONSTRAINT PK_Customers PRIMARY KEY (CustomerID)
);

-- =======================================================================
-- 2. SUPPLIERS  (independent entity)
-- =======================================================================
CREATE TABLE dbo.Suppliers (
    SupplierID          VARCHAR(10)   NOT NULL,
    SupplierName        VARCHAR(100)  NOT NULL,
    Country             VARCHAR(50)   NULL,
    ReliabilityScore    DECIMAL(4,2)  NULL,
    AvgLeadTimeDays     INT           NULL,
    PaymentTermsDays    INT           NULL,
    OnboardDate         DATE          NULL,
    CONSTRAINT PK_Suppliers PRIMARY KEY (SupplierID)
);

-- =======================================================================
-- 3. WAREHOUSE  (independent entity)
-- =======================================================================
CREATE TABLE dbo.Warehouse (
    WarehouseID             VARCHAR(10)   NOT NULL,
    WarehouseName           VARCHAR(100)  NOT NULL,
    Region                  VARCHAR(50)   NULL,
    CapacityUnits           INT           NULL,
    OperatingCostPerMonth   DECIMAL(12,2) NULL,
    CONSTRAINT PK_Warehouse PRIMARY KEY (WarehouseID)
);

-- =======================================================================
-- 4. PRODUCTS  (depends on Suppliers)
-- =======================================================================
CREATE TABLE dbo.Products (
    ProductID           VARCHAR(10)   NOT NULL,
    ProductName         VARCHAR(100)  NOT NULL,
    Category             VARCHAR(50)   NULL,
    SubCategory          VARCHAR(50)   NULL,
    SupplierID            VARCHAR(10)  NOT NULL,
    UnitCost              DECIMAL(12,2) NOT NULL,
    UnitPrice             DECIMAL(12,2) NOT NULL,
    SafetyStockUnits      INT NULL,
    ReorderPoint          INT NULL,
    LeadTimeDays          INT NULL,
    Discontinued          BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_Products PRIMARY KEY (ProductID),
    CONSTRAINT FK_Products_Suppliers FOREIGN KEY (SupplierID)
        REFERENCES dbo.Suppliers(SupplierID)
);

-- =======================================================================
-- 5. ORDERS  (header — depends on Customers, Warehouse)
-- =======================================================================
CREATE TABLE dbo.Orders (
    OrderID                 VARCHAR(12)   NOT NULL,
    CustomerID               VARCHAR(12)  NOT NULL,
    WarehouseID               VARCHAR(10) NOT NULL,
    OrderDate                  DATE       NOT NULL,
    RequestedDeliveryDate      DATE       NULL,
    OrderStatus                 VARCHAR(20) NOT NULL,
    CONSTRAINT PK_Orders PRIMARY KEY (OrderID),
    CONSTRAINT FK_Orders_Customers FOREIGN KEY (CustomerID)
        REFERENCES dbo.Customers(CustomerID),
    CONSTRAINT FK_Orders_Warehouse FOREIGN KEY (WarehouseID)
        REFERENCES dbo.Warehouse(WarehouseID)
);

-- =======================================================================
-- 6. ORDERDETAILS  (line items — depends on Orders, Products)
--    Removes the repeating-group problem: one row per product per order.
-- =======================================================================
CREATE TABLE dbo.OrderDetails (
    OrderDetailID       INT IDENTITY(1,1) NOT NULL,
    OrderID               VARCHAR(12)  NOT NULL,
    ProductID              VARCHAR(10) NOT NULL,
    Quantity                 INT       NOT NULL,
    UnitPrice                 DECIMAL(12,2) NOT NULL,
    DiscountPct                DECIMAL(5,2) NOT NULL DEFAULT 0,
    Revenue                      DECIMAL(14,2) NOT NULL,
    COGS                          DECIMAL(14,2) NOT NULL,
    Profit                         DECIMAL(14,2) NOT NULL,
    CONSTRAINT PK_OrderDetails PRIMARY KEY (OrderDetailID),
    CONSTRAINT FK_OrderDetails_Orders FOREIGN KEY (OrderID)
        REFERENCES dbo.Orders(OrderID),
    CONSTRAINT FK_OrderDetails_Products FOREIGN KEY (ProductID)
        REFERENCES dbo.Products(ProductID)
);

-- =======================================================================
-- 7. SHIPMENTS  (depends on Orders, Warehouse)
-- =======================================================================
CREATE TABLE dbo.Shipments (
    ShipmentID                VARCHAR(12) NOT NULL,
    OrderID                     VARCHAR(12) NOT NULL,
    WarehouseID                   VARCHAR(10) NOT NULL,
    Carrier                        VARCHAR(30) NULL,
    ShipDate                        DATE NULL,
    RequestedDeliveryDate            DATE NULL,
    ActualDeliveryDate                DATE NULL,
    ShippingCost                       DECIMAL(10,2) NULL,
    FullyShipped                        BIT NOT NULL DEFAULT 0,
    OnTime                               BIT NOT NULL DEFAULT 0,
    InFull                                BIT NOT NULL DEFAULT 0,
    OTIF                                  BIT NOT NULL DEFAULT 0,
    CONSTRAINT PK_Shipments PRIMARY KEY (ShipmentID),
    CONSTRAINT FK_Shipments_Orders FOREIGN KEY (OrderID)
        REFERENCES dbo.Orders(OrderID),
    CONSTRAINT FK_Shipments_Warehouse FOREIGN KEY (WarehouseID)
        REFERENCES dbo.Warehouse(WarehouseID)
);

-- =======================================================================
-- 8. PURCHASEORDERS  (header — depends on Suppliers, Warehouse)
-- =======================================================================
CREATE TABLE dbo.PurchaseOrders (
    PurchaseOrderID       VARCHAR(12) NOT NULL,
    SupplierID              VARCHAR(10) NOT NULL,
    WarehouseID               VARCHAR(10) NOT NULL,
    OrderDate                   DATE NOT NULL,
    Status                        VARCHAR(20) NOT NULL,
    CONSTRAINT PK_PurchaseOrders PRIMARY KEY (PurchaseOrderID),
    CONSTRAINT FK_PO_Suppliers FOREIGN KEY (SupplierID)
        REFERENCES dbo.Suppliers(SupplierID),
    CONSTRAINT FK_PO_Warehouse FOREIGN KEY (WarehouseID)
        REFERENCES dbo.Warehouse(WarehouseID)
);

-- =======================================================================
-- 9. PODETAILS  (line items — depends on PurchaseOrders, Products)
-- =======================================================================
CREATE TABLE dbo.PODetails (
    PODetailID                INT IDENTITY(1,1) NOT NULL,
    PurchaseOrderID              VARCHAR(12) NOT NULL,
    ProductID                      VARCHAR(10) NOT NULL,
    QuantityOrdered                  INT NOT NULL,
    StandardUnitCost                   DECIMAL(12,2) NOT NULL,
    ActualUnitCost                       DECIMAL(12,2) NOT NULL,
    PromisedLeadTimeDays                   INT NOT NULL,
    ActualLeadTimeDays                       INT NULL,
    TotalValue                                 DECIMAL(14,2) NOT NULL,
    ExpectedDeliveryDate                        DATE NULL,
    ActualDeliveryDate                           DATE NULL,
    OnTimeDelivery                                BIT NULL,
    CONSTRAINT PK_PODetails PRIMARY KEY (PODetailID),
    CONSTRAINT FK_PODetails_PO FOREIGN KEY (PurchaseOrderID)
        REFERENCES dbo.PurchaseOrders(PurchaseOrderID),
    CONSTRAINT FK_PODetails_Products FOREIGN KEY (ProductID)
        REFERENCES dbo.Products(ProductID)
);

-- =======================================================================
-- 10. INVENTORY  (snapshot — depends on Products, Warehouse)
-- =======================================================================
CREATE TABLE dbo.Inventory (
    InventoryID          VARCHAR(12) NOT NULL,
    ProductID              VARCHAR(10) NOT NULL,
    WarehouseID              VARCHAR(10) NOT NULL,
    OnHandQty                 INT NOT NULL,
    SafetyStockUnits            INT NULL,
    ReorderPoint                 INT NULL,
    AvgDailySalesUnits             DECIMAL(10,2) NULL,
    UnitCost                        DECIMAL(12,2) NOT NULL,
    LastCountDate                    DATE NULL,
    CONSTRAINT PK_Inventory PRIMARY KEY (InventoryID),
    CONSTRAINT FK_Inventory_Products FOREIGN KEY (ProductID)
        REFERENCES dbo.Products(ProductID),
    CONSTRAINT FK_Inventory_Warehouse FOREIGN KEY (WarehouseID)
        REFERENCES dbo.Warehouse(WarehouseID),
    CONSTRAINT UQ_Inventory_Product_Warehouse UNIQUE (ProductID, WarehouseID)
);
GO

-- =======================================================================
-- INDEXES for analytical query performance
-- =======================================================================
CREATE INDEX IX_Orders_OrderDate        ON dbo.Orders(OrderDate);
CREATE INDEX IX_Orders_CustomerID       ON dbo.Orders(CustomerID);
CREATE INDEX IX_Orders_WarehouseID      ON dbo.Orders(WarehouseID);
CREATE INDEX IX_OrderDetails_OrderID    ON dbo.OrderDetails(OrderID);
CREATE INDEX IX_OrderDetails_ProductID  ON dbo.OrderDetails(ProductID);
CREATE INDEX IX_Shipments_OrderID       ON dbo.Shipments(OrderID);
CREATE INDEX IX_Shipments_WarehouseID   ON dbo.Shipments(WarehouseID);
CREATE INDEX IX_PO_SupplierID           ON dbo.PurchaseOrders(SupplierID);
CREATE INDEX IX_PODetails_POID          ON dbo.PODetails(PurchaseOrderID);
CREATE INDEX IX_PODetails_ProductID     ON dbo.PODetails(ProductID);
CREATE INDEX IX_Inventory_ProductID     ON dbo.Inventory(ProductID);
CREATE INDEX IX_Inventory_WarehouseID   ON dbo.Inventory(WarehouseID);
GO

PRINT 'Normalized schema created (10 tables, 3NF). Ready to load data.';

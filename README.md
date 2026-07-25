# Supply Chain Analytics Platform — SQL Server, Python & Power BI

End-to-end supply chain business intelligence solution: a normalized SQL Server data warehouse, a Python ETL and forecasting pipeline, 30 production-style analytical SQL queries, and a Power BI reporting layer — built on a 96,000+ record synthetic retail/distribution dataset.

---

## Project Overview

This project simulates the analytics stack a mid-size retail/distribution company would build to answer core supply chain questions: *How efficiently is inventory turning over? Which suppliers are reliable? Are we meeting delivery commitments? What will we sell next month?*

It covers the full analytics lifecycle — data generation and cleaning, relational database design, SQL-based business analysis, demand forecasting, and dashboard reporting — using the same tools (SQL Server, Python, Power BI) used in enterprise supply chain analytics roles.

## Features

- **96,069-record dataset** across 10 normalized tables: Customers, Suppliers, Products, Warehouse, Orders, OrderDetails, Shipments, PurchaseOrders, PODetails, Inventory
- **Realistic business patterns**: seasonal demand (holiday peaks, summer dips), multi-country supplier network, cost and lead-time variance, intentional data-quality issues for cleaning practice
- **Normalized (3NF) relational schema** with explicit primary/foreign keys, indexes, and a full Entity-Relationship Diagram
- **30 analytical SQL queries** covering Inventory Turnover, ABC Analysis, Supplier Performance, Lead Time Analysis, Fill Rate, OTIF, Stockout Analysis, Monthly Procurement, Top Suppliers, and Slow-Moving Items
- **Python ETL pipeline**: automated data cleaning/validation and a demand forecasting module (Moving Average + Exponential Smoothing) with MAE/MAPE/RMSE accuracy scoring
- **Interactive analytics dashboard** (HTML/JS, Chart.js) with five report pages — Executive, Inventory, Procurement, Demand Planning, Logistics — rendering real, computed KPIs
- **Power BI design package**: a 40+ measure DAX library and a full build guide (star schema, bookmarks, drillthrough pages, report tooltips) ready to implement in Power BI Desktop

## System Architecture

```
┌────────────────────┐
│  Python Data Layer  │   synthetic data generation → cleaning → validation
└──────────┬──────────┘
           │ CSV (normalized, 10 tables)
           ▼
┌────────────────────┐
│   SQL Server (DW)   │   3NF schema, PK/FK, indexes, 30 analytical queries
└──────────┬──────────┘
           │
     ┌─────┴─────┐
     ▼           ▼
┌─────────┐ ┌──────────────┐
│ Power BI │ │ HTML Dashboard│   reporting & visualization layer
└─────────┘ └──────────────┘
```

## Folder Structure

```
Supply-Chain-Analytics/
├── Dataset/
│   ├── *.csv                    # raw generated data
│   ├── clean/                   # cleaned data (post-validation)
│   └── normalized/               # 3NF-ready CSVs for SQL Server load
├── SQL/
│   ├── 01_normalized_schema.sql  # database + table DDL, PK/FK, indexes
│   └── 02_business_queries.sql   # 30 analytical queries
├── PowerBI/
│   ├── DAX_Measures_Normalized.txt
│   └── PowerBI_Build_Guide.md
├── Python/
│   ├── gen_data.py                # synthetic dataset generator
│   ├── data_cleaning.py           # cleaning & validation
│   ├── demand_forecasting.py      # forecasting models
│   └── transform_to_normalized.py # flat → 3NF transformer
├── Documentation/
│   ├── Data_Dictionary.md
│   ├── KPI_Definitions.md
│   └── Project_Overview.md
├── Dashboard/
│   └── Supply_Chain_Dashboard.html
├── requirements.txt
└── README.md
```

## Technologies Used

| Layer | Tools |
|---|---|
| Database | Microsoft SQL Server (T-SQL) |
| ETL / Forecasting | Python (pandas, numpy) |
| Business Intelligence | Power BI (DAX, star schema modeling) |
| Visualization | HTML5, CSS3, JavaScript, Chart.js |

## Database Design

The schema is normalized to **Third Normal Form (3NF)** — sales and purchasing data are split into header/detail pairs (`Orders`/`OrderDetails`, `PurchaseOrders`/`PODetails`) to eliminate repeating groups, with all derived values (inventory value, coverage days, margins) computed at query time rather than stored redundantly.

**10 tables**, all One-to-Many relationships:
`Customers → Orders → OrderDetails → Products ← Suppliers`
`Warehouse → Orders / Shipments / PurchaseOrders / Inventory`
`PurchaseOrders → PODetails → Products`

Full column-level reference: [`Documentation/Data_Dictionary.md`](Documentation/Data_Dictionary.md)

## Data Pipeline

```
1. gen_data.py                 → generates 8 raw CSV tables (~96K rows)
2. data_cleaning.py             → fixes nulls, invalid data, outliers; validates integrity
3. transform_to_normalized.py    → splits Orders/PurchaseOrders into header + detail tables
4. Load into SQL Server           → via BULK INSERT or SSMS Import Wizard
5. Run 02_business_queries.sql     → 30 queries for analysis and validation
```

## SQL Analytics

30 queries organized into 10 business domains, using CTEs and window functions (`RANK()`, `SUM() OVER()`, `STDEV()`) for analyses including:
- **ABC Classification** — Pareto revenue-contribution ranking
- **Inventory Turnover** — by category and warehouse
- **Supplier Scorecards** — on-time delivery, lead time variance, cost variance
- **OTIF & Fill Rate** — by carrier, warehouse, and customer segment
- **Stockout & Slow-Moving Analysis** — at-risk and dead-stock identification

Full query set: [`SQL/02_business_queries.sql`](SQL/02_business_queries.sql)

## Demand Forecasting Overview

Per-product monthly demand forecasts using two complementary models:
- **3-Month Moving Average** (baseline)
- **Simple Exponential Smoothing** (α = 0.3)

Each model is scored with **MAE, MAPE, and RMSE** against historical actuals, giving a transparent accuracy comparison per product rather than a single black-box number.

## Dashboard Overview

**Interactive HTML Dashboard** — five report pages built on real, computed aggregates from the dataset:
1. Executive Summary — revenue, profit, OTIF, fill rate trends
2. Inventory Analytics — ABC classification, fast/slow movers, stock value
3. Procurement — supplier spend, reliability, purchase trend
4. Demand Planning — seasonality index, monthly unit trend
5. Logistics — carrier and warehouse OTIF performance

**Power BI** — a complete design package (DAX measures + star schema + bookmarks/drillthrough/tooltip specification) ready to be implemented in Power BI Desktop connected to the SQL Server database.

## Installation Steps

```bash
git clone <your-repo-url>
cd Supply-Chain-Analytics
pip install -r requirements.txt
```

Requirements: Python 3.9+, SQL Server 2019+ (or Azure SQL), Power BI Desktop (optional, for the BI layer).

## How to Run

```bash
# 1. Generate and prepare the data
cd Python
python gen_data.py
python data_cleaning.py
python transform_to_normalized.py
python demand_forecasting.py

# 2. Load into SQL Server
#    Run SQL/01_normalized_schema.sql in SSMS, then import
#    Dataset/normalized/*.csv via Import Flat File Wizard

# 3. Explore the analytics
#    Run SQL/02_business_queries.sql in SSMS

# 4. View the dashboard
#    Open Dashboard/Supply_Chain_Dashboard.html in any browser
```

## Project Screenshots

> _Add screenshots here after generating the dashboard/report views:_
- `screenshots/executive-dashboard.png`
- `screenshots/inventory-dashboard.png`
- `screenshots/procurement-dashboard.png`
- `screenshots/demand-planning-dashboard.png`
- `screenshots/logistics-dashboard.png`
- `screenshots/erd-diagram.png`

## Future Improvements

- Automated inventory planning (safety stock, reorder point, EOQ calculations)
- Automated purchase requisition generation from stock triggers
- Supplier scorecard with weighted composite risk scoring
- Advanced forecasting models (SARIMA, Prophet) for seasonal SKUs
- Live Power BI connection with scheduled data refresh
- Unit tests for the Python ETL pipeline

---

**License:** MIT (or update to your preference) · **Author:** _Your Name_

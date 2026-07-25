import pandas as pd
import pyodbc
from pathlib import Path

# =====================================================
# SQL Server Connection
# =====================================================

conn = pyodbc.connect(
    r"DRIVER={ODBC Driver 17 for SQL Server};"
    r"SERVER=LAPTOP-3OUBE0O7;"          # عدل اسم السيرفر إذا لزم
    r"DATABASE=SupplyChainDB;"
    r"Trusted_Connection=yes;"
)

cursor = conn.cursor()
cursor.fast_executemany = True

# =====================================================
# Dataset Folder
# =====================================================

DATASET = Path(r"D:\SCM_Project_Ready_To_Run\SCM_Project_v2\CSV_Data")

# =====================================================
# Load Order
# =====================================================

tables = [
    "Customers",
    "Suppliers",
    "Warehouse",
    "Products",
    "Orders",
    "OrderDetails",
    "Shipments",
    "PurchaseOrders",
    "PODetails",
    "Inventory"
]

# =====================================================
# Delete Order (Children → Parents)
# =====================================================

delete_order = [
    "Inventory",
    "PODetails",
    "PurchaseOrders",
    "Shipments",
    "OrderDetails",
    "Orders",
    "Products",
    "Warehouse",
    "Suppliers",
    "Customers"
]

print("="*60)
print("Cleaning Database...")
print("="*60)

for t in delete_order:
    cursor.execute(f"DELETE FROM {t}")

conn.commit()

print("Database cleaned.\n")

print("="*60)
print("Loading Data To SQL Server")
print("="*60)

# =====================================================
# Load Data
# =====================================================

for table in tables:

    print(f"\nLoading {table}...")

    file = DATASET / f"{table}.csv"

    # Detect delimiter automatically
    df = pd.read_csv(file, sep=None, engine="python")

    # Remove Identity columns
    for c in ["OrderDetailID", "PODetailID"]:
        if c in df.columns:
            df.drop(columns=c, inplace=True)

    # Convert Dates
    for c in df.columns:
        if "Date" in c:
            df[c] = pd.to_datetime(df[c], errors="coerce")

    # Decimal Columns
    decimal_cols = [
        "CreditLimit",
        "ReliabilityScore",
        "UnitCost",
        "UnitPrice",
        "DiscountPct",
        "Revenue",
        "COGS",
        "Profit",
        "ShippingCost",
        "StandardUnitCost",
        "ActualUnitCost",
        "TotalValue",
        "AvgDailySalesUnits",
        "OperatingCostPerMonth"
    ]

    for c in decimal_cols:
        if c in df.columns:
            df[c] = (
                df[c]
                .astype(str)
                .str.replace(",", "", regex=False)
                .str.strip()
            )
            df[c] = pd.to_numeric(df[c], errors="coerce")
            df[c] = df[c].fillna(0).round(2)

    # Integer Columns
    int_cols = [
        "Quantity",
        "QuantityOrdered",
        "OnHandQty",
        "SafetyStockUnits",
        "ReorderPoint",
        "LeadTimeDays",
        "AvgLeadTimeDays",
        "PaymentTermsDays",
        "CapacityUnits",
        "PromisedLeadTimeDays",
        "ActualLeadTimeDays"
    ]

    for c in int_cols:
        if c in df.columns:
            df[c] = pd.to_numeric(df[c], errors="coerce").fillna(0).astype(int)

    # BIT Columns
    bit_cols = [
        "Discontinued",
        "FullyShipped",
        "OnTime",
        "InFull",
        "OTIF",
        "OnTimeDelivery"
    ]

    for c in bit_cols:
        if c in df.columns:
            df[c] = (
                df[c]
                .replace(
                    {
                        True:1,
                        False:0,
                        "TRUE":1,
                        "FALSE":0,
                        "Yes":1,
                        "No":0
                    }
                )
            )
            df[c] = pd.to_numeric(df[c], errors="coerce").fillna(0).astype(int)

    # Replace NaN
    df = df.where(pd.notnull(df), None)

    # Get SQL Columns
    sql_cols = []

    for row in cursor.columns(table=table):
        if row.column_name not in ["OrderDetailID","PODetailID"]:
            sql_cols.append(row.column_name)

    # Arrange columns exactly like SQL
    df = df[sql_cols]

    cols = ",".join(sql_cols)
    placeholders = ",".join(["?"] * len(sql_cols))

    sql = f"""
    INSERT INTO {table}
    ({cols})
    VALUES ({placeholders})
    """

    try:

        cursor.executemany(sql, df.values.tolist())

        conn.commit()

        print(f"SUCCESS : {len(df):,} rows inserted.")

    except Exception as e:

        conn.rollback()

        print("="*40)
        print("ERROR :", table)
        print(e)
        print("="*40)

        break

cursor.close()
conn.close()

print("\n"+"="*60)
print("DATABASE LOADED SUCCESSFULLY")
print("="*60)
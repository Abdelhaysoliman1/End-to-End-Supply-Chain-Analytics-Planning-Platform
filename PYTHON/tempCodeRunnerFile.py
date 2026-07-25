import pandas as pd
import pyodbc
from pathlib import Path

# ==========================================
# SQL Server Connection
# ==========================================

conn = pyodbc.connect(
    r"DRIVER={ODBC Driver 17 for SQL Server};"
    r"SERVER=LAPTOP-3OUBE0O7;"
    r"DATABASE=SupplyChainDB;"
    r"Trusted_Connection=yes;"
)

cursor = conn.cursor()
cursor.fast_executemany = True

# ==========================================
# Dataset Folder
# ==========================================

DATASET = Path(r"D:\SCM_Project_Ready_To_Run\SCM_Project_v2\CSV_Data")

# ==========================================
# Loading Order
# ==========================================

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

print("=" * 60)
print("Loading Data To SQL Server")
print("=" * 60)

for table in tables:

    print(f"\nLoading {table}...")

    file = DATASET / f"{table}.csv"

    if not file.exists():
        print(f"❌ File not found: {file}")
        continue

    # ======================================
    # Read CSV
    # ======================================

    try:
        df = pd.read_csv(file)
    except:
        df = pd.read_csv(file, sep="\t")

    print(f"Rows: {len(df):,}")

    # Remove identity columns if they exist
    if table == "OrderDetails" and "OrderDetailID" in df.columns:
        df.drop(columns=["OrderDetailID"], inplace=True)

    if table == "PODetails" and "PODetailID" in df.columns:
        df.drop(columns=["PODetailID"], inplace=True)

    # ======================================
    # Get SQL Columns
    # ======================================

    cursor.execute(f"""
        SELECT COLUMN_NAME
        FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_NAME='{table}'
        ORDER BY ORDINAL_POSITION
    """)

    sql_columns = [r[0] for r in cursor.fetchall()]

    if table == "OrderDetails":
        sql_columns.remove("OrderDetailID")

    if table == "PODetails":
        sql_columns.remove("PODetailID")

    print("CSV Columns :", list(df.columns))
    print("SQL Columns :", sql_columns)

    # ======================================
    # Keep matching columns only
    # ======================================

    df = df[sql_columns]

    # Convert NaN to None
    # تنظيف الأعمدة الرقمية
decimal_cols = ["UnitPrice", "DiscountPct", "Revenue", "COGS", "Profit"]

for col in decimal_cols:
    if col in df.columns:
        df[col] = (
            df[col]
            .astype(str)
            .str.replace(",", "", regex=False)
            .str.replace("$", "", regex=False)
            .str.strip()
        )

        df[col] = pd.to_numeric(df[col], errors="coerce").round(2)

# اعرض الصفوف التي تحتوي على قيم غير صالحة
bad = df[df[decimal_cols].isna().any(axis=1)]

print(f"Bad Rows: {len(bad)}")

if len(bad):
    print(bad.head(20))

df = df.where(pd.notnull(df), None)

    columns = ",".join(f"[{c}]" for c in sql_columns)
    placeholders = ",".join("?" for _ in sql_columns)

    sql = f"""
        INSERT INTO dbo.{table}
        ({columns})
        VALUES ({placeholders})
    """

    try:
        cursor.executemany(sql, df.values.tolist())
        conn.commit()

        print(f"✅ {len(df):,} rows inserted.")

    except Exception as e:
        conn.rollback()
        print(f"❌ Error loading {table}")
        print(e)
        break

cursor.close()
conn.close()

print("\n" + "=" * 60)
print("Finished Successfully")
print("=" * 60)










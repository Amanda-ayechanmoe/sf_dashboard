"""
Generate deterministic, intentionally *messy* raw e-commerce data.

The CSVs land in dbt/seeds/ and are loaded by `dbt seed` into the RAW schema
(simulating a COPY INTO / Snowpipe landing zone). The mess is deliberate so the
SILVER layer has real cleaning work to do:

  * duplicate re-ingested rows (later _ingested_at wins)
  * inconsistent casing / whitespace in emails, statuses, segments
  * many spellings of the same country
  * mixed date formats, prices with "$", discounts as "10%" or "0.1"
  * invalid quantities (0 / negative) and null foreign keys

Usage:  python3 data/generate_dummy_data.py
"""
import csv
import math
import random
from datetime import date, datetime, timedelta
from pathlib import Path

random.seed(42)

OUT_DIR = Path(__file__).resolve().parent.parent / "dbt" / "seeds"
START = date(2025, 1, 1)
END = date(2026, 11, 27)
N_CUSTOMERS = 800
N_ORDERS = 8000

FIRST = ["Aung", "Mia", "Liam", "Noah", "Emma", "Olivia", "Ava", "Lucas", "Ethan", "Sofia",
         "Hiro", "Yuki", "Chen", "Wei", "Priya", "Arjun", "Fatima", "Omar", "Lena", "Max",
         "Chloe", "Leo", "Zoe", "Ivy", "Kai", "Nina", "Sam", "Ella", "Ben", "Grace"]
LAST = ["Smith", "Tan", "Lee", "Nguyen", "Garcia", "Muller", "Sato", "Kim", "Patel", "Brown",
        "Wilson", "Martin", "Lopez", "Clark", "Wong", "Khan", "Schmidt", "Dubois", "Rossi", "Silva"]

# canonical code -> (messy spellings, cities, weight)
COUNTRIES = {
    "US": (["US", "usa", "United States", "U.S."], ["New York", "Austin", "Seattle", "Chicago"], 35),
    "GB": (["GB", "UK", "United Kingdom", "u.k."], ["London", "Manchester", "Leeds"], 12),
    "DE": (["DE", "Germany", "deutschland"], ["Berlin", "Munich", "Hamburg"], 10),
    "CA": (["CA", "Canada", "canada "], ["Toronto", "Vancouver", "Montreal"], 9),
    "AU": (["AU", "Australia", "aus"], ["Sydney", "Melbourne", "Brisbane"], 8),
    "SG": (["SG", "Singapore", "sg"], ["Singapore"], 8),
    "JP": (["JP", "Japan", "jpn"], ["Tokyo", "Osaka"], 9),
    "FR": (["FR", "France", "fra"], ["Paris", "Lyon"], 9),
}
SEGMENTS = ["Consumer", "consumer", "CONSUMER ", "Corporate", "corporate", "Small Business", "small_business"]

CATALOG = {
    "Electronics": (["Wireless Earbuds", "Smart Watch", "Bluetooth Speaker", "USB-C Hub", "4K Webcam",
                     "Mechanical Keyboard", "Gaming Mouse", "Portable SSD", "Noise-Cancel Headphones",
                     "E-Reader"], (25, 320)),
    "Home & Kitchen": (["Pour-Over Kettle", "Chef Knife", "Cast Iron Pan", "Air Fryer", "Coffee Grinder",
                        "Bamboo Cutting Board", "Glass Food Containers", "Stand Mixer", "Espresso Cups",
                        "Linen Apron"], (12, 260)),
    "Apparel": (["Merino Tee", "Rain Jacket", "Running Shorts", "Wool Socks", "Denim Jacket",
                 "Hoodie", "Chino Pants", "Beanie", "Trail Shoes", "Linen Shirt"], (10, 180)),
    "Beauty": (["Vitamin C Serum", "SPF 50 Sunscreen", "Clay Mask", "Hand Cream", "Lip Balm Set",
                "Hair Oil", "Face Cleanser", "Night Cream"], (8, 75)),
    "Sports & Outdoors": (["Yoga Mat", "Resistance Bands", "Water Bottle", "Camping Lantern",
                           "Trekking Poles", "Foam Roller", "Daypack 20L", "Jump Rope"], (9, 140)),
    "Books": (["Data Engineering Handbook", "SQL Cookbook", "Designing Dashboards",
               "The Analytics Mindset", "Python for Data", "Cloud Warehousing 101"], (18, 60)),
}
BRANDS = ["Northwind", "Acme", "Lumen", "Kestrel", "Oakridge", "Brightline", "Polar", "Nimbus"]

CHANNELS = [("web", 45), ("mobile_app", 32), ("marketplace", 15), ("retail_store", 8)]
PAYMENTS = ["card", "card", "card", "paypal", "apple_pay", "gift_card", "bank_transfer"]


def weighted(pairs):
    items, weights = zip(*pairs)
    return random.choices(items, weights=weights, k=1)[0]


def messy_date(d):
    r = random.random()
    if r < 0.80:
        return d.strftime("%Y-%m-%d")
    if r < 0.93:
        return d.strftime("%m/%d/%Y")
    if r < 0.98:
        return d.strftime("%d-%b-%Y")       # 05-Mar-2025
    return ""                               # missing


def messy_ts(ts):
    r = random.random()
    if r < 0.85:
        return ts.strftime("%Y-%m-%d %H:%M:%S")
    return ts.strftime("%Y-%m-%dT%H:%M:%SZ")


def ingest_ts(base):
    """Simulated loader timestamp, a little after the business event."""
    return (base + timedelta(hours=random.randint(1, 30), minutes=random.randint(0, 59))).strftime(
        "%Y-%m-%d %H:%M:%S")


def write(name, header, rows):
    path = OUT_DIR / f"{name}.csv"
    with path.open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)
    print(f"  {path.relative_to(OUT_DIR.parent.parent)}  ({len(rows):,} rows)")


def gen_customers():
    rows, signup = [], {}
    codes = list(COUNTRIES)
    weights = [COUNTRIES[c][2] for c in codes]
    for i in range(1, N_CUSTOMERS + 1):
        cid = f"C{i:05d}"
        fn, ln = random.choice(FIRST), random.choice(LAST)
        code = random.choices(codes, weights=weights, k=1)[0]
        spellings, cities, _ = COUNTRIES[code]
        d = START + timedelta(days=int(random.random() ** 1.6 * (END - START).days * 0.9))
        signup[cid] = d
        email = f"{fn}.{ln}{i}@example.com"
        if random.random() < 0.15:
            email = f"  {email.upper()} "
        phone = "" if random.random() < 0.1 else f"+{random.randint(1, 99)}-{random.randint(100, 999)}-{random.randint(1000, 9999)}"
        row = [cid, fn, ln, email, phone, random.choice(spellings), random.choice(cities),
               random.choice(SEGMENTS), messy_date(d), ingest_ts(datetime.combine(d, datetime.min.time()))]
        rows.append(row)
        if random.random() < 0.04:                               # re-ingested with an update
            dup = list(row)
            dup[6] = random.choice(cities)
            dup[7] = random.choice(SEGMENTS)
            dup[9] = ingest_ts(datetime.combine(d + timedelta(days=random.randint(5, 90)), datetime.min.time()))
            rows.append(dup)
    random.shuffle(rows)
    write("raw_customers",
          ["customer_id", "first_name", "last_name", "email", "phone", "country", "city",
           "segment", "signup_date", "_ingested_at"], rows)
    return signup


def gen_products():
    rows, prices = [], {}
    pid = 0
    for category, (names, (lo, hi)) in CATALOG.items():
        for name in names:
            pid += 1
            p = f"P{pid:04d}"
            price = round(random.uniform(lo, hi), 2)
            prices[p] = price
            cost = round(price * random.uniform(0.35, 0.7), 2)
            price_s = f"${price:.2f}" if random.random() < 0.3 else f"{price}"
            cat_s = category.upper() if random.random() < 0.15 else category
            active = random.choice(["true", "TRUE", "Y", "1", "yes"]) if random.random() < 0.92 else random.choice(["false", "N", "0"])
            rows.append([p, f" {name} " if random.random() < 0.1 else name, cat_s, random.choice(BRANDS),
                         price_s, f"{cost}", active, "2025-01-01 00:00:00"])
    write("raw_products",
          ["product_id", "product_name", "category", "brand", "unit_price", "unit_cost",
           "is_active", "_ingested_at"], rows)
    return prices


def order_datetime():
    """Sample an order timestamp with growth trend + weekly + holiday seasonality."""
    span = (END - START).days
    while True:
        day = random.randint(0, span)
        d = START + timedelta(days=day)
        growth = 0.55 + 0.45 * day / span
        weekly = 1.15 if d.weekday() >= 5 else 1.0
        season = 1.6 if (d.month == 11 and d.day >= 20) or d.month == 12 else 1.0
        season *= 1 + 0.08 * math.sin(day / 58.0)
        if random.random() < growth * weekly * season / 1.9:
            hour = random.choices(range(24), weights=[1, 1, 1, 1, 1, 2, 3, 5, 6, 7, 8, 8, 9, 8, 7, 7, 8,
                                                      9, 10, 11, 10, 7, 4, 2], k=1)[0]
            return datetime.combine(d, datetime.min.time()) + timedelta(hours=hour, minutes=random.randint(0, 59),
                                                                        seconds=random.randint(0, 59))


def gen_orders(signup, prices):
    statuses_final = [("delivered", 74), ("shipped", 8), ("placed", 4), ("cancelled", 8), ("returned", 6)]
    cust_ids = list(signup)
    # a fifth of customers are "loyal" and order much more often
    cust_weights = [6 if random.random() < 0.2 else 1 for _ in cust_ids]
    product_ids = list(prices)
    orders, items = [], []
    item_seq = 0
    for i in range(1, N_ORDERS + 1):
        oid = f"O{i:06d}"
        ts = order_datetime()
        cid = random.choices(cust_ids, weights=cust_weights, k=1)[0]
        if signup[cid] > ts.date():                 # can't order before signing up
            ts = datetime.combine(signup[cid], datetime.min.time()) + timedelta(hours=random.randint(8, 22))
            if ts.date() > END:
                ts = datetime.combine(END, datetime.min.time()) + timedelta(hours=12)
        final = weighted(statuses_final)
        if (END - ts.date()).days < 3 and final in ("delivered", "returned"):
            final = "shipped"
        channel = weighted(CHANNELS)
        shipping = 0 if channel == "retail_store" or random.random() < 0.35 else random.choice([4.99, 6.99, 9.99])
        cust_field = "" if random.random() < 0.005 else cid

        def status_fmt(s):
            return random.choice([s, s.upper(), s.capitalize(), f" {s} "])

        # first ingest as 'placed', then a later re-ingest with the final status (CDC style)
        orders.append([oid, cust_field, messy_ts(ts), status_fmt("placed"), channel,
                       random.choice(PAYMENTS), f"{shipping}", ingest_ts(ts)])
        if final != "placed":
            orders.append([oid, cust_field, messy_ts(ts), status_fmt(final), channel,
                           orders[-1][5], f"{shipping}",
                           ingest_ts(ts + timedelta(days=random.randint(1, 6)))])

        n_lines = random.choices([1, 2, 3, 4, 5], weights=[45, 28, 15, 8, 4], k=1)[0]
        for pid in random.sample(product_ids, n_lines):
            item_seq += 1
            qty = random.choices([1, 2, 3, 4], weights=[70, 20, 7, 3], k=1)[0]
            if random.random() < 0.01:
                qty = random.choice([0, -1])                    # bad data
            r = random.random()
            disc = "" if r < 0.7 else random.choice(["0.1", "0.15", "10%", "20%", "0.05"])
            items.append([f"OI{item_seq:07d}", oid, pid, f"{qty}", f"{prices[pid]}", disc, ingest_ts(ts)])

    random.shuffle(orders)
    write("raw_orders",
          ["order_id", "customer_id", "order_ts", "status", "channel", "payment_method",
           "shipping_amount", "_ingested_at"], orders)
    write("raw_order_items",
          ["order_item_id", "order_id", "product_id", "quantity", "unit_price", "discount",
           "_ingested_at"], items)


if __name__ == "__main__":
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print("Writing raw seed files:")
    signup = gen_customers()
    prices = gen_products()
    gen_orders(signup, prices)

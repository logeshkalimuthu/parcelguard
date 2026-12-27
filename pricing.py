"""Start here. All money is in paise (100 paise = 1 rupee)."""

# Destination: (base price including 500 g, extra price per 500 g, delivery days)
ROUTES = {
    "BLR": (4500, 1200, 2),
    "HYD": (5800, 1500, 3),
    "BOM": (7200, 1800, 4),
    "DEL": (9500, 2200, 5),
}
SERVICES = ("standard", "express")


def price(to: str, grams: int, service: str) -> dict[str, int]:
    """Calculate a fictional domestic shipping quote from Chennai."""
    if not isinstance(to, str) or to not in ROUTES:
        raise ValueError("Choose a listed destination")
    # JSON booleans are subclasses of int in Python. Reject them explicitly.
    if type(grams) is not int or not 1 <= grams <= 30000:
        raise ValueError("Weight must be a whole number of grams from 1 to 30000")
    if service not in SERVICES:
        raise ValueError("Choose standard or express")

    base, step, days = ROUTES[to]
    # 500 grams is still the first slab. At 501 grams we charge one extra slab.
    extra_slabs = (grams - 1) // 500
    weight_charge = extra_slabs * step
    express_charge = 0
    if service == "express":
        express_charge = 5500
        days = (days + 1) // 2

    subtotal = base + weight_charge + express_charge
    tax = (subtotal * 18 + 50) // 100  # Round the illustrative 18% tax once.
    return {
        "basePaise": base,
        "weightPaise": weight_charge,
        "expressPaise": express_charge,
        "taxPaise": tax,
        "totalPaise": subtotal + tax,
        "days": days,
    }

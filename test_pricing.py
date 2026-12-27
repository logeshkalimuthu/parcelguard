"""Run just these pricing lessons with python -m unittest -v test_pricing."""

import unittest

from build_demo import rate_table
from pricing import ROUTES, SERVICES, price


class PricingTests(unittest.TestCase):
    def test_mumbai_example(self):
        quote = price("BOM", 2000, "standard")
        self.assertEqual(quote["totalPaise"], 14868)
        self.assertEqual(quote["days"], 4)

    def test_the_first_extra_gram(self):
        self.assertEqual(price("BLR", 500, "standard")["weightPaise"], 0)
        self.assertEqual(price("BLR", 501, "standard")["weightPaise"], 1200)

    def test_invalid_parcels(self):
        for grams in (0, -1, 30001, True, 1.2, "100", None):
            with self.subTest(grams=grams), self.assertRaises(ValueError):
                price("BOM", grams, "standard")
        with self.assertRaises(ValueError):
            price("XXX", 1000, "standard")
        with self.assertRaises(ValueError):
            price("BLR", 1000, "unknown")

    def test_every_supported_input_and_public_table(self):
        table = rate_table()
        for city in ROUTES:
            for service in SERVICES:
                previous = 0
                for grams in range(1, 30001):
                    quote = price(city, grams, service)
                    total = quote["totalPaise"]
                    self.assertEqual(quote, table[city][service][(grams - 1) // 500])
                    self.assertEqual(
                        total,
                        quote["basePaise"]
                        + quote["weightPaise"]
                        + quote["expressPaise"]
                        + quote["taxPaise"],
                    )
                    if grams % 500 == 1:
                        self.assertGreater(total, previous)
                    else:
                        self.assertEqual(total, previous)
                    previous = total

"""Tests for the SQL tools/telemetry.py builds and the filtering it does on the Mac (no network)."""
import unittest

import telemetry

INSTALL = "AAAAAAAA-1111-2222-3333-444444444444"


class EventsSQL(unittest.TestCase):
    def test_server_filters_only_time_name_install(self):
        sql = telemetry.events_sql("keyboard_used", INSTALL, 3)
        self.assertIn("blob1 = 'usage'", sql)
        self.assertIn("blob2 = 'keyboard_used'", sql)
        self.assertIn("index1 = 'aaaaaaaa-1111-2222-3333-444444444444'", sql)
        self.assertIn("INTERVAL '3' DAY", sql)
        self.assertNotIn("JSON", sql)
        self.assertTrue(sql.endswith(f"LIMIT {telemetry.FETCH}"))

    def test_no_filters_still_bounded_by_time(self):
        sql = telemetry.events_sql()
        self.assertIn("INTERVAL '7' DAY", sql)
        self.assertNotIn("blob2 =", sql)

    def test_quote_refused(self):
        with self.assertRaises(SystemExit):
            telemetry.events_sql("x'y")
        with self.assertRaises(SystemExit):
            telemetry.parse_where(["a=b'c"])
        with self.assertRaises(SystemExit):
            telemetry.parse_where(["a') OR 1=1 --=x"])


class WhereOnMac(unittest.TestCase):
    ROWS = [{"fields": '{"mode":"card","n":3,"on":true}'}, {"fields": '{"mode":"full","n":3}'},
            {"fields": "not json"}, {"fields": None}]

    def test_matches_strings_numbers_bools(self):
        f = lambda *w: telemetry.filter_rows(self.ROWS, telemetry.parse_where(w), 10)
        self.assertEqual(len(f("mode=card")), 1)
        self.assertEqual(len(f("n=3")), 2)
        self.assertEqual(len(f("on=true", "mode=card")), 1)
        self.assertEqual(len(f("mode=other")), 0)

    def test_limit_applies_after_filter(self):
        self.assertEqual(len(telemetry.filter_rows(self.ROWS, telemetry.parse_where(["n=3"]), 1)), 1)


if __name__ == "__main__":
    unittest.main()

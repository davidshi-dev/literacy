"""Tests for the SQL tools/telemetry.py builds (no network)."""
import unittest

import telemetry

INSTALL = "AAAAAAAA-1111-2222-3333-444444444444"


class EventsSQL(unittest.TestCase):
    def test_all_filters(self):
        sql = telemetry.events_sql("keyboard_used", ["mode=card"], INSTALL, 3, 5)
        self.assertIn("blob1 = 'usage'", sql)
        self.assertIn("blob2 = 'keyboard_used'", sql)
        self.assertIn("index1 = 'aaaaaaaa-1111-2222-3333-444444444444'", sql)
        self.assertIn("INTERVAL '3' DAY", sql)
        self.assertIn("JSONExtractString(blob13, 'mode') = 'card'", sql)
        self.assertTrue(sql.endswith("LIMIT 5"))

    def test_no_filters_still_bounded_by_time(self):
        sql = telemetry.events_sql()
        self.assertIn("INTERVAL '7' DAY", sql)
        self.assertNotIn("blob2 =", sql)

    def test_quote_stays_a_value(self):
        sql = telemetry.events_sql("x' OR '1'='1", ["a=b\\' OR 1=1 --"])
        self.assertIn(r"blob2 = 'x\' OR \'1\'=\'1'", sql)
        self.assertIn(r"= 'b\\\' OR 1=1 --'", sql)

    def test_bad_field_and_install_refused(self):
        with self.assertRaises(SystemExit):
            telemetry.events_sql(where=["a') OR 1=1 --=x"])
        with self.assertRaises(SystemExit):
            telemetry.events_sql(install="1' OR '1'='1")


if __name__ == "__main__":
    unittest.main()

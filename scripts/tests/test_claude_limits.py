import http.client
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import time
import unittest
import urllib.error
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("claude_limits", Path(__file__).parents[1] / "claude-limits.py")
limits = importlib.util.module_from_spec(spec)
spec.loader.exec_module(limits)


def usage(five_hour=22.0, seven_day=13.0):
    return {
        "five_hour": {"utilization": five_hour, "resets_at": "2026-11-09T00:10:00.327507+00:00"},
        "seven_day": {"utilization": seven_day, "resets_at": "2026-11-15T07:00:00Z"},
        "seven_day_opus": None,
    }


class ClaudeLimitsTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        environment = patch.dict(os.environ, {"CLAUDE_CONFIG_DIR": directory.name})
        environment.start()
        self.addCleanup(environment.stop)

    def write_credentials(self, expires_in=3600):
        limits.credentials_path().write_text(json.dumps({"claudeAiOauth": {
            "accessToken": "TOKEN", "expiresAt": int((time.time() + expires_in) * 1000),
        }}))

    def test_normalizes_windows(self):
        output = limits.normalize(usage())
        self.assertTrue(output["ok"])
        self.assertEqual([(w["label"], w["remaining"]) for w in output["windows"]], [("5h", 78.0), ("7d", 87.0)])
        self.assertEqual(output["windows"][0]["resetsAt"], 1794183000)
        self.assertEqual(output["windows"][1]["resetsAt"], 1794726000)

    def test_clamps_and_skips_invalid_windows(self):
        output = limits.normalize({"five_hour": {"utilization": 130}, "seven_day": {"utilization": True}})
        self.assertEqual(output["windows"], [{"label": "5h", "remaining": 0, "resetsAt": None}])
        with self.assertRaises(ValueError):
            limits.normalize({"five_hour": None})

    def test_missing_or_expired_token_skips_request(self):
        with patch.object(limits, "fetch") as fetch:
            self.assertEqual(limits.read_limits(), limits.UNAVAILABLE)
            self.write_credentials(expires_in=-10)
            self.assertEqual(limits.read_limits(), limits.UNAVAILABLE)
            fetch.assert_not_called()

    def test_valid_token_is_used(self):
        self.write_credentials()
        with patch.object(limits, "fetch", return_value=usage()) as fetch:
            self.assertTrue(limits.read_limits()["ok"])
            fetch.assert_called_once_with("TOKEN")

    def test_rate_limit_keeps_last_value(self):
        self.write_credentials()
        error = urllib.error.HTTPError(limits.USAGE_URL, 429, "Too Many Requests", {}, None)
        with patch("urllib.request.urlopen", side_effect=error):
            self.assertIsNone(limits.read_limits())

    def test_errors_hide_details(self):
        self.write_credentials()
        error = urllib.error.HTTPError(limits.USAGE_URL, 401, "PRIVATE", {}, None)
        with patch("urllib.request.urlopen", side_effect=error):
            self.assertEqual(limits.read_limits(), limits.UNAVAILABLE)
        with patch.object(limits, "fetch", return_value=["unexpected"]):
            self.assertEqual(limits.read_limits(), limits.UNAVAILABLE)

    def test_protocol_errors_do_not_crash_the_watcher(self):
        self.write_credentials()
        for error in (http.client.IncompleteRead(b"x", 5), http.client.BadStatusLine("x"), OverflowError()):
            with patch("urllib.request.urlopen", side_effect=error):
                self.assertEqual(limits.read_limits(), limits.UNAVAILABLE)

    def test_http_error_is_closed(self):
        self.write_credentials()
        for code, expected in ((429, None), (500, limits.UNAVAILABLE)):
            error = urllib.error.HTTPError(limits.USAGE_URL, code, "x", {}, None)
            with patch("urllib.request.urlopen", side_effect=error), patch.object(error, "close", wraps=error.close) as close:
                self.assertEqual(limits.read_limits(), expected)
            close.assert_called_once()


if __name__ == "__main__":
    unittest.main()

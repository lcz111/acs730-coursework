import unittest
from unittest.mock import patch, Mock

import requests
from app import app


class FrontendTests(unittest.TestCase):

    def setUp(self):
        self.client = app.test_client()

    def test_health(self):
        response = self.client.get("/healthz")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json["status"], "ok")

    @patch("app.requests.get")
    def test_backend_success(self, mock_get):
        backend = Mock()
        backend.json.return_value = {
            "service": "acs730-backend",
            "status": "ok",
            "version": "v1"
        }
        mock_get.return_value = backend

        response = self.client.get("/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json["status"], "ok")
        self.assertEqual(
            response.json["backend"]["service"],
            "acs730-backend"
        )
        mock_get.assert_called_once()

    @patch("app.requests.get")
    def test_backend_failure(self, mock_get):
        mock_get.side_effect = requests.ConnectionError(
            "Backend unavailable"
        )

        response = self.client.get("/")

        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json["status"], "degraded")


if __name__ == "__main__":
    unittest.main()

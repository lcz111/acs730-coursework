import os
import requests
from flask import Flask, jsonify

app = Flask(__name__)
VERSION = os.environ.get("APP_VERSION", "dev")
BACKEND_URL = os.environ.get("BACKEND_URL", "")


@app.get("/")
def index():
    try:
        response = requests.get(
            BACKEND_URL + "/api/status",
            timeout=5
        )
        response.raise_for_status()

        return jsonify(
            service="acs730-frontend",
            version=VERSION,
            status="ok",
            backend=response.json()
        ), 200

    except (requests.RequestException, ValueError):
        return jsonify(
            service="acs730-frontend",
            version=VERSION,
            status="degraded",
            error="Backend unavailable"
        ), 503


@app.get("/healthz")
def healthz():
    return {"status": "ok", "version": VERSION}, 200

import os
from fastapi import FastAPI

app = FastAPI()

@app.get("/api/health")
def health():
    return {"status": "ok"}

@app.get("/api/info")
def info():
    return {
        "service": "api",
        "commit": os.getenv("GIT_SHA", "unknown"),
        "pod": os.getenv("HOSTNAME", "unknown"),
        "uid": os.getuid(),          # ← SCC 驗證看這個
    }

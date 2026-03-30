#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

dc() {
  if command -v docker-compose >/dev/null 2>&1; then
    docker-compose "$@"
  else
    docker compose "$@"
  fi
}

echo "[local] Restarting containers (rebuild)..."
dc down

# Clean SQLite sidecars + pipeline lock that can leave dev in a weird state.
rm -f data/fitness.db-shm data/fitness.db-wal data/fitness_pipeline.lock

dc up -d --build

echo "[local] Waiting for API health..."
for i in {1..60}; do
  if curl -fsS "http://127.0.0.1/api/health" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

echo "[local] Running pipeline once (recompute derived + rolling segment bests)..."
dc exec -T worker python services/processing/pipeline.py >/dev/null

echo "[local] Pipeline status:"
dc exec -T worker python - <<'PY'
import sqlite3

db_path = "/app/data/fitness.db"
with sqlite3.connect(db_path) as conn:
    row = conn.execute(
        "SELECT id, status, COALESCE(message,'') FROM pipeline_runs ORDER BY id DESC LIMIT 1"
    ).fetchone()
    if not row:
        raise SystemExit("No pipeline_runs rows found.")
    run_id, status, msg = row
    print(f"  run_id={run_id} status={status}")
    if msg:
        print(f"  message={msg}")
    if status != "ok":
        raise SystemExit(1)
PY

echo "[local] Done. Web/API available at http://127.0.0.1/"


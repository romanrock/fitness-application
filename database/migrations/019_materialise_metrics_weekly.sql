-- Materialise metrics_weekly as a TABLE instead of a VIEW.
-- The hourly pipeline now rebuilds this table after each ingestion run.
-- Queries drop from ~200ms (CTE recomputation) to <5ms (indexed table scan).

DROP VIEW IF EXISTS metrics_weekly;

CREATE TABLE IF NOT EXISTS metrics_weekly (
  user_id       TEXT NOT NULL DEFAULT 'default',
  week          TEXT NOT NULL,
  runs          INTEGER,
  distance_m    REAL,
  moving_s      REAL,
  avg_pace_sec  REAL,
  flat_pace_sec REAL,
  flat_pace_weather_sec REAL,
  avg_hr_norm   REAL,
  cadence_avg   REAL,
  stride_len    REAL,
  eff_index     REAL,
  roll_pace_sec REAL,
  roll_hr       REAL,
  roll_dist     REAL,
  monotony      REAL,
  strain        REAL,
  PRIMARY KEY (user_id, week)
);

CREATE INDEX IF NOT EXISTS idx_metrics_weekly_user_week
  ON metrics_weekly(user_id, week DESC);

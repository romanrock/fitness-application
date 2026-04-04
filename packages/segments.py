from __future__ import annotations

from typing import Dict, List, Optional, Tuple


def sanitize_streams(
    time_s: List[float], dist_m: List[float]
) -> Tuple[List[float], List[float]]:
    """
    Make a monotonic distance stream suitable for rolling-segment search.

    Notes:
    - Strava time stream is elapsed time (includes pauses). Distance typically
      stays constant during pauses. We drop non-increasing distance samples to
      avoid zero/negative dd windows dominating derived metrics.
    - We keep the original time values at the kept samples; this matches how
      Strava computes best-effort windows from streams (elapsed-time based).
    """
    if not time_s or not dist_m or len(time_s) != len(dist_m):
        return [], []
    out_t: List[float] = []
    out_d: List[float] = []
    last_d: Optional[float] = None
    for t, d in zip(time_s, dist_m):
        try:
            t_val = float(t)
            d_val = float(d)
        except (TypeError, ValueError):
            continue
        if last_d is None:
            out_t.append(t_val)
            out_d.append(d_val)
            last_d = d_val
            continue
        if d_val <= last_d:
            continue
        out_t.append(t_val)
        out_d.append(d_val)
        last_d = d_val
    return out_t, out_d


def best_segment_time(
    time_s: List[float], dist_m: List[float], target_m: float
) -> Optional[float]:
    """
    Fastest rolling elapsed-time window that covers target_m (meters).

    Uses a sliding window (two pointers) and linearly interpolates the segment
    end time to the exact distance boundary for better accuracy vs sampling.
    """
    clean_t, clean_d = sanitize_streams(time_s, dist_m)
    if not clean_t or not clean_d or len(clean_t) != len(clean_d):
        return None
    n = len(clean_t)
    if n < 2 or target_m <= 0:
        return None

    j = 1
    best: Optional[float] = None
    for i in range(n - 1):
        if j <= i:
            j = i + 1
        start_d = clean_d[i]
        end_d = start_d + float(target_m)

        while j < n and clean_d[j] < end_d:
            j += 1
        if j >= n:
            break

        # Interpolate the end time at end_d between (j-1) and j.
        d0, d1 = clean_d[j - 1], clean_d[j]
        t0, t1 = clean_t[j - 1], clean_t[j]
        if d1 <= d0:
            continue
        frac = (end_d - d0) / (d1 - d0)
        if frac < 0.0:
            frac = 0.0
        elif frac > 1.0:
            frac = 1.0
        end_t = t0 + frac * (t1 - t0)

        dt = end_t - clean_t[i]
        if dt <= 0:
            continue
        if best is None or dt < best:
            best = dt

    return best


def compute_activity_segments(
    time_s: List[float], dist_m: List[float], targets_m: List[int]
) -> Dict[int, float]:
    out: Dict[int, float] = {}
    for target in targets_m:
        best = best_segment_time(time_s, dist_m, float(target))
        if best is not None:
            out[int(target)] = float(best)
    return out

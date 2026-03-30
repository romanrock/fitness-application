import pytest


def test_best_segment_time_interpolates_to_exact_distance():
    # Constant speed: 100m every 10s. 150m should take 15s, regardless of start.
    from packages.segments import best_segment_time

    time_s = [0.0, 10.0, 20.0, 30.0]
    dist_m = [0.0, 100.0, 200.0, 300.0]
    assert best_segment_time(time_s, dist_m, 150.0) == pytest.approx(15.0, rel=1e-9)


def test_best_segment_time_is_rolling_not_from_start():
    from packages.segments import best_segment_time

    # Build a run with a slow first 512m then a faster steady 5k+.
    warmup_m = 512.0
    warmup_speed = 3.0  # m/s
    fast_dist_m = 5200.0
    fast_speed = 1000.0 / 260.0  # 4:20/km

    time_s = [0.0]
    dist_m = [0.0]
    t = 0.0
    d = 0.0

    def advance(target_d: float, speed: float, step_m: float = 10.0) -> None:
        nonlocal t, d
        while d < target_d - 1e-9:
            d_next = min(target_d, d + step_m)
            t += (d_next - d) / speed
            d = d_next
            time_s.append(t)
            dist_m.append(d)

    advance(warmup_m, warmup_speed)
    advance(warmup_m + fast_dist_m, fast_speed)

    # Best rolling 5k should effectively start after the warmup.
    expected_best_5k = 5000.0 / fast_speed
    best_5k = best_segment_time(time_s, dist_m, 5000.0)
    assert best_5k is not None
    assert best_5k == pytest.approx(expected_best_5k, rel=1e-6)

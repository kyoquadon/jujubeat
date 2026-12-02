"""Tests for the analysis half of split_stems.py (numpy only, no Demucs).
Run: python -m pytest tools/stems
"""
import numpy as np

import split_stems as s

SR = 22050


def clicks(bpm: float, offset: float, seconds: float, eighths: bool = False):
    """Decaying noise bursts on every beat (and optionally every half beat)."""
    rng = np.random.default_rng(0)
    out = np.zeros(int(seconds * SR))
    step = 60.0 / bpm / (2 if eighths else 1)
    t = offset
    k = 0
    while t < seconds - 0.1:
        i = int(t * SR)
        n = int(0.05 * SR)
        amp = 1.0 if k % (2 if eighths else 1) == 0 else 0.4
        out[i:i + n] += rng.standard_normal(n) * np.exp(-np.arange(n) / (0.01 * SR)) * amp
        t += step
        k += 1
    return out


def test_envelope_range_and_rate():
    env = s.envelope(clicks(120, 0.5, 4.0), SR)
    assert len(env) == 4 * s.ENV_RATE
    assert max(env) == 255 and min(env) >= 0


def test_onsets_land_on_the_clicks():
    flux = s.onset_strength(clicks(100, 0.3, 8.0), SR)
    found = np.array(s.pick_onsets(flux))
    truth = 0.3 + np.arange(13) * 0.6
    hits = sum(np.min(np.abs(found - x)) < 0.03 for x in truth)
    assert hits >= 12


def test_candidates_include_true_tempo():
    flux = s.onset_strength(clicks(90, 0.5, 20.0, eighths=True), SR)
    bpms = [c["bpm"] for c in s.tempo_candidates(flux)]
    assert any(abs(b - 90) < 1.5 for b in bpms), bpms
    assert len(bpms) >= 2


def test_tempo_and_offset():
    cands = s.tempo_candidates(s.onset_strength(clicks(90, 0.5, 20.0, eighths=True), SR))
    t = next(c for c in cands if abs(c["bpm"] - 90) < 1.5)
    period = 60 / t["bpm"]
    assert min(abs(t["offset"] - 0.5) % period, period - abs(t["offset"] - 0.5) % period) < 0.04


def test_analyse_shape():
    a = s.analyse({"mix": clicks(120, 0.0, 6.0), "drums": clicks(120, 0.0, 6.0)}, SR)
    assert set(a["tracks"]) == {"mix", "drums"}
    assert "tempo_estimate" in a
    assert a["tempo_candidates"][0] == a["tempo_estimate"]
    assert abs(a["duration"] - 6.0) < 0.01


def test_find_songs_skips_stems_folders(tmp_path):
    (tmp_path / "A.stems").mkdir()
    (tmp_path / "A.stems" / "drums.mp3").write_bytes(b"x")
    (tmp_path / "A.mp3").write_bytes(b"x")
    (tmp_path / "notes.txt").write_text("x")
    found = [p.name for p in s.find_songs([tmp_path])]
    assert found == ["A.mp3"]


def test_long_ogg_writes_in_blocks(tmp_path):
    """Regression: a 3 min OGG written in one call crashed libsndfile 1.2.2."""
    import pytest
    sf = pytest.importorskip("soundfile")
    sr = 44100
    audio = (np.random.default_rng(0).standard_normal((sr * 180, 2)) * 0.1).astype("float32")
    out = tmp_path / "long.ogg"
    s.write_ogg(out, audio, sr)
    info = sf.info(str(out))
    assert abs(info.frames / info.samplerate - 180.0) < 0.05


def test_auto_chart_fits_offset_and_spreads_panels():
    import auto_chart as ac
    bpm, off = 120.0, 0.25
    onsets = [off + k * 0.5 for k in range(64)]         # quarter notes at 120 BPM
    analysis = {"rate": 100, "tracks": {"drums": {"onsets": onsets, "env": [200] * 2000}}}
    offset, notes = ac.draft(analysis, bpm, division=2, density=1.0, seed=3)
    assert abs(offset - off) < 0.01
    assert len({n["n"] for n in notes}) >= 8              # uses many panels
    times = [n["t"] for n in notes]
    singles = [n for n in notes if times.count(n["t"]) == 1]
    for a, b in zip(singles, singles[1:]):
        assert a["n"] != b["n"] or a["t"] == b["t"]       # no same panel twice in a row


def test_auto_chart_merges_and_backs_up(tmp_path):
    import json as _json
    import auto_chart as ac
    song = tmp_path / "07. My Song.mp3"
    song.write_bytes(b"x")
    stems = tmp_path / "07. My Song.stems"
    stems.mkdir()
    onsets = [0.25 + k * 0.5 for k in range(64)]
    (stems / "analysis.json").write_text(_json.dumps(
        {"rate": 100, "tracks": {"drums": {"onsets": onsets, "env": [200] * 4000}}}))
    assert ac.main([str(song), "--bpm", "120"]) == 0
    assert ac.main([str(song), "--bpm", "120", "--preset", "hard"]) == 0
    chart = _json.loads((tmp_path / "07. My Song.memon").read_text())
    assert set(chart["data"]) == {"ADV", "HARD"}
    assert chart["metadata"]["title"] == "My Song"
    assert ac.main([str(song), "--bpm", "120", "--preset", "hard", "--seed", "2"]) == 0
    assert (tmp_path / "07. My Song.memon.bak").exists()
    assert ac.main([str(song), "--bpm", "120", "--preset", "extreme"]) == 0
    chart = _json.loads((tmp_path / "07. My Song.memon").read_text())
    assert set(chart["data"]) == {"ADV", "HARD", "EXT"}
    assert len(chart["data"]["EXT"]["notes"]) >= len(chart["data"]["HARD"]["notes"])

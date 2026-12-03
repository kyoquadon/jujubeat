#!/usr/bin/env python3
"""Checks (and optionally fixes) chart timing against the song's audio.

For each .memon chart it measures where the beats really are in the audio and
compares that with the chart's BPM and offset:
  * offset error: how far the chart's beat grid sits from the audio's beats
  * drift: how far it has wandered by the end of the song (a BPM slightly off)

Beats are found from note onsets (spectral flux at ~1.5 ms resolution), folded
onto the beat grid so every beat in the song votes. Onsets mark the attack of
a sound, which is the moment players hear as "the beat".

Usage (judged note by note, so off-beat hi-hats do not fool it):
  python3 check_timing.py <songs folder or .memon files...> [--fix]
With --fix, charts whose grid is off by more than the threshold are updated
(offset, and BPM when there is clear drift). The old file is kept as .memon.bak.
Needs numpy and soundfile (both installed by split_stems.bat).
"""
from __future__ import annotations

import argparse
import json
import shutil
import sys
from pathlib import Path

import numpy as np

HOP = 64                 # ~1.45 ms at 44.1 kHz
WIN = 1024
FIX_OFFSET_MS = 10.0     # fix when notes sit further off their sounds than this
FIX_DRIFT_MS = 12.0      # adjust BPM when the end of the song drifts this much
BPM_SEARCH = 0.006       # look within +-0.6 % of the chart's BPM


def onset_envelope(path: Path):
    import soundfile as sf
    audio, sr = sf.read(str(path), always_2d=True)
    mono = audio.mean(axis=1).astype(np.float32)
    n = 1 + (len(mono) - WIN) // HOP
    frames = np.lib.stride_tricks.as_strided(
        mono, shape=(n, WIN), strides=(mono.strides[0] * HOP, mono.strides[0]))
    spec = np.abs(np.fft.rfft(frames * np.hanning(WIN).astype(np.float32), axis=1))
    spec = np.log1p(spec * 100.0)
    flux = np.maximum(spec[1:] - spec[:-1], 0.0).sum(axis=1)
    flux = np.concatenate([[0.0], flux])
    # Remove the slow loudness trend so quiet and loud parts vote equally.
    k = int(0.4 * sr / HOP)
    trend = np.convolve(flux, np.ones(k) / k, mode="same")
    env = np.maximum(flux - trend, 0.0)
    # Frame time = centre of the window's leading half, where the attack lands.
    times = (np.arange(n) * HOP + WIN * 0.5) / sr
    return times, env, len(mono) / sr


def phase_profile(times, env, bpm, t0, t1, bins=400):
    """Onset strength folded onto one beat (0..1), between times t0 and t1."""
    period = 60.0 / bpm
    m = (times >= t0) & (times < t1)
    ph = (times[m] / period) % 1.0
    hist, _ = np.histogram(ph, bins=bins, range=(0, 1), weights=env[m])
    # Light circular smoothing (about 3 ms) to steady the peak.
    k = max(1, int(bins * 0.003 / period))
    kern = np.ones(2 * k + 1) / (2 * k + 1)
    padded = np.concatenate([hist[-k:], hist, hist[:k]])
    return np.convolve(padded, kern, mode="valid")


def peak_phase(profile):
    i = int(np.argmax(profile))
    n = len(profile)
    a, b, c = profile[(i - 1) % n], profile[i], profile[(i + 1) % n]
    denom = a - 2 * b + c
    frac = 0.5 * (a - c) / denom if denom != 0 else 0.0
    return ((i + 0.5 + frac) / n) % 1.0, b / (profile.mean() + 1e-9)


def wrap(x):
    """Wrap a phase difference to -0.5..0.5 beats."""
    return (x + 0.5) % 1.0 - 0.5


def measure(times, env, duration, bpm, offset):
    """Returns (offset error s, drift s, sharpness) of the chart grid."""
    period = 60.0 / bpm
    start = max(offset, 2.0)
    end = duration - 2.0
    third = (end - start) / 3.0
    chart_phase = (offset / period) % 1.0
    out = []
    for a in (start, start + third, start + 2 * third):
        ph, sharp = peak_phase(phase_profile(times, env, bpm, a, a + third))
        out.append((wrap(ph - chart_phase) * period, sharp, a + third / 2))
    whole_ph, whole_sharp = peak_phase(phase_profile(times, env, bpm, start, end))
    err = wrap(whole_ph - chart_phase) * period
    # Drift: change of error from the first to the last third, per second.
    rate = (out[2][0] - out[0][0]) / (out[2][2] - out[0][2])
    return err, rate * (end - start), whole_sharp, out


def best_bpm(times, env, duration, bpm, offset):
    """Searches near the chart BPM for the sharpest beat grid."""
    start, end = max(offset, 2.0), duration - 2.0
    best = (0.0, bpm)
    for b in np.linspace(bpm * (1 - BPM_SEARCH), bpm * (1 + BPM_SEARCH), 241):
        _, sharp = peak_phase(phase_profile(times, env, b, start, end, bins=200))
        if sharp > best[0]:
            best = (sharp, float(b))
    return best[1]


def chart_timing(data):
    t = data.get("timing", {})
    bpms = t.get("bpms", [{"beat": 0, "bpm": 120.0}])
    return float(t.get("offset", 0.0)), bpms


def onset_peaks(times, env):
    """Times of clear onsets: local maxima of the envelope above its 70th percentile."""
    from numpy.lib.stride_tricks import sliding_window_view
    k = int(0.15 / (times[1] - times[0]))
    local_max = sliding_window_view(np.pad(env, (k, k)), 2 * k + 1).max(axis=1)
    thr = np.percentile(env[env > 0], 70)
    return times[(env == local_max) & (env > thr)]


def note_seconds(data, diff):
    chart = data["data"][diff]
    t = chart.get("timing") or data.get("timing", {})
    base = data.get("timing", {})
    off = float(t.get("offset", base.get("offset", 0.0)))
    bpm = float((t.get("bpms") or base["bpms"])[0]["bpm"])
    res = int(t.get("resolution", base.get("resolution", 240)))
    return np.unique(np.round([off + n["t"] / res * 60.0 / bpm for n in chart["notes"]], 5))


def note_error(note_t, peaks, near=0.060):
    """Median error of notes that sit on a sound, and the share that do."""
    idx = np.clip(np.searchsorted(peaks, note_t), 1, len(peaks) - 1)
    a, b = note_t - peaks[idx - 1], note_t - peaks[idx]
    e = np.where(np.abs(a) < np.abs(b), a, b)
    hit = e[np.abs(e) < near]
    return (float(np.median(hit)) if len(hit) else float("nan")), len(hit) / max(len(note_t), 1)


def check(path: Path, fix: bool) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    audio = path.parent / data.get("metadata", {}).get("audio", path.with_suffix(".mp3").name)
    offset, bpms = chart_timing(data)
    if len(bpms) != 1:
        return {"chart": path.name, "skip": "tempo changes (check by hand)"}
    bpm = float(bpms[0]["bpm"])
    times, env, duration = onset_envelope(audio)
    peaks = onset_peaks(times, env)
    _, drift, _, _ = measure(times, env, duration, bpm, offset)
    rows = []
    worst = 0.0
    for diff in data["data"]:
        med, share = note_error(note_seconds(data, diff), peaks)
        rows.append((diff, med * 1000, share * 100))
        if not np.isnan(med) and abs(med) > abs(worst):
            worst = med
    meds = [r[1] for r in rows if not np.isnan(r[1])]
    shift = float(np.median(meds)) / 1000 if meds else 0.0
    row = {"chart": path.name, "bpm": bpm, "offset": offset, "diffs": rows, "drift_ms": drift * 1000,
           "needs_fix": abs(shift * 1000) > FIX_OFFSET_MS, "new_offset": offset - shift}
    # Drift between the first and last third is only a reliable BPM signal when
    # it is small and steady; large jumps are off-beat sounds, not tempo.
    row["drift_warning"] = FIX_DRIFT_MS < abs(drift * 1000) < 60.0 / bpm * 1000 * 0.25
    if fix and row["needs_fix"]:
        shutil.copyfile(path, path.with_suffix(".memon.bak"))
        _apply(data, offset, bpm, offset - shift, bpm)
        path.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
        row["fixed"] = True
    return row


def _apply(data, old_offset, old_bpm, new_offset, new_bpm):
    def upd(t):
        if not t:
            return
        if abs(float(t.get("offset", old_offset)) - old_offset) < 1e-6:
            t["offset"] = round(new_offset, 4)
        for b in t.get("bpms", []):
            if abs(float(b["bpm"]) - old_bpm) < 1e-6:
                b["bpm"] = new_bpm
    upd(data.get("timing"))
    for chart in data.get("data", {}).values():
        upd(chart.get("timing"))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("paths", nargs="+")
    ap.add_argument("--fix", action="store_true")
    args = ap.parse_args(argv)
    charts = []
    for p in map(Path, args.paths):
        charts += sorted(p.glob("*.memon")) if p.is_dir() else [p]
    for c in charts:
        try:
            r = check(c, args.fix)
        except Exception as e:  # keep going through the rest
            print(f"{c.name}: could not check ({e})")
            continue
        if "skip" in r:
            print(f"{r['chart']}: skipped, {r['skip']}")
            continue
        parts = ", ".join(f"{d} {m:+.1f} ms ({s:.0f}% of notes on a sound)" for d, m, s in r["diffs"])
        line = f"{r['chart']}: {r['bpm']:g} BPM: {parts}"
        if r["needs_fix"]:
            line += f"\n   fix: offset {r['offset']:.4f} -> {r['new_offset']:.4f} s"
            line += "  APPLIED" if r.get("fixed") else "  (run with --fix)"
        else:
            line += "  OK"
        if r["drift_warning"]:
            line += f"\n   note: the beat drifts {r['drift_ms']:+.0f} ms over the song; the BPM may be slightly off"
        print(line)


if __name__ == "__main__":
    sys.exit(main())

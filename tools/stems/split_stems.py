#!/usr/bin/env python3
"""Split songs into stems (drums, bass, vocals, other) for the chart recorder.

Runs on your own PC. For every song it writes, next to the song:

    My Song.mp3
    My Song.stems/
        drums.ogg  bass.ogg  vocals.ogg  other.ogg
        analysis.json   loudness envelopes, detected hits and a BPM estimate

The recorder finds the .stems folder when you open the song, so you can mute,
solo and see each track on the timeline.

Usage:
    python split_stems.py <song file or folder> [more...] [--force] [--model htdemucs]

A folder is searched for mp3/ogg/wav files (sub-folders too). Songs that already
have stems are skipped unless --force is given.

Needs: pip install demucs soundfile   (no ffmpeg needed)

Timing: songs are decoded with soundfile (libsndfile), which removes the MP3
encoder delay, and stems are written as OGG Vorbis. Measured in Godot 4.7: the
original MP3 and its OGG stems start their first hit within 0.1 ms of each
other. (Decoding through ffmpeg in Demucs and saving MP3 stems put the stems
about 50 ms late, so do not switch back without re-measuring.)
Separation uses Demucs (MIT licensed code, facebookresearch/demucs). The licence
of Demucs' pretrained weights is unclear (possibly research use only), so use
the stems for charting your own copy, and do not ship them in the game.
Stems of songs you do not own the rights to stay on your own machine.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

AUDIO_EXTS = {".mp3", ".ogg", ".wav", ".flac"}
STEMS_SUFFIX = ".stems"
ENV_RATE = 100            # loudness values per second in analysis.json
ANALYSIS_VERSION = 1


# ---- analysis (numpy only, so it can be tested without Demucs) -------------

def envelope(mono, sr: int, rate: int = ENV_RATE):
    """Loudness per 1/rate s, scaled 0..255 (square root for visibility)."""
    import numpy as np
    # Exact frame edges (sr / rate need not be a whole number of samples).
    n = int(len(mono) * rate // sr)
    if n == 0:
        return []
    edges = np.round(np.arange(n + 1) * sr / rate).astype(int)
    sq = np.concatenate([[0.0], np.cumsum(mono.astype(np.float64) ** 2)])
    rms = np.sqrt((sq[edges[1:]] - sq[edges[:-1]]) / np.maximum(edges[1:] - edges[:-1], 1))
    peak = rms.max()
    if peak <= 0:
        return [0] * n
    return [int(v) for v in np.clip(np.sqrt(rms / peak) * 255.0, 0, 255).round()]


def onset_strength(mono, sr: int, rate: int = ENV_RATE):
    """Spectral flux: how much new energy arrives in each 1/rate s frame."""
    import numpy as np
    # About 23 ms window whatever the sample rate (1024 samples at 44.1 kHz).
    n_fft = 1 << int(round(np.log2(0.0232 * sr)))
    if len(mono) < n_fft:
        return np.zeros(0)
    window = np.hanning(n_fft)
    # Frame k is centred on time k / rate, so values line up with the envelope.
    n = int(len(mono) * rate // sr)
    centres = np.round(np.arange(n) * sr / rate).astype(int)
    padded = np.pad(mono, (n_fft // 2, n_fft))
    idx = centres[:, None] + np.arange(n_fft)[None, :]
    frames = padded[idx] * window
    mag = np.log1p(np.abs(np.fft.rfft(frames, axis=1)) * 10.0)
    flux = np.maximum(np.diff(mag, axis=0), 0.0).sum(axis=1)
    flux = np.concatenate([[0.0], flux])
    # Measured on synthetic clicks at 22.05, 44.1 and 48 kHz: with this window
    # the flux peak lands on the hit's own 10 ms frame, so no shift is needed.
    if flux.max() > 0:
        flux = flux / flux.max()
    return flux


def pick_onsets(flux, rate: int = ENV_RATE, min_gap_s: float = 0.06, delta: float = 0.07):
    """Peaks clearly above the local median. Returns times in seconds."""
    import numpy as np
    if len(flux) == 0:
        return []
    w = max(3, int(rate * 0.15))
    pad = np.pad(flux, (w, w), mode="edge")
    med = np.array([np.median(pad[i: i + 2 * w + 1]) for i in range(len(flux))])
    out = []
    last = -1e9
    min_gap = int(min_gap_s * rate)
    for i in range(1, len(flux) - 1):
        if flux[i] >= flux[i - 1] and flux[i] > flux[i + 1] and flux[i] > med[i] + delta:
            if i - last >= min_gap:
                out.append(round(i / rate, 3))
                last = i
    return out


def tempo_candidates(flux, rate: int = ENV_RATE, lo: float = 60.0, hi: float = 220.0,
                     count: int = 4):
    """Likely tempos, best first: [{"bpm", "offset"}, ...]. Estimates only.

    Detection often confuses a song's tempo with half, double, or 2/3 of it
    (Far east nightbird, 180 BPM, scores 120, 89.5 and 181.5 almost equally),
    so several candidates are kept and the player picks the one that fits.
    Each candidate is a peak of the onset autocorrelation; near-duplicates
    (within 3%) are merged. A mild preference for common tempos breaks ties.
    """
    import numpy as np
    if len(flux) < rate * 4:
        return []
    x = flux - flux.mean()
    ac = np.correlate(x, x, mode="full")[len(x) - 1:]
    if ac[0] <= 0:
        return []
    ac = ac / ac[0]
    lags = np.arange(len(ac))
    bpms = np.arange(lo, hi + 0.001, 0.5)
    raw = np.array([np.interp(rate * 60.0 / b, lags, ac) for b in bpms])
    prior = np.exp(-0.5 * (np.log2(bpms / 130.0) / 1.0) ** 2)
    score = raw * (0.85 + 0.15 * prior)
    peaks = [i for i in range(1, len(bpms) - 1)
             if score[i] >= score[i - 1] and score[i] > score[i + 1] and raw[i] > 0.05]
    peaks.sort(key=lambda i: -score[i])
    chosen = []
    for i in peaks:
        b = float(bpms[i])
        if all(abs(b - c) / c > 0.03 for c in chosen):
            chosen.append(b)
        if len(chosen) == count:
            break
    out = []
    for b in chosen:
        # Refine to 0.1 BPM: one beat is only a few 10 ms frames at fast
        # tempos, so also score 2, 4 and 8 beats apart for finer resolution.
        fine = np.arange(b - 2.0, b + 2.01, 0.1)

        def refine_score(f):
            lag = rate * 60.0 / f
            return sum(np.interp(k * lag, lags, ac) for k in (1, 2, 4, 8) if k * lag < len(ac) - 1)

        b = float(fine[np.argmax([refine_score(f) for f in fine])])
        period = rate * 60.0 / b
        best_phase, best_sum = 0.0, -1.0
        for ph in np.arange(0, period, 0.5):
            pos = np.arange(ph, len(flux) - 1, period)
            ssum = np.interp(pos, np.arange(len(flux)), flux).sum()
            if ssum > best_sum:
                best_phase, best_sum = ph, ssum
        out.append({"bpm": round(b, 1), "offset": round(float(best_phase / rate), 3)})
    return out


def estimate_tempo(flux, rate: int = ENV_RATE):
    """The best tempo candidate, or None."""
    c = tempo_candidates(flux, rate)
    return c[0] if c else None


def analyse(tracks: dict, sr: int) -> dict:
    """tracks: name -> mono float array. Returns the analysis.json content."""
    import numpy as np
    out = {"version": ANALYSIS_VERSION, "rate": ENV_RATE, "tracks": {}}
    duration = 0.0
    for name, mono in tracks.items():
        mono = np.asarray(mono, dtype=np.float64)
        duration = max(duration, len(mono) / sr)
        flux = onset_strength(mono, sr)
        out["tracks"][name] = {"env": envelope(mono, sr), "onsets": pick_onsets(flux)}
    out["duration"] = round(duration, 3)
    beat_source = tracks.get("drums")
    if beat_source is None:
        beat_source = tracks.get("mix")
    if beat_source is not None:
        cands = tempo_candidates(onset_strength(np.asarray(beat_source, dtype=np.float64), sr))
        if cands:
            out["tempo_estimate"] = cands[0]
            out["tempo_candidates"] = cands
    return out


# ---- separation ------------------------------------------------------------

def write_ogg(path: Path, audio, sr: int, block: int = 32768) -> None:
    """Writes OGG Vorbis in blocks. libsndfile 1.2.2 crashes the whole Python
    process (no error message) when a long file (about 90 s or more) is written
    in a single call, so never use soundfile.write() for stems."""
    import numpy as np
    import soundfile as sf
    audio = np.ascontiguousarray(audio, dtype=np.float32)
    channels = 1 if audio.ndim == 1 else audio.shape[1]
    with sf.SoundFile(str(path), "w", sr, channels, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(audio), block):
            f.write(audio[i:i + block])


def stems_dir_for(song: Path) -> Path:
    return song.parent / (song.stem + STEMS_SUFFIX)


def reanalyse(song: Path) -> bool:
    """Rebuilds analysis.json from existing stems, without running Demucs."""
    import soundfile as sf
    out_dir = stems_dir_for(song)
    if not out_dir.is_dir():
        print(f"skip (no stems yet): {song.name}")
        return True
    mono = {}
    data, sr = sf.read(str(song), always_2d=True, dtype="float32")
    mono["mix"] = data.mean(axis=1)
    for name in ("drums", "bass", "vocals", "other"):
        p = out_dir / f"{name}.ogg"
        if p.exists():
            d, sr2 = sf.read(str(p), always_2d=True, dtype="float32")
            if sr2 != sr:
                # Analysis works per 1/100 s, so a plain index map is enough here.
                import numpy as np
                idx = (np.arange(int(len(d) * sr / sr2)) * sr2 / sr).astype(int)
                d = d[idx]
            mono[name] = d.mean(axis=1)
    (out_dir / "analysis.json").write_text(json.dumps(analyse(mono, sr), separators=(",", ":")))
    c = json.loads((out_dir / "analysis.json").read_text()).get("tempo_candidates", [])
    print(f"reanalysed: {song.name}  tempo candidates: " + ", ".join(f"{t['bpm']}" for t in c))
    return True


def find_songs(paths: list[Path]) -> list[Path]:
    songs = []
    for p in paths:
        if p.is_dir():
            for f in sorted(p.rglob("*")):
                if f.suffix.lower() in AUDIO_EXTS and not any(
                        part.endswith(STEMS_SUFFIX) for part in f.parts):
                    songs.append(f)
        elif p.suffix.lower() in AUDIO_EXTS:
            songs.append(p)
    return songs


def split(song: Path, model: str, force: bool) -> bool:
    out_dir = stems_dir_for(song)
    if (out_dir / "analysis.json").exists() and not force:
        print(f"skip (has stems): {song.name}")
        return True
    try:
        import numpy as np
        import soundfile as sf
        import torch
        from demucs.api import Separator
        from demucs.audio import convert_audio
    except ImportError:
        print("Demucs is not installed. Run:  pip install demucs soundfile", file=sys.stderr)
        return False
    print(f"splitting: {song.name}  (this takes a while on a CPU)")
    data, sr_in = sf.read(str(song), always_2d=True, dtype="float32")   # (frames, channels)
    sep = Separator(model=model, progress=True)
    sr = sep.samplerate
    wav = convert_audio(torch.from_numpy(np.ascontiguousarray(data.T)), sr_in, sr, sep.audio_channels)
    origin, stems = sep.separate_tensor(wav, sr)
    out_dir.mkdir(parents=True, exist_ok=True)
    mono = {"mix": origin.mean(0).numpy()}
    for name, w in stems.items():
        audio = np.clip(w.numpy().T, -1.0, 1.0)
        write_ogg(out_dir / f"{name}.ogg", audio, sr)
        mono[name] = w.mean(0).numpy()
    (out_dir / "analysis.json").write_text(json.dumps(analyse(mono, sr), separators=(",", ":")))
    t = json.loads((out_dir / "analysis.json").read_text()).get("tempo_estimate")
    if t:
        cands = json.loads((out_dir / "analysis.json").read_text()).get("tempo_candidates", [])
        print("  done. tempo candidates: " + ", ".join(f"{c['bpm']}" for c in cands) + " BPM")
    return True


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("paths", nargs="+", type=Path)
    ap.add_argument("--force", action="store_true", help="redo songs that already have stems")
    ap.add_argument("--model", default="htdemucs", help="Demucs model (htdemucs, htdemucs_ft)")
    ap.add_argument("--reanalyse", action="store_true",
                    help="only rebuild analysis.json (waveforms, hits, tempo) from existing stems")
    args = ap.parse_args(argv)
    songs = find_songs(args.paths)
    if not songs:
        print("No mp3, ogg, wav or flac files found.")
        return 1
    failed = []
    for song in songs:
        try:
            ok = reanalyse(song) if args.reanalyse else split(song, args.model, args.force)
            if not ok:
                failed.append(song.name)
        except Exception as e:  # keep going with the other songs
            print(f"  FAILED: {song.name}: {type(e).__name__}: {e}", file=sys.stderr)
            failed.append(song.name)
    if failed:
        print(f"\n{len(failed)} song(s) failed: " + ", ".join(failed))
    else:
        print(f"\nAll {len(songs)} song(s) have stems.")
    return 0 if not failed else 2


if __name__ == "__main__":
    sys.exit(main())

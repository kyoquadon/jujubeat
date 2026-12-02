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


def estimate_tempo(flux, rate: int = ENV_RATE, lo: float = 60.0, hi: float = 200.0,
                   prior_bpm: float = 110.0, prior_octaves: float = 0.6):
    """BPM and beat-0 offset (s) from the onset strength. An estimate only.

    Hits on every half or third of a beat make several tempos line up equally
    well (for example 60, 90 and 180 BPM for a 90 BPM song with eighth-note
    hi-hats), so the autocorrelation score is weighted towards the range most
    songs sit in (log-normal around prior_bpm). Half or double the result if
    it feels wrong.
    """
    import numpy as np
    if len(flux) < rate * 4:
        return None
    x = flux - flux.mean()
    ac = np.correlate(x, x, mode="full")[len(x) - 1:]
    if ac[0] <= 0:
        return None
    ac = ac / ac[0]
    lags = np.arange(len(ac))
    best_bpm, best_score = None, -1e18
    for bpm10 in range(int(lo * 10), int(hi * 10) + 1):
        bpm = bpm10 / 10.0
        lag = rate * 60.0 / bpm
        if lag >= len(ac) - 1:
            continue
        prior = np.exp(-0.5 * (np.log2(bpm / prior_bpm) / prior_octaves) ** 2)
        score = float(np.interp(lag, lags, ac)) * prior
        if score > best_score:
            best_bpm, best_score = bpm, score
    if best_bpm is None:
        return None
    period = rate * 60.0 / best_bpm
    # Phase: which offset within one beat lines up best with the hits.
    best_phase, best_sum = 0.0, -1.0
    for p in np.arange(0, period, 0.5):
        pos = np.arange(p, len(flux) - 1, period)
        s = np.interp(pos, np.arange(len(flux)), flux).sum()
        if s > best_sum:
            best_phase, best_sum = p, s
    return {"bpm": round(float(best_bpm), 2), "offset": round(float(best_phase / rate), 3)}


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
        tempo = estimate_tempo(onset_strength(np.asarray(beat_source, dtype=np.float64), sr))
        if tempo:
            out["tempo_estimate"] = tempo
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
        print(f"  done. tempo estimate {t['bpm']} BPM, offset {t['offset']} s")
    return True


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("paths", nargs="+", type=Path)
    ap.add_argument("--force", action="store_true", help="redo songs that already have stems")
    ap.add_argument("--model", default="htdemucs", help="Demucs model (htdemucs, htdemucs_ft)")
    args = ap.parse_args(argv)
    songs = find_songs(args.paths)
    if not songs:
        print("No mp3, ogg, wav or flac files found.")
        return 1
    failed = []
    for song in songs:
        try:
            if not split(song, args.model, args.force):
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

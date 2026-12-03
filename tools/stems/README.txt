Stem splitter: separates each song into drums, bass, vocals and other, so the
chart recorder can play tracks on their own and show the drum hits on the
timeline.

1. Install Python 3.12 or newer from python.org. During install, tick
   "Add python.exe to PATH".
2. Put your songs in the songs folder next to jujubeat.exe.
3. Double-click split_stems.bat. The first run downloads about 1 GB of
   packages (one time only; if the connection drops, run it again and it
   picks up where it stopped). Each song then takes roughly a minute on a normal
   PC. You can also drag a single song or folder onto split_stems.bat.
4. Open the song in the chart recorder. The Tracks row lets you hear the full
   mix or any stem, choose which waveform to show, and use the detected tempo.

Each song gets a "<song name>.stems" folder beside it. Delete that folder to
split the song again (or run: split_stems.bat --force "<song file>").

Separation uses Demucs (facebookresearch/demucs, MIT licensed code). The
licence of its trained models is unclear and may be research use only, so the
stems are for charting your own copy of a song. Do not share or ship them.

Draft a practice chart (optional): after splitting, auto_chart.py places
notes on the drum hits of a song so you have something to play and edit:
   .venv\Scripts\python.exe auto_chart.py "..\songs\My Song.mp3" --bpm 173
It writes "My Song.memon" next to the song (use the song's real BPM). Add
--preset hard (HARD) or --preset extreme (EXT, also follows melody and bass);
each is added to the same file, so all difficulties live side by side. If a chart of
that difficulty already exists, it is backed up to "My Song.memon.bak" first.
The chart is generated from the audio, so edit it in the recorder to make it good.

Check a chart's timing (optional): after charting, this measures every note
against the sounds in the song and reports how far off they sit:
   .venv\Scripts\python.exe check_timing.py "..\songs"
Anything under about 10 ms is fine. Add --fix to shift charts that are further
off (the old chart is kept as .memon.bak). If the whole game feels early or
late on every song, that is your device's audio delay: use Settings, CALIBRATE.

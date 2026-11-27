# NauticMixxx 2.6 Stems patches

Applied in order to Mixxx 2.6 at commit dfec39a (2.6 branch, 26 Nov 2026):

- `0001-nauticmixxx-on-mixxx-2.6.patch`: all 49 NauticMixxx 2.0 patches
  ported to Mixxx 2.6 in one patch. Waveform renderers were rebuilt for 2.6's
  rendergraph (new `WaveformRendererRekordbox`, two-colour beat grid, RX3
  playhead and triangles); slip, release FX and emergency loop count frames per
  channel so stem decks work; 2.6 now provides the WASAPI default output and
  preference-page fixes our patches used to carry.
- `0002-nauticmixxx-2.6-stems-fork-identity.patch`: app name
  `NauticMixxx2.6Stems` (own settings folder and library), updater pointed at
  this repository.

- `0003-stems-generator.patch`: prepares stems from any track
  (`src/stems/`): decode with Mixxx's sound sources, separate with HTDemucs
  (Mixxx's ONNX export, ONNX Runtime with DirectML on the GPU and a CPU
  fallback), write an NI `.stem.mp4` (five AAC tracks plus the `stem`
  manifest) into `<settings>/stems/`. The 304 MB model is downloaded once and
  checked against its SHA-256.

- `0004-stems-in-browse.patch`: BROWSE MENU (UTILITY) STEMS section:
  prepare the selected track or the whole list, queue status, cancel. Track
  rows show four stem dots when ready, a percentage while running; the header
  shows the queue. Loading a prepared track plays its stem file
  (`CachingReaderWorker`) and reads its stem info (`Track`), while cues, beat
  grid and waveform stay those of the track.

The original 2.5.6 patch series is kept in `archive-mixxx-2.5.6/`.
Status: merged and reviewed, not yet compiled. The Windows installer packaging
still uses NauticMixxx 2.0's folders and must be renamed before installing.

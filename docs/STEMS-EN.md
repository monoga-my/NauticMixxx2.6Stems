# Stems in NauticMixxx 2.6 Stems

NauticMixxx 2.6 Stems is built on Mixxx 2.6, which plays NI stem files: one
file holding the full mix plus four parts (drums, bass, instruments, vocals),
each with its own mute and volume. NauticMixxx can make those files itself.

It installs next to NauticMixxx 2.x, with its own program folder, settings and
library (`%LOCALAPPDATA%\NauticMixxx2.6Stems`), so the two never touch.

## Preparing stems

1. In BROWSE, open a playlist (or any track list) and highlight a track.
2. Open **MENU** (UTILITY) and go to **STEMS**:
   - **PREPARE STEMS: SELECTED TRACK**
   - **PREPARE STEMS: WHOLE LIST** (every track in the list on screen)
   - **STEM QUEUE** shows what is happening; **CANCEL STEM QUEUE** stops it.
3. The first time, NauticMixxx downloads the separation model (HTDemucs,
   304 MB, from Mixxx's own repository) and checks its SHA-256.
4. Tracks are separated one at a time in the background. The BROWSE header
   shows **STEMS: n LEFT · %**, and each track row shows its percentage, then
   four coloured dots when its stems are ready.

Stem files are kept in `%LOCALAPPDATA%\NauticMixxx2.6Stems\stems`
(about 40 MB per track). Your USB is never written to.

Separation runs on the Ally X's Radeon graphics through DirectML when it can,
and falls back to the CPU otherwise (slower: a few minutes per track).

## Playing stems

Load a prepared track as usual. The deck plays its stem file; cues, beat grid
and the rekordbox waveform are still the USB track's.

- **Screen:** the DECK panel shows **INST BASS DRUM VOC** tags. Tap one to mute
  or unmute that part; a muted part's tag goes dark.
- **XDJ-R1:** press **MODE** until its light blinks (HOT CUE, then KEY, then
  STEMS). Then:

  | Button | Part | SHIFT + button |
  | --- | --- | --- |
  | A | Instruments | solo; again = all back |
  | B | Bass | solo |
  | C | Drums | solo |
  | CALL | Vocals | solo |

  A button is lit while its part is audible. Press MODE again for hot cues.

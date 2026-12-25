# Legacy Static PipeWire Preset Files (Archived)

These five individual PipeWire `filter-chain` configuration files (`maxxsense.conf`, `music.conf`, `movies.conf`, `voice.conf`, `gaming.conf`) were used by an earlier prototype that restarted `dell5323-maxxaudio.service` on every mode switch.

They are **no longer installed or used** because restarting the service briefly disconnected `dell5323_maxxaudio_sink` and paused active playback.

The active implementation uses the single unified persistent graph in:
- `maxxaudio/configs/pipewire/dell5323-maxxaudio.conf`
updated live in-place by `maxxaudio/src/dell5323-audio-mode` via `pw-cli set-param`.

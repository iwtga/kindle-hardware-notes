# Kindle Paperwhite 2024 (PW6) display measurements

E-ink timings for the Kindle Paperwhite 12th gen (codename `sangria`, MediaTek `bellatrix4`, 1272x1696, 8bpp), taken for KOReader. Written with Claude Code.

Conditions: firmware 5.17.1.0.4, kernel 5.15.41, panel at 29 °C, KOReader v2026.07.2 open but idle. The driver's "fast mode" was left as KOReader sets it.

## Refresh modes (`tools/wfbench.lua`, 7 rounds, median)

Time from sending the update until the driver reports it complete:

| Waveform | Full page | One key (112x128) |
|---|---|---|
| GLR16 full (KOReader page turn) | 204 ms | 204 ms |
| GL16 partial | 204 ms | 205 ms |
| AUTO partial (KOReader UI) | 251 ms | 252 ms |
| GC16 full (KOReader flash) | 252 ms | 251 ms |
| DU partial | 134 ms | 134 ms |
| A2 partial (KOReader key flash) | not measured | 99 ms |

For this content (black strokes with grey edges) AUTO took as long as GC16, not GL16. Timings don't show ghosting or image quality.

## Keyboard typing (`tools/keybench.lua`)

Replays KOReader's updates for five taps. It is a simulation: KOReader's own drawing time is not included. The CSV has all six variants, 3 rounds each.

## Confirmed on this device

`/sys/class/backlight/fp9967-bl0` is the warm LED and `fp9967-bl1` the cool one.

## Running

Copy a script to `/tmp` on the Kindle, leave KOReader idle, then from `/mnt/us/koreader`: `LD_LIBRARY_PATH=libs ./luajit /tmp/wfbench.lua 7`. The screen flashes, then your page is put back.

License: AGPL-3.0, like KOReader, whose driver bindings the scripts load.

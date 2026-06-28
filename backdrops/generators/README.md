# Animated wallpaper generators

Each `*.py` script writes raw RGB24 frames to stdout. Pipe them into `ffmpeg`
to produce a looping GIF. No third-party Python deps (pure stdlib); only
`ffmpeg` is required for encoding.

## Encode commands

```bash
cd ~/.config/wezterm/backdrops

# Matrix digital rain
python3 generators/matrix.py | ffmpeg -y -f rawvideo -pixel_format rgb24 \
  -video_size 960x588 -framerate 14 -i - \
  -filter_complex "[0:v]split[a][b];[a]palettegen=max_colors=64:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=3" \
  -loop 0 matrix-rain.gif

# Rick & Morty portal (swirling green vortex)
python3 generators/portal.py | ffmpeg -y -f rawvideo -pixel_format rgb24 \
  -video_size 460x288 -framerate 16 -i - \
  -filter_complex "[0:v]split[a][b];[a]palettegen=max_colors=80:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
  -loop 0 portal.gif

# Rust gear logo
python3 generators/rust.py | ffmpeg -y -f rawvideo -pixel_format rgb24 \
  -video_size 460x288 -framerate 16 -i - \
  -filter_complex "[0:v]split[a][b];[a]palettegen=max_colors=48:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
  -loop 0 rust.gif

# Go gopher
python3 generators/go.py | ffmpeg -y -f rawvideo -pixel_format rgb24 \
  -video_size 460x288 -framerate 16 -i - \
  -filter_complex "[0:v]split[a][b];[a]palettegen=max_colors=48:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
  -loop 0 go.gif

# Rick & Morty running chase scene (stylized original sprites).
# Rendered at 2x (1280x640) then downscaled to 640x320 with lanczos for
# anti-aliased, higher-quality edges.
python3 generators/rickmorty_chase.py | ffmpeg -y -f rawvideo -pixel_format rgb24 \
  -video_size 1280x640 -framerate 24 -i - \
  -filter_complex "scale=640:320:flags=lanczos,split[a][b];[a]palettegen=max_colors=160:stats_mode=full[p];[b][p]paletteuse=dither=sierra2_4a" \
  -loop 0 rickmorty-chase.gif
```

## Nerdy pack (rendered 2x, downscaled with lanczos)

These share `_gfx.py` (a tiny software rasterizer). General form:

```bash
python3 generators/<name>.py | ffmpeg -y -f rawvideo -pixel_format rgb24 \
  -video_size <RENDER_W>x<RENDER_H> -framerate <FPS> -i - \
  -filter_complex "scale=<OUT_W>:<OUT_H>:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=sierra2_4a" \
  -loop 0 <name>.gif
```

| name | render | out | fps |
|------|--------|-----|-----|
| `helix`     | 840x720  | 420x360 | 20 |
| `orbits`    | 960x600  | 480x300 | 20 |
| `network`   | 1040x600 | 520x300 | 16 |
| `life`      | 960x600  | 480x300 | 12 |
| `chess`     | 840x840  | 420x420 | 16 |
| `synthwave` | 1120x640 | 560x320 | 16 |
| `tribble`   | 960x600  | 480x300 | 20 |
| `critter`   | 960x600  | 480x300 | 20 |

## Notes

- These are original, copyright-safe stylized animations.
- For a show-accurate "real" Rick & Morty wallpaper, use an actual clip/GIF from
  the series (copyrighted; personal use). See `rickmorty-real.gif`.
- All `*.gif` files in `backdrops/` use a lighter overlay (opacity 0.78) via
  `utils/backdrops.lua` so the motion stays visible behind terminal text.

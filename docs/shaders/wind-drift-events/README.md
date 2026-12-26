# Wind Drift Events — OBS Shaderfilter

A stateless wind-driven particle effect with seven procedural shapes for stream alerts and atmosphere.

Loadable shader: [`data/myrqyry/wind-drift-events.shader`](../../../data/myrqyry/wind-drift-events.shader)

The shader is its own 2D analytic implementation, inspired by the wind, gust, per-particle tumbling and vortex ideas in [Profesor Shader's Godot example](https://github.com/profesorshader/shader-wind-driven-falling-leaves-petals-feathers) (MIT, copyright 2026 Profesor Shader). The upstream license is preserved as `LICENSE-MIT.txt` beside this guide. It does **not** port Godot's GPU particle state machinery or 3D renderer.

## Use as an alert overlay — recommended

1. Add an **Image Source** to OBS, selecting the included **`transparent-1920x1080.png`**. It contains transparent pixels, not a static picture. Scale it to your canvas if needed.
2. Add a **User-defined shader** filter to that image source. Select the shader file linked above, leave **Override Entire Effect** **OFF**, and choose **Reload Effect**.
3. Keep the source/scene item visible. Choose **Burst on enable** and leave the shader filter disabled between alerts. Enable the **filter** to trigger a new burst; disable/re-enable it for subsequent alerts.
4. In OBS hotkeys or your stream-event automation, toggle the filter's enabled state. If your automation toggles the entire source's visibility instead, prefer a custom source activation test first: visibility does not necessarily reset the filter's `elapsed_time_enable` timer.
5. Set Shape, Amount, Size, wind and tint. The default 12 particles and max 24 are conservative for a live stream.
6. For continuous floating particles, change Playback to **Continuous** and leave the filter enabled.

The plugin also offers **Shader Source** (a standalone generative source), if you want a full-screen overlay without an image source. Set its width/height to your canvas and enable **Transparent overlay only**. Its burst restart behavior with scene visibility has *not* been verified; the filter-enable workflow above is the supported trigger concept.

### Applying directly to a camera or video source

The **Transparent overlay only** checkbox defaults **OFF**. In this mode the shader composites particles over the original image rather than replacing it with transparent pixels. Keep that setting when filtering a webcam. For an independent overlay you can toggle the checkbox ON; transparent particles require transparent-capable compositing of the parent source.

## Parameters

- **Playback:** finite burst on filter-enable or continuous drifting.
- **Shape:** cupped sakura petals, serrated leaves with branching veins, ivory feathers with curved shafts and barbs, five-lobed maple leaves, winged maple seeds (samaras), five-petal blossoms, or forked snow crystals. **Mixed shapes** assigns them in a seeded rotation; set **Particle count** to at least seven to include every shape in the cycle. Fine details soften as particles get smaller or turn edge-on.
- **Particle count:** 1–24; **12** by default. Each output pixel evaluates at most 24 candidates; count affects GPU load.
- **Particle size:** normalized by canvas height (default 0.016).
- **Fall speed:** changes downward travel speed in both modes; in Continuous, particles traverse the whole frame before respawning.
- **Wind direction/force:** angled cumulative drift.
- **Gust variation:** periodic nonuniform displacement, integrated relative to the spawn point.
- **Swirl:** curved lateral motion.
- **Tumbling:** individual angles and foreshortening produce fluttering depth cues.
- **Burst duration:** 1–15 seconds. Particles fade into the upper frame during a staggered release, then the entire burst fades out by the selected time. This setting has no effect in Continuous.
- **Opacity**, **Color tint**, **Arrangement seed**.
- **Transparent overlay only:** OFF by default to preserve the camera. ON outputs premultiplied RGBA without sampling the original image.
- **Depth softening:** optionally softens the edges of near and far particles while keeping the middle of the depth range sharper.
- **Dark contrast halo:** optionally draws a soft, dark edge behind particles for legibility on bright footage. This evaluates a second shape mask, so leave it off when GPU budget is tight.
- **Blend in linear light:** opt in for SDR sRGB footage. The shader blends in linear space, then encodes to sRGB and returns premultiplied output. Leave it off for already-linear or extended-range input. In **Transparent overlay only** mode this affects overlaps within the overlay; OBS still composites that overlay onto the scene.

A shader parameter can be animated or set externally through whatever filter-control automation is available in OBS. This implementation does *not* include an OBS WebSocket bridge, follow/subscribe detection, or external alert binding.

## Architecture and boundaries

The HLSL-style shader uses a single `mainImage` function inside Shaderfilter's existing OBS effect template. Each particle derives initial attributes deterministically from its index and seed. Positions, wind, initial phase, tumble and silhouette are recomputed from the plugin's time uniform; there is no simulation buffer or persistent particle state.

In **Burst** mode, the shader reads `elapsed_time_enable`, which is reset in Shaderfilter's `shader_filter_tick` when a filter transitions from disabled to enabled. In **Continuous** mode it reads `elapsed_time`. It reduces the incoming clock to bounded travel and gust phases before evaluating motion. This reduces large-number math inside the shader but cannot recover precision already lost in the host's float clock. Horizontal drift wraps outside the frame.

The loop still checks up to 24 particles per pixel. It skips the loop for inactive bursts and zero opacity, defers lateral-motion hashes until after vertical rejection, and can exit early once enough foreground opacity has accumulated. Depth jitters within nonoverlapping ranges, so larger foreground particles composite first without a sort. The seed now hashes the particle index and seed jointly, so old seeds give a different arrangement. No textures are needed to draw particles.

Shaderfilter's default **DrawAlphaDivide** path supplies straight source RGB to the shader. Composite mode samples it once and applies source alpha once. The shader returns premultiplied RGB, including for Shader Source, which blends with **ONE / INV_SRC_ALPHA**.

### What is verified

`xvfb-run -a python3 tests/verify_wind_drift_events.py` reconstructs the Shaderfilter wrapper and its OpenGL `[loop]` processing. Linux OpenGL readbacks check burst onset and expiry for all shape settings, continuous motion independent of burst duration, motion at synthetic 12-hour clock values, the three optics controls, and exact-once premultiplication of partial-alpha input within one 8-bit code value.

**Not yet established:** interactive OBS preview and enable/re-enable behavior, streaming automation, other graphics backends, and 1080p60/4K60 performance. Begin with 8–12 particles and monitor OBS rendering lag before increasing count.

## Roadmap

The core hardening pass retains the existing 24-particle engine. The next creator-facing pass can add coherent gusts, seasonal shape mixes, focal-zone controls, and automatic repeating bursts. A separate high-density grid and custom sprite path need their own verification: grid cells must conservatively bound each sprite's motion, rotation, and halo before a fixed neighbor count is safe. Compare GPU frame times before treating higher density as a performance win.

## Example directory packaging

The shader can be loaded directly from the path above. The guide, original MIT license and optional transparent image stay under `docs/shaders/wind-drift-events/`.

# Web build pipeline

How the browser-playable Terra Sentinel is built, tested locally, and deployed to GitHub Pages. The pipeline lives under `tools/web/` (local) and `.github/workflows/web.yml` (CI).

## Quick reference

```bash
./tools/web/build.sh         # build into build/web/ (~40 MB)
./tools/web/test_local.sh    # build + serve + headless-Chrome smoke (~30 s)
```

Both commands assume `godot` is on `PATH` and Web export templates are installed (see below).

## One-time setup

Two things have to happen once per dev machine and cannot be automated cleanly:

### 1. Install Godot 4.6.3 Web export templates

Either via the editor — **Editor → Manage Export Templates → Download and Install Templates** — or by hand:

```bash
mkdir -p ~/Library/Application\ Support/Godot/export_templates/4.6.3.stable   # macOS
# (Linux: ~/.local/share/godot/export_templates/4.6.3.stable)

curl -L -o /tmp/godot_templates.tpz \
    https://github.com/godotengine/godot/releases/download/4.6.3-stable/Godot_v4.6.3-stable_export_templates.tpz
unzip -q /tmp/godot_templates.tpz -d /tmp/godot_tpl_extract
cp /tmp/godot_tpl_extract/templates/* \
   ~/Library/Application\ Support/Godot/export_templates/4.6.3.stable/
```

Templates are ~400 MB. CI doesn't need this step — the workflow uses `barichello/godot-ci:4.6.3` which ships them pre-baked.

### 2. Install puppeteer-core (only for `test_local.sh`)

```bash
npm install
```

This populates `node_modules/` with puppeteer-core (~38 MB). puppeteer-core uses your installed Chrome — it does NOT download its own Chromium. macOS ships Chrome at the expected path; on Linux, set `CHROME=/usr/bin/google-chrome` or similar before running the harness.

`tools/web/test_local.sh` auto-runs `npm install` on first use, so the manual step is optional.

## What the local harness does

`tools/web/test_local.sh` chains five checks:

1. **Build** — `godot --headless --export-release "Web Single-threaded"` writes six artifacts to `build/web/`. Validates each is present and non-empty. Tolerates a known Godot 4.6.3-on-macOS cleanup-time segfault that fires AFTER successful export (`signal 11 in ObjectDB::cleanup`); the artifacts are already on disk by then. See the inline comment in `build.sh`.
2. **Serve** — spins up `python3 -m http.server --directory build/web 8081` in the background (trapped on exit). Single-threaded export does NOT require COOP/COEP headers, so a plain server works.
3. **HTTP sanity** — `curl -fsS` each of the required artifacts to confirm 200 over HTTP. Catches the case where the export preset name in `build.sh` doesn't match `export_presets.cfg` and silently writes to the wrong location.
4. **Headless smoke** — `node tools/web/smoke.js` drives Chrome via puppeteer-core, waits for Godot's `Godot Engine v4.<…>` banner in the page console, screenshots, then asserts:
   - no `Uncaught` / `ReferenceError` / `TypeError` / `WebAssembly` errors in the captured console;
   - the screenshot file is > 5 KB (rules out a blank canvas);
   - the post-boot screenshot is preserved at `build/web/_smoke.png` for human eyeball verification.
5. **Cleanup** — server killed, temp files removed.

### Why puppeteer (not just `chrome --screenshot`)

Plain `chrome --headless=new --screenshot` takes the screenshot on the `load` event, which fires BEFORE wasm finishes streaming. The captured PNG would be the loader page, not the booted game. Puppeteer's CDP-level wait-for-console-message lets us screenshot AFTER Godot has actually started.

We deliberately don't simulate a click in the smoke. The pre-gesture screenshot captures the title screen as the game first renders it — proving the canvas painted real content. Audio (browser-gated on user gesture) and IndexedDB persistence stay in the manual verification step.

### What the harness deliberately does NOT catch

| Failure class | Why not caught | Where it's caught |
|---|---|---|
| Audio doesn't actually play | Browser autoplay policy gates AudioContext on a user gesture; the smoke is pre-gesture. | Manual browser test. |
| Gameplay logic regressions | No Space press, no game session in the smoke. | `runtests.sh` (the full gdUnit4 suite) — runs as a separate CI job. |
| `user://highscores.cfg` persistence | Needs two browser sessions and a play-to-death cycle. | Manual browser test. |
| Visual correctness of post-input state | Same — would require scripted input. | Manual browser test. |

If a class above is becoming a recurring source of bugs, the right escalation is to add a second harness using Playwright (Level 2 in the original plan). Don't grow `smoke.js` into a half-Playwright clone.

## Why single-threaded export

GitHub Pages cannot set the `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp` HTTP headers that Godot 4's threaded Web export requires for `SharedArrayBuffer`. Without those headers, a threaded build fails to instantiate the wasm module.

The fix is to export with **Thread Support: off** (`variant/thread_support=false` in `export_presets.cfg`), which produces a single-threaded build that works under any static-file host. For a 2D game like Terra Sentinel — no parallel physics, no compute shaders — single-threaded is no measurable performance loss.

If you want the threaded build (e.g., for a future port that benefits from threads), itch.io and Cloudflare Pages both set the right headers by default. GitHub Pages does not, and there's no workaround.

## CI overview (`.github/workflows/web.yml`)

Three jobs on every push to `main`:

1. **`test`** — runs `./runtests.sh` inside `barichello/godot-ci:4.6.3`. Gates the deploy. If the gdUnit4 suite breaks, no Pages update.
2. **`build`** — depends on `test`. Copies the export templates from the image's `/root/.local/share/godot/` into `~/.local/share/godot/`, runs `tools/web/build.sh`, uploads `build/web/` via `actions/upload-pages-artifact@v3`.
3. **`deploy`** — depends on `build`. Pushes the artifact to GitHub Pages via `actions/deploy-pages@v4`.

PRs run `test` and `build` (no deploy) so regressions are caught before merge.

### One-time GitHub setup

Before the first workflow run, in repo Settings → Pages, set **Source = "GitHub Actions"**. This switches Pages from the legacy branch-deploy model to the modern Actions-deploy model that `actions/deploy-pages@v4` uses. Without this, the deploy step fails with a clear error message.

The workflow needs `pages: write` and `id-token: write` permissions, which are declared in the workflow's top-level `permissions:` block and require **no** repo-level config beyond enabling Pages.

## Browser deviations from desktop

| Feature | Desktop | Browser |
|---|---|---|
| `user://` save path | `~/Library/Application Support/Godot/app_userdata/Terra Sentinel/` | IndexedDB, scoped to the origin (`username.github.io`). Persists across reloads. Clearing site data deletes it. |
| Audio | Starts on game load | Starts on first user gesture. Godot's default HTML shell shows a click-to-start overlay that satisfies the gesture requirement. |
| Fullscreen | `F` key (in-game) → `DisplayServer.window_set_mode(FULLSCREEN)` | Same `F` key → invokes the HTML5 Fullscreen API on the canvas (the keypress satisfies the browser's user-gesture requirement). `ESC` always exits, browser-enforced. Do NOT use `F11` from inside the game — that's the browser's own chrome toggle. |
| Gamepad | OS-level via SDL2 | Browser Gamepad API. Works in Chrome and Firefox. Safari support is iffy. |
| Window size | Native window | Canvas inside the HTML, scaled by Godot's resize policy. |

## Debugging a red CI build

1. Download the failing workflow's `github-pages` artifact (the build/web/ tree).
2. Unzip locally and serve: `python3 -m http.server --directory <dir> 8080`.
3. Open in Chrome with DevTools console open. Compare the console errors to what `tools/web/smoke.js` would have caught.

If the failure was in the `test` job (gdUnit4 in Linux container), reproduce locally with Docker:

```bash
docker run --rm -v "$PWD:/work" -w /work barichello/godot-ci:4.6.3 \
    bash -c "GODOT_BIN=godot ./runtests.sh"
```

Known issues to watch for in CI:

- **GdUnit4 in Linux container is newer than the macOS path it was developed against.** If GdUnit4 trips on `--audio-driver Dummy` or the `--remote-debug` flag in the container, fall back to running tests in a different container or skip the `test` gate (deploy without the gate, but you've lost a safety net).
- **`barichello/godot-ci:4.6.3` tag drift.** If 4.6.3 ever disappears or is repointed, fall back to `:4.6.2` or `:4.6`. The Web export template ABI is stable within a minor.

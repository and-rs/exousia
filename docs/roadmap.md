# Exousia Roadmap & Vision

## Goal

Build a fast, compact, daily-driver Linux terminal emulator with a **built-in tmux-style multiplexer** and **first-class keyboard UX**:

- **Alacritty-class (or better) time-to-user-feedback** and high output throughput.
- **Native SDL3 GPU rendering** with custom post-processing shaders (Ghostty/Kitty-style).
- **Compact, low-bloat multiplexer core** inspired by `tmux` (native bar, clean splits/tabs, session persistence) rather than Zellij's heavy WASI plugin runtime.
- **First-class native UX** (built-in visual/copy mode, `flash`-style incremental jump labels, and an agent/process notification inbox) with zero popup/overlay hacks.

---

## First-Class Citizens

### 1. Daemonization & Session Persistence
- **Client–server architecture** over `$XDG_RUNTIME_DIR/exousia.sock`:
  - **Daemon (`exousia` server):** owns sessions, tabs, binary-tree pane layouts, PTYs, `libghostty::Terminal` instances, and notification state. Closing the GUI window detaches cleanly without killing shells or running agents.
  - **Client (SDL3 GPU frontend):** attaches to a session, streams input/commands, and renders the active tab's panes directly from `libghostty` render state (with single-process standalone mode also supported when desired).
  - **CLI control:** `exousia new`, `exousia attach`, `exousia ls`, `exousia kill`, `exousia notify`, etc.

### 2. Three-Mode Keybind Model
Keep modal complexity low (closer to `tmux` than Zellij's many modes):
1. **Normal mode:** direct terminal input, with ergonomic modern clipboard behavior (`Ctrl+C` / `Ctrl+V` or smart copy/paste where configured).
2. **Prefix / Leader mode:** tmux-style leader chord for pane splits, navigation, resize, zoom, tab/session management, inbox picker, and entering visual/flash mode.
3. **Visual mode:** native scrollback cursor, selection, and jump navigation on the active pane.

Lightweight transient sub-states (such as the incremental flash search prompt or inbox picker) live cleanly inside these 3 modes rather than proliferating top-level modes.

### 3. Native Visual Mode & Flash Jump Navigation
Built directly into the pane renderer (porting the exact UX of `and-rs/flash.tmux` and the custom Zellij `flash` plugin without floating panes, WASI overhead, lazy snapshot lag, or tmux cursor-after-tag bugs):

- **Vi-style browse & scrollback cursor:**
  - `h/j/k/l` (and arrows), `w/W/b/B/e/E`, `f/F/t/T` + `;`/`,`, `%`, `{`/`}`, `0/^/$`, `g/G`, `H/M/L`, `Ctrl-u/d`, `Ctrl-b/f`, `PageUp/PageDown`, numeric count prefixes.
  - Smooth ease-out scrolling (~100 ms, configurable/toggleable) rendered natively at display refresh rate.
- **Selections & yanking:**
  - `v` (character), `V` (line), `Ctrl-v` (block), `vip` (inner paragraph), `o` (swap cursor & anchor).
  - `y` copies and stays (shows a brief `[yanked]` HUD pill), `Alt-y` copies wrapped in Markdown code fences and stays, `Enter` copies and exits visual mode.
- **Native `flash` incremental jump search (`s` in Visual mode, or direct jump chord):**
  - Incrementally matches visible rows (grapheme-aware), dimming non-matching cells in the GPU shader.
  - Labels (`asdfghjklqwertyuiopzxcvbnm` + uppercase) assigned nearest-to-cursor first, excluding any character that could continue the current pattern, remembering lowercase labels per start position as the pattern grows.
  - Labels drawn directly over the cell right after each match (or last cell at pane edge); `Enter` jumps to the first match after the cursor (wrapping to first).
  - Jumping preserves an active selection anchor so selections extend directly to the target.

### 4. Compact Agent / Process Notification Inbox
A stripped-down, low-overhead version of Zellij's attention inbox:
- Tracks per-pane attention/status events from:
  - Terminal escape sequences (`BEL`, `OSC 9`, `OSC 99`, `OSC 777`).
  - Explicit CLI/hook notifications (`exousia notify --pane ... --status ... --message ...`) for coding agents and long-running builds.
  - Optional process/idle status detection.
- Displays an unobtrusive unread badge in the native status bar.
- Single chord opens a compact inbox list; selecting an item jumps straight to that session/tab/pane and clears its unread flag.

### 5. Native tmux-Style UI
- Built-in, stable **1-row status bar** (configurable left/center/right segments: session name, tabs with activity/notification markers, active mode pill, inbox count) and **crisp 1px split borders**.
- Rendered natively in the **same single instanced GPU draw call** as the terminal cells — zero widget frameworks and zero WASI UI plugins.

### 6. Alacritty-Class Latency & Throughput
- **Dedicated `epoll` PTY + `libghostty-vt` thread** waking the SDL3 main thread immediately via `SDL_PushEvent` (eliminating polling sleep and keeping keystroke-to-present latency minimal even under heavy output).
- **Single-draw-call multi-pane batching** into `CellInstance[]` + fullscreen post-processing shader pass.
- **Measured continuously:** add a dedicated input-to-present latency benchmark alongside the existing throughput suite in `tools/bench/`.

### 7. Configuration Strategy (Secondary Priority Initially)
- Start with **TOML** for zero-overhead, straightforward configuration (font, palette/theme, keybinds, bar segments, shaders, scrollback, smooth scroll).
- Keep the parsed `Config` struct cleanly decoupled from the parser so a lightweight embedded scripting language can optionally be layered in later without bringing a heavy runtime.

---

## Phased Build Plan

| Phase | Focus | Key Deliverables |
|---|---|---|
| **Phase 1** | **Low-Latency Daily-Driver Core** | `epoll` PTY/VT thread + `SDL_PushEvent` wakeup, dynamic resize + HiDPI (`TIOCSWINSZ` + `libghostty` resize), scrollback, SDL3 clipboard + `paste.h` bracketed paste, `mouse/encoder.h`, `focus.h`, wide-cell/CJK spanning, underline styles, OSC window titles, latency benchmark |
| **Phase 2** | **Daemon, Splits, Tabs & Native Bar** | Client–server Unix socket daemon (`new`/`attach`/`ls`/`kill`), binary-tree splits + tabs, native 1-row tmux-style status bar + 1px borders batched in the single GPU draw call, 3-mode keybind dispatcher (Normal / Prefix / Visual) |
| **Phase 3** | **Native Visual Mode & Flash Jump** | Full vi scrollback cursor, smooth ease-out scroll, char/line/block selection + `vip` + `o`, `y`/`Alt-y`/`Enter` yank with `[yanked]` HUD, native `flash` incremental search & GPU dimming/jump-label overlay |
| **Phase 4** | **Compact Notification Inbox** | `OSC 9`/`99`/`777` + `BEL` + `exousia notify` IPC, per-pane agent/process status & unread badges in status bar, jump-to-pane inbox picker |
| **Phase 5** | **Configuration & Polish** | TOML config loader (theme, fonts, keybinds, bar layout, shaders), font fallback, OSC 8 hyperlinks, optional scripting config exploration |

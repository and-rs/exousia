# Exousia v0

A single-window, fixed 80x24 terminal written in C3. Raylib draws the window;
one real Linux shell runs on a `forkpty` PTY and is interpreted by
libghostty-vt. The renderer reads libghostty's render state (cells, resolved
colors, cursor) rather than parsing escape sequences itself.

## Run

From this directory (the font is loaded from `assets/` relative to the current
directory):

```sh
nix develop
c3c test
c3c run
```

The pinned flake provides C3 0.8.7, Raylib 6.2, and libghostty-vt from the
`vt-1.1.0` libghostty flake. `LIBRARY_PATH`/`LD_LIBRARY_PATH` are set by the dev
shell, so no manual linker paths are needed. `nix run` is not defined; use
`c3c run` inside the shell. Raylib's GLFW backend can open a Wayland or X11
(including XWayland) window.

## Layout

- `src/libghostty.c3`: hand-written typed C ABI layer for the used
  libghostty-vt 1.1.0 functions, constants, and struct layouts.
- `src/pty.c3`: `forkpty` shell (`SHELL` or `/bin/sh`, `TERM=xterm-256color`),
  nonblocking reads/writes, outbound queue, and direct-child cleanup.
- `src/terminal.c3`: terminal/view handles, render-state drawing, key encoder
  wiring, and the queue-only write-PTY callback.
- `src/raylib.c3`: minimal local Raylib declarations for the used surface.
  Upstream `raylib6.c3l` unconditionally links `raygui`, which the pinned
  nixpkgs Raylib does not ship, so Exousia declares only what it uses.
- `src/main.c3`: spawns the shell before Raylib init, runs the fixed-size
  frame loop, maps input, and handles cleanup/error paths.
- `test/vt_test.c3`: headless tests for ABI layouts, VT control/SGR and
  render-state extraction, and error paths including the key encoder.
- `assets/`: bundled JetBrains Mono Regular with its OFL license.

The shell is spawned before Raylib initializes graphics/threads. libghostty's
write-PTY callback only appends to the outbound queue; queued bytes and VT
replies are flushed to the nonblocking PTY from the main loop. Printable text
comes from Raylib's Unicode character queue; Enter, Backspace, Tab, Escape,
navigation keys, arrows, and Ctrl+letter (including Ctrl+C) go through
libghostty's key encoder so terminal modes such as application cursor keys and
Kitty keyboard flags are respected.

## v0 limits

- Fixed 80x24, no resize, tabs, clipboard, config, mouse, scrollback UI, or IME.
- One cell per grapheme (up to 63 UTF-8 bytes); no wide-glyph/emoji layout.
  Bold is simulated by an offset redraw; underline/italic are not drawn.
- Only the keys listed above are forwarded; function keys, Alt shortcuts,
  and AltGr are not. Printable text is sent directly; special keys/Ctrl
  combinations use the encoder.
- Closing the window closes the PTY (which hangs up the terminal session) and
  signals/reaps only the direct child, escalating from SIGHUP to SIGKILL if
  needed. Shell exit closes the window; the shell's exit status is not
  propagated (normal exit returns 0, setup/render errors return 1).

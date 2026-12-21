module exousia;
import std::io;
import std::collections::list;
import libc;
import exousia::libghostty;
import exousia::pty;
import exousia::sdl3;
import exousia::gpu;
import exousia::terminal;

const ushort DEFAULT_COLS = 80;
const ushort DEFAULT_ROWS = 24;
const float FONT_SIZE = 20.0f;
const int PADDING = 8;
const ZString FONT_PATH = "src/assets/jetbrains_mono_regular.ttf";
const String DEFAULT_POST_SHADER = "src/shaders/compiled/post_passthrough.frag.spv";
const String CRT_POST_SHADER = "src/shaders/compiled/post_crt.frag.spv";

fn ushort sdl_to_vt_mods(ushort sdl_mod) @inline
{
	ushort mods = 0;
	if ((sdl_mod & sdl3::KMOD_SHIFT) != 0) mods |= libghostty::MODS_SHIFT;
	if ((sdl_mod & sdl3::KMOD_CTRL) != 0) mods |= libghostty::MODS_CTRL;
	if ((sdl_mod & sdl3::KMOD_ALT) != 0) mods |= libghostty::MODS_ALT;
	if ((sdl_mod & sdl3::KMOD_GUI) != 0) mods |= libghostty::MODS_SUPER;
	return mods;
}

fn libghostty::Key scancode_to_vt_key(int scancode)
{
	if (scancode >= sdl3::SCANCODE_A && scancode <= sdl3::SCANCODE_Z)
	{
		return (libghostty::Key)((int)libghostty::Key.A + (scancode - sdl3::SCANCODE_A));
	}
	if (scancode >= sdl3::SCANCODE_F1 && scancode <= sdl3::SCANCODE_F12)
	{
		return (libghostty::Key)((int)libghostty::Key.F1 + (scancode - sdl3::SCANCODE_F1));
	}
	switch (scancode)
	{
		case sdl3::SCANCODE_RETURN:    return libghostty::Key.ENTER;
		case sdl3::SCANCODE_KP_ENTER:  return libghostty::Key.ENTER;
		case sdl3::SCANCODE_TAB:       return libghostty::Key.TAB;
		case sdl3::SCANCODE_BACKSPACE: return libghostty::Key.BACKSPACE;
		case sdl3::SCANCODE_ESCAPE:    return libghostty::Key.ESCAPE;
		case sdl3::SCANCODE_DELETE:    return libghostty::Key.DELETE;
		case sdl3::SCANCODE_HOME:      return libghostty::Key.HOME;
		case sdl3::SCANCODE_END:       return libghostty::Key.END;
		case sdl3::SCANCODE_PAGEUP:    return libghostty::Key.PAGE_UP;
		case sdl3::SCANCODE_PAGEDOWN:  return libghostty::Key.PAGE_DOWN;
		case sdl3::SCANCODE_UP:        return libghostty::Key.ARROW_UP;
		case sdl3::SCANCODE_DOWN:      return libghostty::Key.ARROW_DOWN;
		case sdl3::SCANCODE_LEFT:      return libghostty::Key.ARROW_LEFT;
		case sdl3::SCANCODE_RIGHT:     return libghostty::Key.ARROW_RIGHT;
		default:                       return libghostty::Key.UNIDENTIFIED;
	}
}

fn bool is_special_scancode(int scancode) @inline
{
	if (scancode >= sdl3::SCANCODE_F1 && scancode <= sdl3::SCANCODE_F12) return true;
	switch (scancode)
	{
		case sdl3::SCANCODE_RETURN:
		case sdl3::SCANCODE_KP_ENTER:
		case sdl3::SCANCODE_TAB:
		case sdl3::SCANCODE_BACKSPACE:
		case sdl3::SCANCODE_ESCAPE:
		case sdl3::SCANCODE_DELETE:
		case sdl3::SCANCODE_HOME:
		case sdl3::SCANCODE_END:
		case sdl3::SCANCODE_PAGEUP:
		case sdl3::SCANCODE_PAGEDOWN:
		case sdl3::SCANCODE_UP:
		case sdl3::SCANCODE_DOWN:
		case sdl3::SCANCODE_LEFT:
		case sdl3::SCANCODE_RIGHT:
			return true;
		default:
			return false;
	}
}

fn void handle_key_event(terminal::View* view, pty::Pty* p, sdl3::KeyboardEvent* ev)
{
	ushort mods = sdl_to_vt_mods(ev.mod);
	libghostty::KeyAction action = ev.repeat ? libghostty::KeyAction.REPEAT : libghostty::KeyAction.PRESS;

	if (is_special_scancode(ev.scancode))
	{
		libghostty::Key key = scancode_to_vt_key(ev.scancode);
		if (key != libghostty::Key.UNIDENTIFIED)
		{
			view.send_key(p, key, action, mods, 0);
		}
		return;
	}

	// Ctrl/Alt letter shortcuts go through libghostty's key encoder (and
	// text input suppresses them when Ctrl/Alt/Super is held).
	if ((mods & (libghostty::MODS_CTRL | libghostty::MODS_ALT)) != 0 && ev.scancode >= sdl3::SCANCODE_A
		&& ev.scancode <= sdl3::SCANCODE_Z)
	{
		libghostty::Key key = scancode_to_vt_key(ev.scancode);
		uint unshifted = (uint)('a' + (ev.scancode - sdl3::SCANCODE_A));
		view.send_key(p, key, action, mods, unshifted);
	}
}

fn void handle_text_event(pty::Pty* p, sdl3::TextInputEvent* ev, ushort active_mods)
{
	if (!ev.text) return;
	if ((active_mods & (libghostty::MODS_CTRL | libghostty::MODS_ALT | libghostty::MODS_SUPER)) != 0) return;
	usz len = libc::strlen(ev.text);
	if (len > 0)
	{
		p.send((char*)ev.text, len);
	}
}

fn ushort parse_ushort(String s, ushort fallback)
{
	int v = 0;
	if (s.len == 0) return fallback;
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		if (c < '0' || c > '9') return fallback;
		v = v * 10 + (int)(c - '0');
		if (v > 512) return fallback;
	}
	if (v <= 0) return fallback;
	return (ushort)v;
}

fn void print_frame_stats(List{double}* frame_ms)
{
	if (frame_ms.size == 0) return;
	// Simple insertion/selection sort for median/p95 reporting on exit.
	sz n = frame_ms.size;
	for (sz i = 1; i < n; i++)
	{
		double key = (*frame_ms)[i];
		sz j = i;
		while (j > 0 && (*frame_ms)[j - 1] > key)
		{
			(*frame_ms)[j] = (*frame_ms)[j - 1];
			j--;
		}
		(*frame_ms)[j] = key;
	}
	double sum = 0.0;
	for (sz i = 0; i < n; i++) sum += (*frame_ms)[i];
	double mean = sum / (double)n;
	double median = (*frame_ms)[n / 2];
	double p95 = (*frame_ms)[(n * 95) / 100];
	double max_v = (*frame_ms)[n - 1];
	io::eprintfn(
		"exousia-stats: frames=%d mean_ms=%.3f median_ms=%.3f p95_ms=%.3f max_ms=%.3f",
		(int)n,
		mean,
		median,
		p95,
		max_v
	);
}

fn int main(String[] args)
{
	ushort cols = DEFAULT_COLS;
	ushort rows = DEFAULT_ROWS;
	String post_shader = DEFAULT_POST_SHADER;
	bool animated_post = false;
	bool bench_stats = false;
	bool has_present_override = false;
	sdl3::GpuPresentMode present_mode = sdl3::GpuPresentMode.MAILBOX;
	String[] child_cmd = {};

	ZString env_shader = libc::getenv("EXOUSIA_SHADER");
	if (env_shader && env_shader[0] != 0)
	{
		post_shader = env_shader.str_view();
		animated_post = true;
	}
	ZString env_stats = libc::getenv("EXOUSIA_BENCH_STATS");
	if (env_stats && env_stats[0] == '1') bench_stats = true;

	for (usz i = 1; i < args.len; i++)
	{
		String a = args[i];
		if (a == "--crt")
		{
			post_shader = CRT_POST_SHADER;
			animated_post = true;
		}
		else if (a == "--shader" && i + 1 < args.len)
		{
			post_shader = args[++i];
			animated_post = true;
		}
		else if (a == "--cols" && i + 1 < args.len)
		{
			cols = parse_ushort(args[++i], DEFAULT_COLS);
		}
		else if (a == "--rows" && i + 1 < args.len)
		{
			rows = parse_ushort(args[++i], DEFAULT_ROWS);
		}
		else if (a == "--present-mode" && i + 1 < args.len)
		{
			String pm = args[++i];
			has_present_override = true;
			if (pm == "vsync")
			{
				present_mode = sdl3::GpuPresentMode.VSYNC;
			}
			else if (pm == "immediate")
			{
				present_mode = sdl3::GpuPresentMode.IMMEDIATE;
			}
			else if (pm == "mailbox")
			{
				present_mode = sdl3::GpuPresentMode.MAILBOX;
			}
			else
			{
				has_present_override = false;
			}
		}
		else if (a == "--bench-stats")
		{
			bench_stats = true;
		}
		else if (a == "-e" && i + 1 < args.len)
		{
			child_cmd = args[(i + 1)..];
			break;
		}
	}

	// Spawn the shell/command before SDL3 initializes GPU/window helper threads.
	pty::Pty pty = {};
	defer pty.close();
	if (!pty.spawn(cols, rows, child_cmd)) return 1;

	terminal::View view = {};
	if (!view.init(cols, rows, &pty))
	{
		io::eprintfn("exousia: failed to initialize libghostty-vt handles");
		return 1;
	}
	defer view.deinit();

	gpu::Renderer renderer = {};
	if (!renderer.init(
		FONT_PATH,
		FONT_SIZE,
		PADDING,
		cols,
		rows,
		post_shader,
		animated_post,
		present_mode,
		has_present_override
	))
	{
		return 1;
	}
	defer renderer.deinit();

	List{double} frame_times_ms;
	frame_times_ms.init(mem, 256);
	defer frame_times_ms.free();

	bool running = true;
	bool force_draw = true;
	ushort active_mods = 0;

	while (running && !pty.eof)
	{
		pty.flush();

		bool had_events = false;
		sdl3::Event ev;
		while (sdl3::poll_event(&ev))
		{
			had_events = true;
			switch (ev.type)
			{
				case sdl3::EVENT_QUIT:
				case sdl3::EVENT_WINDOW_CLOSE_REQUESTED:
					running = false;
				case sdl3::EVENT_WINDOW_PIXEL_SIZE_CHANGED:
				case sdl3::EVENT_WINDOW_RESIZED:
					force_draw = true;
				case sdl3::EVENT_KEY_DOWN:
					active_mods = sdl_to_vt_mods(ev.key.mod);
					handle_key_event(&view, &pty, &ev.key);
				case sdl3::EVENT_KEY_UP:
					active_mods = sdl_to_vt_mods(ev.key.mod);
				case sdl3::EVENT_TEXT_INPUT:
					handle_text_event(&pty, &ev.text, active_mods);
				default:
					break;
			}
		}
		if (!running) break;

		pty::DrainResult drain = pty.drain(view.terminal, 4_000_000);
		if (drain.status != pty::ReadStatus.OK)
		{
			if (drain.status == pty::ReadStatus.ERROR) io::eprintfn("exousia: PTY output failed");
			pty.eof = true;
			break;
		}
		// Replies queued by libghostty's write-PTY callback (e.g. DSR ESC[6n])
		// go out immediately after terminal_vt_write returns.
		pty.flush();

		ulong t0 = bench_stats ? sdl3::get_ticks_ns() : 0;
		terminal::DrawResult dr = view.draw(&renderer, force_draw);
		if (!dr.ok)
		{
			io::eprintfn("exousia: rendering failed");
			return 1;
		}
		if (dr.rendered)
		{
			force_draw = false;
			if (bench_stats)
			{
				double ms = (double)(sdl3::get_ticks_ns() - t0) * 1e-6;
				frame_times_ms.push(ms);
			}
		}

		// When completely idle, sleep briefly waiting for events so CPU stays near 0%,
		// while waking immediately on keyboard/window events or within 1 ms for PTY output.
		if (!drain.more_pending && drain.bytes_read == 0 && !had_events && !renderer.animated_post)
		{
			if (sdl3::wait_event_timeout(&ev, 1))
			{
				switch (ev.type)
				{
					case sdl3::EVENT_QUIT:
					case sdl3::EVENT_WINDOW_CLOSE_REQUESTED:
						running = false;
					case sdl3::EVENT_WINDOW_PIXEL_SIZE_CHANGED:
					case sdl3::EVENT_WINDOW_RESIZED:
						force_draw = true;
					case sdl3::EVENT_KEY_DOWN:
						active_mods = sdl_to_vt_mods(ev.key.mod);
						handle_key_event(&view, &pty, &ev.key);
					case sdl3::EVENT_KEY_UP:
						active_mods = sdl_to_vt_mods(ev.key.mod);
					case sdl3::EVENT_TEXT_INPUT:
						handle_text_event(&pty, &ev.text, active_mods);
					default:
						break;
				}
			}
		}
	}

	if (bench_stats) print_frame_stats(&frame_times_ms);
	return 0;
}

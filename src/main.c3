module exousia;
import std::io;
import exousia::libghostty;
import exousia::pty;
import exousia::raylib;
import exousia::terminal;

const ushort COLS             = 80;
const ushort ROWS             = 24;
const int FONT_SIZE           = 20;
const int PADDING             = 8;
const ZString FONT_PATH       = "assets/JetBrainsMono-Regular.ttf";
const int INITIAL_CELL_WIDTH  = 12;
const int INITIAL_CELL_HEIGHT = 28;

fn int utf8_encode(uint cp, char* out)
{
	if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) cp = 0xFFFD;
	if (cp < 0x80)
	{
		out[0] = (char)cp;
		return 1;
	}
	if (cp < 0x800)
	{
		out[0] = (char)(0xC0 | (cp >> 6));
		out[1] = (char)(0x80 | (cp & 0x3F));
		return 2;
	}
	if (cp < 0x10000)
	{
		out[0] = (char)(0xE0 | (cp >> 12));
		out[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
		out[2] = (char)(0x80 | (cp & 0x3F));
		return 3;
	}
	out[0] = (char)(0xF0 | (cp >> 18));
	out[1] = (char)(0x80 | ((cp >> 12) & 0x3F));
	out[2] = (char)(0x80 | ((cp >> 6) & 0x3F));
	out[3] = (char)(0x80 | (cp & 0x3F));
	return 4;
}

fn ushort current_mods()
{
	ushort mods = 0;
	if (raylib::is_key_down(raylib::KEY_LEFT_SHIFT) || raylib::is_key_down(raylib::KEY_RIGHT_SHIFT)) mods |= libghostty::MODS_SHIFT;
	if (raylib::is_key_down(raylib::KEY_LEFT_CONTROL) || raylib::is_key_down(raylib::KEY_RIGHT_CONTROL)) mods |= libghostty::MODS_CTRL;
	if (raylib::is_key_down(raylib::KEY_LEFT_ALT) || raylib::is_key_down(raylib::KEY_RIGHT_ALT)) mods |= libghostty::MODS_ALT;
	if (raylib::is_key_down(raylib::KEY_LEFT_SUPER) || raylib::is_key_down(raylib::KEY_RIGHT_SUPER)) mods |= libghostty::MODS_SUPER;
	return mods;
}

// Printable text comes from Raylib's Unicode character queue. Shortcut
// modifiers suppress it so Ctrl+C (and other Ctrl+letter keys) cannot also
// insert a literal character. Shift is already reflected in the codepoint.
fn void handle_text(pty::Pty* p, ushort mods)
{
	bool shortcut = (mods & (libghostty::MODS_CTRL | libghostty::MODS_ALT | libghostty::MODS_SUPER)) != 0;
	for (;;)
	{
		int ch = raylib::get_char_pressed();
		if (ch == 0) break;
		if (shortcut || ch < 0x20 || ch == 0x7f) continue;
		char[4] utf8;
		int n = utf8_encode((uint)ch, &utf8[0]);
		if (n > 0) p.send(&utf8[0], (usz)n);
	}
}

fn libghostty::Key special_key(int rl_key)
{
	switch (rl_key)
	{
		case raylib::KEY_ENTER:     return libghostty::Key.ENTER;
		case raylib::KEY_KP_ENTER:  return libghostty::Key.ENTER;
		case raylib::KEY_TAB:       return libghostty::Key.TAB;
		case raylib::KEY_BACKSPACE: return libghostty::Key.BACKSPACE;
		case raylib::KEY_ESCAPE:    return libghostty::Key.ESCAPE;
		case raylib::KEY_DELETE:    return libghostty::Key.DELETE;
		case raylib::KEY_HOME:      return libghostty::Key.HOME;
		case raylib::KEY_END:       return libghostty::Key.END;
		case raylib::KEY_PAGE_UP:   return libghostty::Key.PAGE_UP;
		case raylib::KEY_PAGE_DOWN: return libghostty::Key.PAGE_DOWN;
		case raylib::KEY_UP:        return libghostty::Key.ARROW_UP;
		case raylib::KEY_DOWN:      return libghostty::Key.ARROW_DOWN;
		case raylib::KEY_LEFT:      return libghostty::Key.ARROW_LEFT;
		case raylib::KEY_RIGHT:     return libghostty::Key.ARROW_RIGHT;
		default:                    return libghostty::Key.UNIDENTIFIED;
	}
}

// Non-text keys and Ctrl+letter combinations use libghostty's key encoder so
// cursor-key/backarrow/Kitty modes are honored. No text event is attached, so
// these cannot duplicate handle_text().
fn void handle_encoded_keys(terminal::View* view, pty::Pty* p, ushort mods)
{
	int[14] specials = {
		raylib::KEY_ENTER,
		raylib::KEY_KP_ENTER,
		raylib::KEY_TAB,
		raylib::KEY_BACKSPACE,
		raylib::KEY_ESCAPE,
		raylib::KEY_DELETE,
		raylib::KEY_HOME,
		raylib::KEY_END,
		raylib::KEY_PAGE_UP,
		raylib::KEY_PAGE_DOWN,
		raylib::KEY_UP,
		raylib::KEY_DOWN,
		raylib::KEY_LEFT,
		raylib::KEY_RIGHT,
	};
	foreach (rl_key : specials)
	{
		libghostty::Key key = special_key(rl_key);
		if (key == libghostty::Key.UNIDENTIFIED) continue;
		if (raylib::is_key_pressed(rl_key))
		{
			view.send_key(p, key, libghostty::KeyAction.PRESS, mods, 0);
		}
		else if (raylib::is_key_pressed_repeat(rl_key))
		{
			view.send_key(p, key, libghostty::KeyAction.REPEAT, mods, 0);
		}
	}

	if ((mods & libghostty::MODS_CTRL) == 0) return;
	for (int i = 0; i < 26; i++)
	{
		int rl_key          = raylib::KEY_A + i;
		libghostty::Key key = (libghostty::Key)((int)libghostty::Key.A + i);
		uint unshifted      = (uint)('a' + i);
		if (raylib::is_key_pressed(rl_key))
		{
			view.send_key(p, key, libghostty::KeyAction.PRESS, mods, unshifted);
		}
		else if (raylib::is_key_pressed_repeat(rl_key))
		{
			view.send_key(p, key, libghostty::KeyAction.REPEAT, mods, unshifted);
		}
	}
}

fn void handle_input(terminal::View* view, pty::Pty* p)
{
	ushort mods = current_mods();
	handle_text(p, mods);
	handle_encoded_keys(view, p, mods);
}

fn int main(String[] args)
{
	// Spawn the shell before any GUI library is initialized (Raylib starts
	// helper threads and a GL context, which must not exist across forkpty).
	pty::Pty pty = {};
	defer pty.close();
	if (!pty.spawn(COLS, ROWS)) return 1;

	terminal::View view = {};
	if (!view.init(COLS, ROWS, &pty))
	{
		io::eprintfn("exousia: failed to initialize libghostty-vt handles");
		return 1;
	}
	defer view.deinit();

	raylib::set_trace_log_level(raylib::LOG_WARNING);
	raylib::init_window(COLS * INITIAL_CELL_WIDTH + PADDING * 2, ROWS * INITIAL_CELL_HEIGHT + PADDING * 2, "Exousia");
	if (!raylib::is_window_ready())
	{
		io::eprintfn("exousia: failed to open window (Raylib needs a Wayland or X11 display)");
		return 1;
	}
	defer raylib::close_window();

	// Escape belongs to the shell, not to Raylib's default exit-key handling.
	raylib::set_exit_key(raylib::KEY_NULL);
	raylib::set_target_fps(60);

	raylib::Font font = raylib::load_font_ex(FONT_PATH, FONT_SIZE, null, 0);
	if (!raylib::is_font_valid(font))
	{
		io::eprintfn("exousia: failed to load font: %s", FONT_PATH);
		return 1;
	}
	defer raylib::unload_font(font);

	terminal::Metrics metrics = terminal::measure_metrics(font, (float)FONT_SIZE, PADDING);
	int width                 = (int)COLS * metrics.cell_width + metrics.padding * 2;
	int height                = (int)ROWS * metrics.cell_height + metrics.padding * 2;

	raylib::set_window_size(width, height);

	while (!raylib::window_should_close() && !pty.eof)
	{
		pty.flush();
		handle_input(&view, &pty);

		pty::ReadStatus status = pty.drain(view.terminal);
		if (status != pty::ReadStatus.OK)
		{
			if (status == pty::ReadStatus.ERROR) io::eprintfn("exousia: PTY output failed");
			pty.eof = true;
			break;
		}
		// Replies queued by libghostty's write-PTY callback go out here, after
		// terminal_vt_write has returned.
		pty.flush();

		if (!view.draw(font, metrics))
		{
			io::eprintfn("exousia: rendering failed");
			return 1;
		}
	}
	return 0;
}

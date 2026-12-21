// libghostty-backed terminal view: owns the VT handles, draws a frame from the
// render-state API, and encodes special keys/modes with libghostty's key encoder.
module exousia::terminal;
import std::io;
import exousia::libghostty;
import exousia::pty;
import exousia::raylib;

struct Metrics
{
	int cell_width;
	int cell_height;
	int padding;
	float font_size;
	float text_y_offset;
}

fn Metrics measure_metrics(raylib::Font font, float font_size, int padding)
{
	raylib::Vector2 one  = raylib::measure_text_ex(font, "M", font_size, 0);
	raylib::Vector2 tall = raylib::measure_text_ex(font, "Mg", font_size, 0);
	int cell_width       = (int)(one.x + 0.5f);
	int text_height      = (int)(tall.y + 0.5f);
	if (cell_width < 1) cell_width = 1;
	if (text_height < 1) text_height = 1;
	int cell_height = text_height + 4;
	return {
		.cell_width = cell_width,
		.cell_height = cell_height,
		.padding = padding,
		.font_size = font_size,
		.text_y_offset = (float)(cell_height - text_height) / 2.0f,
	};
}

struct View
{
	libghostty::Terminal terminal;
	libghostty::RenderState state;
	libghostty::RowIterator rows;
	libghostty::RowCells cells;
	libghostty::KeyEncoder encoder;
	libghostty::KeyEvent event;
}

// The VT library calls this synchronously from inside a VT write. It only
// appends to the PTY queue: no VT calls and no blocking writes here.
fn void write_pty_callback(libghostty::Terminal terminal, void* userdata, char* data, usz len)
{
	if (!userdata || !data || len == 0) return;
	((pty::Pty*)userdata).queue(data, len);
}

fn bool View.init(&self, ushort cols, ushort rows, pty::Pty* pty)
{
	*self = {};
	View tmp             = {};
	libghostty::Result r = libghostty::terminal_new(null, &tmp.terminal, cols, rows);
	if (r == libghostty::Result.SUCCESS) r = libghostty::terminal_set(tmp.terminal, libghostty::TerminalOption.USERDATA, (void*)pty);
	libghostty::WritePtyFn callback = &write_pty_callback;
	if (r == libghostty::Result.SUCCESS) r = libghostty::terminal_set(tmp.terminal, libghostty::TerminalOption.WRITE_PTY, (void*)callback);
	if (r == libghostty::Result.SUCCESS) r = libghostty::render_state_new(null, &tmp.state);
	if (r == libghostty::Result.SUCCESS) r = libghostty::row_iterator_new(null, &tmp.rows);
	if (r == libghostty::Result.SUCCESS) r = libghostty::row_cells_new(null, &tmp.cells);
	if (r == libghostty::Result.SUCCESS) r = libghostty::key_encoder_new(null, &tmp.encoder);
	if (r == libghostty::Result.SUCCESS) r = libghostty::key_event_new(null, &tmp.event);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: terminal handle setup failed (%d)", (int)r);
		tmp.deinit();
		return false;
	}
	*self = tmp;
	return true;
}

fn void View.deinit(&self)
{
	if (self.event) libghostty::key_event_free(self.event);
	if (self.encoder) libghostty::key_encoder_free(self.encoder);
	if (self.cells) libghostty::row_cells_free(self.cells);
	if (self.rows) libghostty::row_iterator_free(self.rows);
	if (self.state) libghostty::render_state_free(self.state);
	if (self.terminal) libghostty::terminal_free(self.terminal);
	*self = {};
}

fn raylib::Color to_raylib_color(libghostty::ColorRgb c, char alpha) @inline
{
	return { .r = c.r, .g = c.g, .b = c.b, .a = alpha };
}

// Draw one complete 80x24 frame from libghostty's render state. Colors are
// resolved by the library (palette, truecolor, reverse video); cursor position
// and visibility come from the same snapshot.
fn bool View.draw(&self, raylib::Font font, Metrics m)
{
	libghostty::Result r = libghostty::render_state_update(self.state, self.terminal);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: render_state_update failed (%d)", (int)r);
		return false;
	}

	libghostty::RenderColors colors = { .size = libghostty::RenderColors::size };
	r = libghostty::render_state_get(self.state, libghostty::RenderData.COLORS, &colors);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: render_state_get(COLORS) failed (%d)", (int)r);
		return false;
	}

	raylib::begin_drawing();
	raylib::clear_background(to_raylib_color(colors.background, 255));

	r = libghostty::render_state_get(self.state, libghostty::RenderData.ROW_ITERATOR, &self.rows);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: render_state_get(ROW_ITERATOR) failed (%d)", (int)r);
		raylib::end_drawing();
		return false;
	}

	int y = m.padding;
	while (libghostty::row_iterator_next(self.rows))
	{
		if (libghostty::row_get(self.rows, libghostty::RowData.CELLS, &self.cells) == libghostty::Result.SUCCESS)
		{
			int x = m.padding;
			while (libghostty::row_cells_next(self.cells))
			{
				libghostty::Style style = {};
				libghostty::row_cells_get(self.cells, libghostty::CellData.STYLE, &style);

				libghostty::ColorRgb fg = colors.foreground;
				libghostty::row_cells_get(self.cells, libghostty::CellData.FG_COLOR, &fg);
				libghostty::ColorRgb bg = colors.background;
				bool has_bg             = libghostty::row_cells_get(self.cells, libghostty::CellData.BG_COLOR, &bg) == libghostty::Result.SUCCESS;
				if ((style.flags & libghostty::STYLE_FLAG_INVERSE) != 0)
				{
					libghostty::ColorRgb tmp = fg;
					fg = bg;
					bg = tmp;
					has_bg = true;
				}
				if (has_bg) raylib::draw_rectangle(x, y, m.cell_width, m.cell_height, to_raylib_color(bg, 255));

				char[64] utf8;
				libghostty::Buffer text = { .ptr = &utf8[0], .cap = utf8.len, .len = 0 };
				libghostty::Result tr   = libghostty::row_cells_get(self.cells, libghostty::CellData.GRAPHEMES_UTF8, &text);
				if (tr == libghostty::Result.SUCCESS && text.len > 0 && text.len < utf8.len)
				{
					utf8[text.len] = 0;
					if ((style.flags & libghostty::STYLE_FLAG_INVISIBLE) == 0)
					{
						raylib::Vector2 pos = { .x = (float)x, .y = (float)y + m.text_y_offset };
						raylib::Color tint  = to_raylib_color(fg, 255);
						raylib::draw_text_ex(font, (ZString)&utf8[0], pos, m.font_size, 0, tint);
						if ((style.flags & libghostty::STYLE_FLAG_BOLD) != 0)
						{
							pos.x += 1.0f;
							raylib::draw_text_ex(font, (ZString)&utf8[0], pos, m.font_size, 0, tint);
						}
					}
				}
				x += m.cell_width;
			}
		}
		y += m.cell_height;
	}

	libghostty::RenderCursor cursor = { .size = libghostty::RenderCursor::size };
	if (libghostty::render_state_get(
		self.state,
		libghostty::RenderData.CURSOR,
		&cursor
	) == libghostty::Result.SUCCESS && cursor.visible && cursor.viewport_has_value)
	{
		libghostty::ColorRgb c = colors.cursor_has_value ? colors.cursor : colors.foreground;
		int cx                 = m.padding + (int)cursor.viewport_x * m.cell_width;
		int cy                 = m.padding + (int)cursor.viewport_y * m.cell_height;
		switch (cursor.visual_style)
		{
			case libghostty::CursorStyle.BAR:
				raylib::draw_rectangle(cx, cy, 2, m.cell_height, to_raylib_color(c, 255));
			case libghostty::CursorStyle.UNDERLINE:
				raylib::draw_rectangle(cx, cy + m.cell_height - 2, m.cell_width, 2, to_raylib_color(c, 255));
			default:
				raylib::draw_rectangle(cx, cy, m.cell_width, m.cell_height, to_raylib_color(c, 160));
		}
	}

	raylib::end_drawing();
	r = libghostty::render_state_clean(self.state);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: render_state_clean failed (%d)", (int)r);
		return false;
	}
	return true;
}

// Encode a non-text key press through libghostty so application cursor mode,
// backarrow mode, modifyOtherKeys and enabled Kitty flags are respected.
fn void View.send_key(&self, pty::Pty* target, libghostty::Key key, libghostty::KeyAction action, ushort mods, uint unshifted)
{
	libghostty::Result r           = libghostty::key_encoder_set_from_terminal(self.encoder, self.terminal);
	libghostty::StringView no_text = { .ptr = null, .len = 0 };
	if (r == libghostty::Result.SUCCESS) r = libghostty::key_event_set_key(self.event, key);
	if (r == libghostty::Result.SUCCESS) r = libghostty::key_event_set_action(self.event, action);
	if (r == libghostty::Result.SUCCESS) r = libghostty::key_event_set_mods(self.event, mods);
	if (r == libghostty::Result.SUCCESS) r = libghostty::key_event_set_consumed_mods(self.event, 0);
	if (r == libghostty::Result.SUCCESS) r = libghostty::key_event_set_utf8(self.event, no_text);
	if (r == libghostty::Result.SUCCESS) r = libghostty::key_event_set_unshifted_codepoint(self.event, unshifted);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: key event setup failed (%d)", (int)r);
		return;
	}

	char[256] out;
	usz written = 0;
	r = libghostty::key_encoder_encode(self.encoder, self.event, &out[0], out.len, &written);
	if (r == libghostty::Result.SUCCESS)
	{
		if (written > 0) target.send(&out[0], written);
		return;
	}
	io::eprintfn("exousia: key encoding failed (%d, needed %d bytes)", (int)r, (int)written);
}

// libghostty-backed terminal view: owns the VT handles, extracts cell instances
// from libghostty's render-state API into the SDL3 GPU pipeline, and encodes
// special keys/modes with libghostty's key encoder.
module exousia::terminal;
import std::io;
import libc;
import exousia::libghostty;
import exousia::pty;
import exousia::sdl3;
import exousia::gpu;

struct View
{
	libghostty::Terminal terminal;
	libghostty::RenderState state;
	libghostty::RowIterator rows;
	libghostty::RowCells cells;
	libghostty::KeyEncoder encoder;
	libghostty::KeyEvent event;
	gpu::CellInstance* scratch;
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
	View tmp = {};
	libghostty::Result r = libghostty::terminal_new(null, &tmp.terminal, cols, rows);
	if (r == libghostty::Result.SUCCESS) r = libghostty::terminal_set(
		tmp.terminal,
		libghostty::TerminalOption.USERDATA,
		(void*)pty
	);
	libghostty::WritePtyFn callback = &write_pty_callback;
	if (r == libghostty::Result.SUCCESS) r = libghostty::terminal_set(
		tmp.terminal,
		libghostty::TerminalOption.WRITE_PTY,
		(void*)callback
	);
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
	tmp.scratch = (gpu::CellInstance*)libc::malloc((usz)gpu::MAX_CELLS * gpu::CellInstance::size);
	if (!tmp.scratch)
	{
		io::eprintfn("exousia: failed to allocate cell instance buffer");
		tmp.deinit();
		return false;
	}
	*self = tmp;
	return true;
}

fn void View.deinit(&self)
{
	if (self.scratch) libc::free(self.scratch);
	if (self.event) libghostty::key_event_free(self.event);
	if (self.encoder) libghostty::key_encoder_free(self.encoder);
	if (self.cells) libghostty::row_cells_free(self.cells);
	if (self.rows) libghostty::row_iterator_free(self.rows);
	if (self.state) libghostty::render_state_free(self.state);
	if (self.terminal) libghostty::terminal_free(self.terminal);
	*self = {};
}

fn float[4] rgb_to_vec4(libghostty::ColorRgb c, float alpha) @inline
{
	return { (float)c.r / 255.0f, (float)c.g / 255.0f, (float)c.b / 255.0f, alpha };
}

struct DrawResult
{
	bool ok;
	bool rendered;
}

// Extract one complete frame from libghostty's render state and submit it to
// the SDL3 GPU pipeline (grid pass + post-processing shader pass).
fn DrawResult View.draw(&self, gpu::Renderer* renderer, bool force_present)
{
	libghostty::Result r = libghostty::render_state_update(self.state, self.terminal);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: render_state_update failed (%d)", (int)r);
		return { .ok = false, .rendered = false };
	}

	libghostty::Dirty dirty = libghostty::Dirty.FULL;
	libghostty::render_state_get(self.state, libghostty::RenderData.DIRTY, &dirty);
	if (!force_present && dirty == libghostty::Dirty.FALSE && !renderer.animated_post)
	{
		return { .ok = true, .rendered = false };
	}

	libghostty::RenderColors colors = { .size = libghostty::RenderColors::size };
	r = libghostty::render_state_get(self.state, libghostty::RenderData.COLORS, &colors);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: render_state_get(COLORS) failed (%d)", (int)r);
		return { .ok = false, .rendered = false };
	}

	libghostty::RenderCursor cursor = { .size = libghostty::RenderCursor::size };
	bool has_cursor = libghostty::render_state_get(
		self.state,
		libghostty::RenderData.CURSOR,
		&cursor
	) == libghostty::Result.SUCCESS && cursor.visible && cursor.viewport_has_value;

	r = libghostty::render_state_get(self.state, libghostty::RenderData.ROW_ITERATOR, &self.rows);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: render_state_get(ROW_ITERATOR) failed (%d)", (int)r);
		return { .ok = false, .rendered = false };
	}

	gpu::Metrics m = renderer.metrics;
	float cw = (float)m.cell_width;
	float ch = (float)m.cell_height;
	float pad = (float)m.padding;

	libghostty::ColorRgb cur_rgb = colors.cursor_has_value ? colors.cursor : colors.foreground;
	float[4] cursor_color = rgb_to_vec4(cur_rgb, 1.0f);
	float[4] cursor_rect = { 0.0f, 0.0f, 0.0f, 0.0f };
	if (has_cursor)
	{
		cursor_rect = {
			pad + (float)cursor.viewport_x * cw,
			pad + (float)cursor.viewport_y * ch,
			cw,
			ch,
		};
	}

	uint count = 0;
	int row_idx = 0;
	while (libghostty::row_iterator_next(self.rows))
	{
		if (libghostty::row_get(self.rows, libghostty::RowData.CELLS, &self.cells) == libghostty::Result.SUCCESS)
		{
			float py = pad + (float)row_idx * ch;
			int col_idx = 0;
			while (libghostty::row_cells_next(self.cells))
			{
				if (count >= gpu::MAX_CELLS) break;

				libghostty::Style style = {};
				libghostty::row_cells_get(self.cells, libghostty::CellData.STYLE, &style);

				libghostty::ColorRgb fg = colors.foreground;
				libghostty::row_cells_get(self.cells, libghostty::CellData.FG_COLOR, &fg);
				libghostty::ColorRgb bg = colors.background;
				libghostty::row_cells_get(self.cells, libghostty::CellData.BG_COLOR, &bg);
				if ((style.flags & libghostty::STYLE_FLAG_INVERSE) != 0)
				{
					libghostty::ColorRgb tmp = fg;
					fg = bg;
					bg = tmp;
				}

				float[4] uv = { 0.0f, 0.0f, 0.0f, 0.0f };
				float[4] grect = { 0.0f, 0.0f, 0.0f, 0.0f };
				if ((style.flags & libghostty::STYLE_FLAG_INVISIBLE) == 0)
				{
					char[64] utf8;
					libghostty::Buffer text = { .ptr = &utf8[0], .cap = utf8.len, .len = 0 };
					libghostty::Result tr = libghostty::row_cells_get(
						self.cells,
						libghostty::CellData.GRAPHEMES_UTF8,
						&text
					);
					if (tr == libghostty::Result.SUCCESS && text.len > 0 && text.len < utf8.len)
					{
						// Skip rasterizing plain ASCII spaces.
						if (!(text.len == 1 && utf8[0] == ' '))
						{
							utf8[text.len] = 0;
							char variant = 0;
							if ((style.flags & libghostty::STYLE_FLAG_BOLD) != 0) variant |= 1;
							if ((style.flags & libghostty::STYLE_FLAG_ITALIC) != 0) variant |= 2;
							gpu::GlyphEntry g = renderer.get_glyph(&utf8[0], text.len, variant);
							if (g.has_pixels)
							{
								uv = { g.u0, g.v0, g.u1, g.v1 };
								float gy = (ch - (float)g.h) * 0.5f;
								grect = { 0.0f, gy, (float)g.w, (float)g.h };
							}
						}
					}
				}

				float style_bits = 0.0f;
				if ((style.flags & libghostty::STYLE_FLAG_STRIKETHROUGH) != 0) style_bits += 2.0f;
				if ((style.flags & libghostty::STYLE_FLAG_BOLD) != 0) style_bits += 4.0f;
				if ((style.flags & libghostty::STYLE_FLAG_FAINT) != 0) style_bits += 8.0f;

				float cursor_kind = 0.0f;
				float cursor_alpha = 0.0f;
				if (has_cursor && col_idx == (int)cursor.viewport_x && row_idx == (int)cursor.viewport_y)
				{
					switch (cursor.visual_style)
					{
						case libghostty::CursorStyle.BAR:
							cursor_kind = 2.0f;
							cursor_alpha = 1.0f;
						case libghostty::CursorStyle.UNDERLINE:
							cursor_kind = 3.0f;
							cursor_alpha = 1.0f;
						case libghostty::CursorStyle.BLOCK_HOLLOW:
							cursor_kind = 4.0f;
							cursor_alpha = 1.0f;
						default:
							cursor_kind = 1.0f;
							cursor_alpha = 0.65f;
					}
				}

				self.scratch[count] = {
					.rect = { pad + (float)col_idx * cw, py, cw, ch },
					.uv = uv,
					.fg_color = rgb_to_vec4(fg, 1.0f),
					.bg_color = rgb_to_vec4(bg, 1.0f),
					.glyph_rect = grect,
					.flags = { style_bits, cursor_kind, cursor_alpha, 0.0f },
				};
				count++;
				col_idx++;
			}
		}
		row_idx++;
	}

	sdl3::FColor clear_bg = {
		.r = (float)colors.background.r / 255.0f,
		.g = (float)colors.background.g / 255.0f,
		.b = (float)colors.background.b / 255.0f,
		.a = 1.0f,
	};

	if (!renderer.present_frame(self.scratch, count, clear_bg, cursor_color, cursor_rect))
	{
		return { .ok = false, .rendered = false };
	}

	r = libghostty::render_state_clean(self.state);
	if (r != libghostty::Result.SUCCESS)
	{
		io::eprintfn("exousia: render_state_clean failed (%d)", (int)r);
		return { .ok = false, .rendered = true };
	}
	return { .ok = true, .rendered = true };
}

// Encode a non-text key press through libghostty so application cursor mode,
// backarrow mode, modifyOtherKeys and enabled Kitty flags are respected.
fn void View.send_key(
	&self,
	pty::Pty* target,
	libghostty::Key key,
	libghostty::KeyAction action,
	ushort mods,
	uint unshifted
)
{
	libghostty::Result r = libghostty::key_encoder_set_from_terminal(self.encoder, self.terminal);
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

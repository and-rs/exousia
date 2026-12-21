module exousia::vt_test;
import exousia::ghostty;
import std::core::test;

alias ColorRgb = ghostty::ColorRgb;
alias Style = ghostty::Style;
alias RenderCursor = ghostty::RenderCursor;
alias RenderColors = ghostty::RenderColors;
alias CodepointBuffer = ghostty::CodepointBuffer;
alias Buffer = ghostty::Buffer;
alias StringView = ghostty::StringView;

// Read one row through the same render-state cell API the GUI renderer uses.
// The test only writes ASCII, and trailing blanks are trimmed for comparison.
// `out` is caller-owned storage because C3 slices do not own memory.
fn String read_row(ghostty::RowCells cells, char* out)
{
	int col = 0;
	while (ghostty::row_cells_next(cells))
	{
		uint cp = 0;
		ghostty::CodepointBuffer buf = { .ptr = &cp, .cap = 1 };
		ghostty::Result r = ghostty::row_cells_get(cells, ghostty::CellData.GRAPHEMES_BUF, &buf);
		if (r != ghostty::Result.SUCCESS && r != ghostty::Result.OUT_OF_SPACE) return "";
		if (buf.len == 0)
		{
			out[col] = ' ';
		}
		else if (cp > 0x7e)
		{
			out[col] = '?';
		}
		else
		{
			out[col] = (char)cp;
		}
		col++;
	}
	sz len = col;
	while (len > 0 && out[len - 1] == ' ') len--;
	return (String)out[:len];
}

fn bool same_rgb(ColorRgb a, ColorRgb b) @inline
{
	return a.r == b.r && a.g == b.g && a.b == b.b;
}

fn void abi_layout_matches_pinned_headers() @test
{
	// Values measured from the pinned libghostty-vt 1.1.0 headers on x86_64.
	test::eq(3, ColorRgb::size);
	test::eq(16, Style::size);
	test::eq(24, RenderCursor::size);
	test::eq(792, RenderColors::size);
	test::eq(24, CodepointBuffer::size);
	test::eq(24, Buffer::size);
	test::eq(16, StringView::size);
}

fn void vt_controls_sgr_and_render_state() @test
{
	ghostty::Terminal terminal;
	test::eq(ghostty::Result.SUCCESS, ghostty::terminal_new(null, &terminal, 80, 24));
	defer ghostty::terminal_free(terminal);

	ghostty::RenderState state;
	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_new(null, &state));
	defer ghostty::render_state_free(state);

	ghostty::RowIterator rows;
	test::eq(ghostty::Result.SUCCESS, ghostty::row_iterator_new(null, &rows));
	defer ghostty::row_iterator_free(rows);

	ghostty::RowCells cells;
	test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_new(null, &cells));
	defer ghostty::row_cells_free(cells);

	// Raw text "junk" is cleared, "OK" is overwritten as "RK" with R red and
	// K bold green, row 1 is erased then rewritten, "end" moves to (4, 2),
	// and "T" gets truecolor orange on row 3.
	String input = "junk\x1b[2J\x1b[H\x1b[1;32mOK\x1b[0m\r\n"
		"\x1b[2Krow2\x1b[1;1H\x1b[31mR\x1b[0m"
		"\x1b[4;1H\x1b[38;2;255;128;0mT\x1b[0m\x1b[3;5Hend";
	ghostty::terminal_vt_write(terminal, input.ptr, input.len);

	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_update(state, terminal));

	ghostty::RenderColors colors = { .size = RenderColors::size };
	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_get(state, ghostty::RenderData.COLORS, &colors));

	ghostty::Dirty dirty;
	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_get(state, ghostty::RenderData.DIRTY, &dirty));
	test::ne(ghostty::Dirty.FALSE, dirty);

	ghostty::RenderCursor cursor = { .size = RenderCursor::size };
	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_get(state, ghostty::RenderData.CURSOR, &cursor));
	test::@check(cursor.visible, "cursor should be visible");
	test::@check(cursor.viewport_has_value, "cursor should be in viewport");
	test::eq(7, (int)cursor.viewport_x);
	test::eq(2, (int)cursor.viewport_y);
	test::eq(ghostty::CursorStyle.BLOCK, cursor.visual_style);

	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_get(state, ghostty::RenderData.ROW_ITERATOR, &rows));

	int row = 0;
	while (ghostty::row_iterator_next(rows))
	{
		test::eq(ghostty::Result.SUCCESS, ghostty::row_get(rows, ghostty::RowData.CELLS, &cells));
		char[80] line;
		String text = read_row(cells, &line[0]);
		switch (row)
		{
			case 0:
				test::eq("RK", text);
				// Cell 0: overwritten red R from palette index 1.
				test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_select(cells, 0));
				ghostty::ColorRgb fg;
				test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_get(cells, ghostty::CellData.FG_COLOR, &fg));
				test::@check(same_rgb(colors.palette[1], fg), "cell 0 should be palette red");
				ghostty::Style red_style;
				test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_get(cells, ghostty::CellData.STYLE, &red_style));
				test::eq(0, (int)(red_style.flags & ghostty::STYLE_FLAG_BOLD));
				// Cell 1: bold green K from palette index 2.
				test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_select(cells, 1));
				test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_get(cells, ghostty::CellData.FG_COLOR, &fg));
				test::@check(same_rgb(colors.palette[2], fg), "cell 1 should be palette green");
				ghostty::Style green_style;
				test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_get(cells, ghostty::CellData.STYLE, &green_style));
				test::ne(0, (int)(green_style.flags & ghostty::STYLE_FLAG_BOLD));
				ghostty::ColorRgb bg;
				test::eq(ghostty::Result.NO_VALUE, ghostty::row_cells_get(cells, ghostty::CellData.BG_COLOR, &bg));
			case 1:
				test::eq("row2", text);
			case 2:
				test::eq("    end", text);
			case 3:
				test::eq("T", text);
				test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_select(cells, 0));
				ghostty::ColorRgb fg;
				test::eq(ghostty::Result.SUCCESS, ghostty::row_cells_get(cells, ghostty::CellData.FG_COLOR, &fg));
				ghostty::ColorRgb orange = { .r = 255, .g = 128, .b = 0 };
				test::@check(same_rgb(orange, fg), "cell should be truecolor orange");
			default:
				test::eq("", text);
		}
		row++;
	}
	test::eq(24, row);

	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_clean(state));
	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_get(state, ghostty::RenderData.DIRTY, &dirty));
	test::eq(ghostty::Dirty.FALSE, dirty);
}

fn void abi_error_paths_return_status() @test
{
	ghostty::Terminal terminal;
	test::eq(ghostty::Result.INVALID_VALUE, ghostty::terminal_new(null, &terminal, 0, 24));

	ghostty::RenderState state;
	test::eq(ghostty::Result.SUCCESS, ghostty::render_state_new(null, &state));
	defer ghostty::render_state_free(state);
	test::eq(ghostty::Result.INVALID_VALUE, ghostty::render_state_update(state, (ghostty::Terminal)null));
	test::eq(ghostty::Result.INVALID_VALUE, ghostty::render_state_clean((ghostty::RenderState)null));

	ghostty::KeyEncoder encoder;
	test::eq(ghostty::Result.SUCCESS, ghostty::key_encoder_new(null, &encoder));
	defer ghostty::key_encoder_free(encoder);
	ghostty::KeyEvent event;
	test::eq(ghostty::Result.SUCCESS, ghostty::key_event_new(null, &event));
	defer ghostty::key_event_free(event);
	test::eq(ghostty::Result.SUCCESS, ghostty::key_event_set_key(event, ghostty::Key.C));
	test::eq(ghostty::Result.SUCCESS, ghostty::key_event_set_action(event, ghostty::KeyAction.PRESS));
	test::eq(ghostty::Result.SUCCESS, ghostty::key_event_set_mods(event, ghostty::MODS_CTRL));
	test::eq(ghostty::Result.SUCCESS, ghostty::key_event_set_utf8(event, { .ptr = null, .len = 0 }));
	char[16] out;
	usz written = 0;
	test::eq(ghostty::Result.SUCCESS, ghostty::key_encoder_encode(encoder, event, &out[0], out.len, &written));
	test::eq(1, (int)written);
	test::eq(3, (int)out[0]);
}

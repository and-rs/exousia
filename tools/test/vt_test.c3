module exousia::vt_test;
import exousia::libghostty;
import exousia::sdl3;
import exousia::gpu;
import std::core::test;

alias ColorRgb = libghostty::ColorRgb;
alias Style = libghostty::Style;
alias RenderCursor = libghostty::RenderCursor;
alias RenderColors = libghostty::RenderColors;
alias CodepointBuffer = libghostty::CodepointBuffer;
alias Buffer = libghostty::Buffer;
alias StringView = libghostty::StringView;

// Read one row through the same render-state cell API the GUI renderer uses.
// The test only writes ASCII, and trailing blanks are trimmed for comparison.
// `out` is caller-owned storage because C3 slices do not own memory.
fn String read_row(libghostty::RowCells cells, char* out)
{
	int col = 0;
	while (libghostty::row_cells_next(cells))
	{
		uint cp = 0;
		libghostty::CodepointBuffer buf = { .ptr = &cp, .cap = 1 };
		libghostty::Result r = libghostty::row_cells_get(cells, libghostty::CellData.GRAPHEMES_BUF, &buf);
		if (r != libghostty::Result.SUCCESS && r != libghostty::Result.OUT_OF_SPACE) return "";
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
	libghostty::Terminal terminal;
	test::eq(libghostty::Result.SUCCESS, libghostty::terminal_new(null, &terminal, 80, 24));
	defer libghostty::terminal_free(terminal);

	libghostty::RenderState state;
	test::eq(libghostty::Result.SUCCESS, libghostty::render_state_new(null, &state));
	defer libghostty::render_state_free(state);

	libghostty::RowIterator rows;
	test::eq(libghostty::Result.SUCCESS, libghostty::row_iterator_new(null, &rows));
	defer libghostty::row_iterator_free(rows);

	libghostty::RowCells cells;
	test::eq(libghostty::Result.SUCCESS, libghostty::row_cells_new(null, &cells));
	defer libghostty::row_cells_free(cells);

	// Raw text "junk" is cleared, "OK" is overwritten as "RK" with R red and
	// K bold green, row 1 is erased then rewritten, "end" moves to (4, 2),
	// and "T" gets truecolor orange on row 3.
	String input = "junk\x1b[2J\x1b[H\x1b[1;32mOK\x1b[0m\r\n"
		"\x1b[2Krow2\x1b[1;1H\x1b[31mR\x1b[0m"
		"\x1b[4;1H\x1b[38;2;255;128;0mT\x1b[0m\x1b[3;5Hend";
	libghostty::terminal_vt_write(terminal, input.ptr, input.len);

	test::eq(libghostty::Result.SUCCESS, libghostty::render_state_update(state, terminal));

	libghostty::RenderColors colors = { .size = RenderColors::size };
	test::eq(libghostty::Result.SUCCESS, libghostty::render_state_get(state, libghostty::RenderData.COLORS, &colors));

	libghostty::Dirty dirty;
	test::eq(libghostty::Result.SUCCESS, libghostty::render_state_get(state, libghostty::RenderData.DIRTY, &dirty));
	test::ne(libghostty::Dirty.FALSE, dirty);

	libghostty::RenderCursor cursor = { .size = RenderCursor::size };
	test::eq(libghostty::Result.SUCCESS, libghostty::render_state_get(state, libghostty::RenderData.CURSOR, &cursor));
	test::@check(cursor.visible, "cursor should be visible");
	test::@check(cursor.viewport_has_value, "cursor should be in viewport");
	test::eq(7, (int)cursor.viewport_x);
	test::eq(2, (int)cursor.viewport_y);
	test::eq(libghostty::CursorStyle.BLOCK, cursor.visual_style);

	test::eq(
		libghostty::Result.SUCCESS,
		libghostty::render_state_get(state, libghostty::RenderData.ROW_ITERATOR, &rows)
	);

	int row = 0;
	while (libghostty::row_iterator_next(rows))
	{
		test::eq(libghostty::Result.SUCCESS, libghostty::row_get(rows, libghostty::RowData.CELLS, &cells));
		char[80] line;
		String text = read_row(cells, &line[0]);
		switch (row)
		{
			case 0:
				test::eq("RK", text);
				// Cell 0: overwritten red R from palette index 1.
				test::eq(libghostty::Result.SUCCESS, libghostty::row_cells_select(cells, 0));
				libghostty::ColorRgb fg;
				test::eq(
					libghostty::Result.SUCCESS,
					libghostty::row_cells_get(cells, libghostty::CellData.FG_COLOR, &fg)
				);
				test::@check(same_rgb(colors.palette[1], fg), "cell 0 should be palette red");
				libghostty::Style red_style;
				test::eq(
					libghostty::Result.SUCCESS,
					libghostty::row_cells_get(cells, libghostty::CellData.STYLE, &red_style)
				);
				test::eq(0, (int)(red_style.flags & libghostty::STYLE_FLAG_BOLD));
				// Cell 1: bold green K from palette index 2.
				test::eq(libghostty::Result.SUCCESS, libghostty::row_cells_select(cells, 1));
				test::eq(
					libghostty::Result.SUCCESS,
					libghostty::row_cells_get(cells, libghostty::CellData.FG_COLOR, &fg)
				);
				test::@check(same_rgb(colors.palette[2], fg), "cell 1 should be palette green");
				libghostty::Style green_style;
				test::eq(
					libghostty::Result.SUCCESS,
					libghostty::row_cells_get(cells, libghostty::CellData.STYLE, &green_style)
				);
				test::ne(0, (int)(green_style.flags & libghostty::STYLE_FLAG_BOLD));
				libghostty::ColorRgb bg;
				test::eq(
					libghostty::Result.NO_VALUE,
					libghostty::row_cells_get(cells, libghostty::CellData.BG_COLOR, &bg)
				);
			case 1:
				test::eq("row2", text);
			case 2:
				test::eq("    end", text);
			case 3:
				test::eq("T", text);
				test::eq(libghostty::Result.SUCCESS, libghostty::row_cells_select(cells, 0));
				libghostty::ColorRgb fg;
				test::eq(
					libghostty::Result.SUCCESS,
					libghostty::row_cells_get(cells, libghostty::CellData.FG_COLOR, &fg)
				);
				libghostty::ColorRgb orange = { .r = 255, .g = 128, .b = 0 };
				test::@check(same_rgb(orange, fg), "cell should be truecolor orange");
			default:
				test::eq("", text);
		}
		row++;
	}
	test::eq(24, row);

	test::eq(libghostty::Result.SUCCESS, libghostty::render_state_clean(state));
	test::eq(libghostty::Result.SUCCESS, libghostty::render_state_get(state, libghostty::RenderData.DIRTY, &dirty));
	test::eq(libghostty::Dirty.FALSE, dirty);
}

fn void abi_error_paths_return_status() @test
{
	libghostty::Terminal terminal;
	test::eq(libghostty::Result.INVALID_VALUE, libghostty::terminal_new(null, &terminal, 0, 24));

	libghostty::RenderState state;
	test::eq(libghostty::Result.SUCCESS, libghostty::render_state_new(null, &state));
	defer libghostty::render_state_free(state);
	test::eq(libghostty::Result.INVALID_VALUE, libghostty::render_state_update(state, (libghostty::Terminal)null));
	test::eq(libghostty::Result.INVALID_VALUE, libghostty::render_state_clean((libghostty::RenderState)null));

	libghostty::KeyEncoder encoder;
	test::eq(libghostty::Result.SUCCESS, libghostty::key_encoder_new(null, &encoder));
	defer libghostty::key_encoder_free(encoder);
	libghostty::KeyEvent event;
	test::eq(libghostty::Result.SUCCESS, libghostty::key_event_new(null, &event));
	defer libghostty::key_event_free(event);
	test::eq(libghostty::Result.SUCCESS, libghostty::key_event_set_key(event, libghostty::Key.C));
	test::eq(libghostty::Result.SUCCESS, libghostty::key_event_set_action(event, libghostty::KeyAction.PRESS));
	test::eq(libghostty::Result.SUCCESS, libghostty::key_event_set_mods(event, libghostty::MODS_CTRL));
	test::eq(libghostty::Result.SUCCESS, libghostty::key_event_set_utf8(event, { .ptr = null, .len = 0 }));
	char[16] out;
	usz written = 0;
	test::eq(libghostty::Result.SUCCESS, libghostty::key_encoder_encode(encoder, event, &out[0], out.len, &written));
	test::eq(1, (int)written);
	test::eq(3, (int)out[0]);
}

fn void sdl3_and_gpu_abi_layout_matches_pinned_headers() @test
{
	// Values measured from the pinned SDL3 3.4.20 headers on x86_64.
	test::eq(128, sdl3::Event::size);
	test::eq(40, sdl3::KeyboardEvent::size);
	test::eq(32, sdl3::TextInputEvent::size);
	test::eq(32, sdl3::WindowEvent::size);
	test::eq(4, sdl3::Color::size);
	test::eq(16, sdl3::FColor::size);
	test::eq(48, sdl3::Surface::size);
	test::eq(56, sdl3::GpuShaderCreateInfo::size);
	test::eq(36, sdl3::GpuTextureCreateInfo::size);
	test::eq(12, sdl3::GpuBufferCreateInfo::size);
	test::eq(12, sdl3::GpuTransferBufferCreateInfo::size);
	test::eq(52, sdl3::GpuSamplerCreateInfo::size);
	test::eq(32, sdl3::GpuColorTargetBlendState::size);
	test::eq(36, sdl3::GpuColorTargetDescription::size);
	test::eq(24, sdl3::GpuGraphicsPipelineTargetInfo::size);
	test::eq(32, sdl3::GpuVertexInputState::size);
	test::eq(28, sdl3::GpuRasterizerState::size);
	test::eq(12, sdl3::GpuMultisampleState::size);
	test::eq(44, sdl3::GpuDepthStencilState::size);
	test::eq(168, sdl3::GpuGraphicsPipelineCreateInfo::size);
	test::eq(64, sdl3::GpuColorTargetInfo::size);
	test::eq(24, sdl3::GpuViewport::size);
	test::eq(24, sdl3::GpuTextureTransferInfo::size);
	test::eq(16, sdl3::GpuTransferBufferLocation::size);
	test::eq(40, sdl3::GpuTextureRegion::size);
	test::eq(16, sdl3::GpuBufferRegion::size);
	test::eq(16, sdl3::GpuTextureSamplerBinding::size);

	// GPU std140/std430 shader buffer structs (all 16-byte aligned).
	test::eq(96, gpu::CellInstance::size);
	test::eq(32, gpu::GridUniforms::size);
	test::eq(64, gpu::PostUniforms::size);
}

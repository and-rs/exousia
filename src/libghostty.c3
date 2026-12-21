// Minimal typed C ABI layer for the libghostty-vt 1.1.0 APIs Exousia uses.
// Keep this file in sync with the pinned headers; it is deliberately not a
// general binding. Opaque handles are pointers, callback pointers and sized
// structs are passed exactly as the C API expects.
module exousia::libghostty;

typedef Terminal = void*;
typedef RenderState = void*;
typedef RowIterator = void*;
typedef RowCells = void*;
typedef KeyEncoder = void*;
typedef KeyEvent = void*;

constdef Result : int
{
	SUCCESS        =  0,
	OUT_OF_MEMORY  = -1,
	INVALID_VALUE  = -2,
	OUT_OF_SPACE   = -3,
	NO_VALUE       = -4,
	IO_ERROR       = -5,
	LIMIT_EXCEEDED = -6,
	REJECTED       = -7,
	UNSUPPORTED    = -8,
}

constdef TerminalOption : int
{
	USERDATA  = 1,
	WRITE_PTY = 2,
}

constdef RenderData : int
{
	DIRTY                     = 3,
	ROW_ITERATOR              = 4,
	COLOR_BACKGROUND          = 5,
	COLOR_FOREGROUND          = 6,
	COLOR_CURSOR              = 7,
	COLOR_CURSOR_HAS_VALUE    = 8,
	COLOR_PALETTE             = 9,
	CURSOR_VISUAL_STYLE       = 10,
	CURSOR_VISIBLE            = 11,
	CURSOR_BLINKING           = 12,
	CURSOR_PASSWORD_INPUT     = 13,
	CURSOR_VIEWPORT_HAS_VALUE = 14,
	CURSOR_VIEWPORT_X         = 15,
	CURSOR_VIEWPORT_Y         = 16,
	CURSOR_VIEWPORT_WIDE_TAIL = 17,
	CURSOR                    = 18,
	COLORS                    = 19,
}

constdef Dirty : int
{
	FALSE   = 0,
	PARTIAL = 1,
	FULL    = 2,
}

constdef RowData : int
{
	CELLS = 3,
}

constdef CellData : int
{
	STYLE          = 2,
	GRAPHEMES_LEN  = 3,
	GRAPHEMES_BUF  = 4,
	BG_COLOR       = 5,
	FG_COLOR       = 6,
	GRAPHEMES_UTF8 = 9,
}

constdef CursorStyle : int
{
	BAR          = 0,
	BLOCK        = 1,
	UNDERLINE    = 2,
	BLOCK_HOLLOW = 3,
}

struct ColorRgb
{
	char r;
	char g;
	char b;
}

struct StyleColor
{
	char tag;
	union value
	{
		char palette;
		ColorRgb rgb;
	}
}

struct Style
{
	StyleColor fg_color;
	StyleColor bg_color;
	StyleColor underline_color;
	ushort flags;
	ushort reserved;
}

struct CodepointBuffer
{
	uint* ptr;
	usz cap;
	usz len;
}

struct Buffer
{
	char* ptr;
	usz cap;
	usz len;
}

struct StringView
{
	char* ptr;
	usz len;
}

struct RenderCursor
{
	usz size;
	bool viewport_has_value;
	ushort viewport_x;
	ushort viewport_y;
	bool wide_tail;
	bool visible;
	bool blinking;
	bool password_input;
	CursorStyle visual_style;
}

struct RenderColors
{
	usz size;
	ColorRgb background;
	ColorRgb foreground;
	ColorRgb cursor;
	bool cursor_has_value;
	ColorRgb[256] palette;
}

// C ABI constants from the pinned 1.1.0 headers.
const ushort STYLE_FLAG_BOLD          = 1 << 0;
const ushort STYLE_FLAG_ITALIC        = 1 << 1;
const ushort STYLE_FLAG_FAINT         = 1 << 2;
const ushort STYLE_FLAG_BLINK         = 1 << 3;
const ushort STYLE_FLAG_INVERSE       = 1 << 4;
const ushort STYLE_FLAG_INVISIBLE     = 1 << 5;
const ushort STYLE_FLAG_STRIKETHROUGH = 1 << 6;
const ushort STYLE_FLAG_OVERLINE      = 1 << 7;
const char STYLE_COLOR_PALETTE        = 1;
const char STYLE_COLOR_RGB            = 2;

const ushort MODS_SHIFT = 1 << 0;
const ushort MODS_CTRL  = 1 << 1;
const ushort MODS_ALT   = 1 << 2;
const ushort MODS_SUPER = 1 << 3;

constdef KeyAction : int
{
	RELEASE = 0,
	PRESS   = 1,
	REPEAT  = 2,
}

constdef Key : int
{
	UNIDENTIFIED = 0,
	DIGIT_0      = 6,
	A            = 20,
	B            = 21,
	C            = 22,
	D            = 23,
	E            = 24,
	F            = 25,
	G            = 26,
	H            = 27,
	I            = 28,
	J            = 29,
	K            = 30,
	L            = 31,
	M            = 32,
	N            = 33,
	O            = 34,
	P            = 35,
	Q            = 36,
	R            = 37,
	S            = 38,
	T            = 39,
	U            = 40,
	V            = 41,
	W            = 42,
	X            = 43,
	Y            = 44,
	Z            = 45,
	BACKSPACE    = 53,
	ENTER        = 58,
	TAB          = 64,
	DELETE       = 68,
	END          = 69,
	HOME         = 71,
	PAGE_DOWN    = 73,
	PAGE_UP      = 74,
	ARROW_DOWN   = 75,
	ARROW_LEFT   = 76,
	ARROW_RIGHT  = 77,
	ARROW_UP     = 78,
	ESCAPE       = 120,
	F1           = 121,
	F2           = 122,
	F3           = 123,
	F4           = 124,
	F5           = 125,
	F6           = 126,
	F7           = 127,
	F8           = 128,
	F9           = 129,
	F10          = 130,
	F11          = 131,
	F12          = 132,
}

alias WritePtyFn = fn void(Terminal terminal, void* userdata, char* data, usz len);

// Terminal
extern fn Result terminal_new(void* allocator, Terminal* terminal, ushort cols, ushort rows) @cname("ghostty_terminal_new");
extern fn void terminal_free(Terminal terminal) @cname("ghostty_terminal_free");
extern fn Result terminal_set(Terminal terminal, TerminalOption option, void* value) @cname("ghostty_terminal_set");
extern fn void terminal_vt_write(Terminal terminal, char* data, usz len) @cname("ghostty_terminal_vt_write");

// Render state
extern fn Result render_state_new(void* allocator, RenderState* state) @cname("ghostty_render_state_new");
extern fn void render_state_free(RenderState state) @cname("ghostty_render_state_free");
extern fn Result render_state_update(RenderState state, Terminal terminal) @cname("ghostty_render_state_update");
extern fn Result render_state_clean(RenderState state) @cname("ghostty_render_state_clean");
extern fn Result render_state_get(RenderState state, RenderData data, void* out) @cname("ghostty_render_state_get");

extern fn Result row_iterator_new(void* allocator, RowIterator* iterator) @cname("ghostty_render_state_row_iterator_new");
extern fn void row_iterator_free(RowIterator iterator) @cname("ghostty_render_state_row_iterator_free");
extern fn bool row_iterator_next(RowIterator iterator) @cname("ghostty_render_state_row_iterator_next");
extern fn Result row_get(RowIterator iterator, RowData data, void* out) @cname("ghostty_render_state_row_get");

extern fn Result row_cells_new(void* allocator, RowCells* cells) @cname("ghostty_render_state_row_cells_new");
extern fn bool row_cells_next(RowCells cells) @cname("ghostty_render_state_row_cells_next");
extern fn Result row_cells_select(RowCells cells, ushort x) @cname("ghostty_render_state_row_cells_select");
extern fn Result row_cells_get(RowCells cells, CellData data, void* out) @cname("ghostty_render_state_row_cells_get");
extern fn void row_cells_free(RowCells cells) @cname("ghostty_render_state_row_cells_free");

// Key encoder
extern fn Result key_encoder_new(void* allocator, KeyEncoder* encoder) @cname("ghostty_key_encoder_new");
extern fn void key_encoder_free(KeyEncoder encoder) @cname("ghostty_key_encoder_free");
extern fn Result key_encoder_set_from_terminal(KeyEncoder encoder, Terminal terminal) @cname("ghostty_key_encoder_set_from_terminal");
extern fn Result key_encoder_encode(
	KeyEncoder encoder,
	KeyEvent event,
	char* buf,
	usz buf_len,
	usz* out_written
) @cname("ghostty_key_encoder_encode");

extern fn Result key_event_new(void* allocator, KeyEvent* event) @cname("ghostty_key_event_new");
extern fn void key_event_free(KeyEvent event) @cname("ghostty_key_event_free");
extern fn Result key_event_set_action(KeyEvent event, KeyAction action) @cname("ghostty_key_event_set_action");
extern fn Result key_event_set_key(KeyEvent event, Key key) @cname("ghostty_key_event_set_key");
extern fn Result key_event_set_mods(KeyEvent event, ushort mods) @cname("ghostty_key_event_set_mods");
extern fn Result key_event_set_consumed_mods(KeyEvent event, ushort consumed_mods) @cname("ghostty_key_event_set_consumed_mods");
extern fn Result key_event_set_utf8(KeyEvent event, StringView utf8) @cname("ghostty_key_event_set_utf8");
extern fn Result key_event_set_unshifted_codepoint(KeyEvent event, uint codepoint) @cname("ghostty_key_event_set_unshifted_codepoint");

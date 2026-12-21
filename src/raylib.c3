// Direct C ABI declarations for the small Raylib 6.2 surface Exousia uses.
// Upstream raylib6.c3l is a broad binding whose manifest also links raygui
// (not shipped by the pinned nixpkgs raylib); local declarations keep the
// surface and link requirements explicit. Layouts match raylib.h.
module exousia::raylib;

struct Color
{
	char r;
	char g;
	char b;
	char a;
}

struct Vector2
{
	float x;
	float y;
}

struct Rectangle
{
	float x;
	float y;
	float width;
	float height;
}

struct Texture
{
	uint id;
	int width;
	int height;
	int mipmaps;
	int format;
}

struct Font
{
	int base_size;
	int glyph_count;
	int glyph_padding;
	Texture texture;
	Rectangle* recs;
	void* glyphs;
}

const int LOG_WARNING = 4;

const int KEY_NULL          = 0;
const int KEY_ESCAPE        = 256;
const int KEY_ENTER         = 257;
const int KEY_TAB           = 258;
const int KEY_BACKSPACE     = 259;
const int KEY_INSERT        = 260;
const int KEY_DELETE        = 261;
const int KEY_RIGHT         = 262;
const int KEY_LEFT          = 263;
const int KEY_DOWN          = 264;
const int KEY_UP            = 265;
const int KEY_PAGE_UP       = 266;
const int KEY_PAGE_DOWN     = 267;
const int KEY_HOME          = 268;
const int KEY_END           = 269;
const int KEY_KP_ENTER      = 335;
const int KEY_LEFT_SHIFT    = 340;
const int KEY_LEFT_CONTROL  = 341;
const int KEY_LEFT_ALT      = 342;
const int KEY_LEFT_SUPER    = 343;
const int KEY_RIGHT_SHIFT   = 344;
const int KEY_RIGHT_CONTROL = 345;
const int KEY_RIGHT_ALT     = 346;
const int KEY_RIGHT_SUPER   = 347;
const int KEY_A             = 65;
const int KEY_B             = 66;
const int KEY_C             = 67;
const int KEY_D             = 68;
const int KEY_E             = 69;
const int KEY_F             = 70;
const int KEY_G             = 71;
const int KEY_H             = 72;
const int KEY_I             = 73;
const int KEY_J             = 74;
const int KEY_K             = 75;
const int KEY_L             = 76;
const int KEY_M             = 77;
const int KEY_N             = 78;
const int KEY_O             = 79;
const int KEY_P             = 80;
const int KEY_Q             = 81;
const int KEY_R             = 82;
const int KEY_S             = 83;
const int KEY_T             = 84;
const int KEY_U             = 85;
const int KEY_V             = 86;
const int KEY_W             = 87;
const int KEY_X             = 88;
const int KEY_Y             = 89;
const int KEY_Z             = 90;


extern fn void init_window(int width, int height, ZString title) @cname("InitWindow");
extern fn void close_window() @cname("CloseWindow");
extern fn bool window_should_close() @cname("WindowShouldClose");
extern fn bool is_window_ready() @cname("IsWindowReady");
extern fn void set_window_size(int width, int height) @cname("SetWindowSize");
extern fn void set_exit_key(int key) @cname("SetExitKey");
extern fn void set_trace_log_level(int level) @cname("SetTraceLogLevel");
extern fn void set_target_fps(int fps) @cname("SetTargetFPS");

extern fn void begin_drawing() @cname("BeginDrawing");
extern fn void end_drawing() @cname("EndDrawing");
extern fn void clear_background(Color color) @cname("ClearBackground");
extern fn void draw_rectangle(int x, int y, int width, int height, Color color) @cname("DrawRectangle");

extern fn Font load_font_ex(ZString file_name, int font_size, int* codepoints, int codepoint_count) @cname("LoadFontEx");
extern fn bool is_font_valid(Font font) @cname("IsFontValid");
extern fn void unload_font(Font font) @cname("UnloadFont");
extern fn Vector2 measure_text_ex(Font font, ZString text, float font_size, float spacing) @cname("MeasureTextEx");
extern fn void draw_text_ex(Font font, ZString text, Vector2 position, float font_size, float spacing, Color tint) @cname("DrawTextEx");

extern fn int get_char_pressed() @cname("GetCharPressed");
extern fn bool is_key_pressed(int key) @cname("IsKeyPressed");
extern fn bool is_key_pressed_repeat(int key) @cname("IsKeyPressedRepeat");
extern fn bool is_key_down(int key) @cname("IsKeyDown");

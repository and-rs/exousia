// Minimal typed C ABI layer for the SDL3 3.4.20 (windowing, events, GPU API)
// and SDL3_ttf 3.2.2 surface Exousia uses. Keep in sync with the pinned
// headers; layout sizes are verified by tests in tools/test/vt_test.c3.
module exousia::sdl3;

typedef Window = void*;
typedef GpuDevice = void*;
typedef GpuBuffer = void*;
typedef GpuTransferBuffer = void*;
typedef GpuTexture = void*;
typedef GpuSampler = void*;
typedef GpuShader = void*;
typedef GpuGraphicsPipeline = void*;
typedef GpuCommandBuffer = void*;
typedef GpuRenderPass = void*;
typedef GpuCopyPass = void*;
typedef TtfFont = void*;

const uint INIT_VIDEO = 0x00000020;

const ulong WINDOW_RESIZABLE = 0x0000000000000020;
const ulong WINDOW_HIGH_PIXEL_DENSITY = 0x0000000000002000;

// Little-endian RGBA8888 in memory (R, G, B, A bytes) matching R8G8B8A8_UNORM.
const uint PIXELFORMAT_RGBA32 = 0x16762004;

// SDL_EventType values
const uint EVENT_QUIT = 0x100;
const uint EVENT_WINDOW_RESIZED = 0x206;
const uint EVENT_WINDOW_PIXEL_SIZE_CHANGED = 0x207;
const uint EVENT_WINDOW_CLOSE_REQUESTED = 0x210;
const uint EVENT_KEY_DOWN = 0x300;
const uint EVENT_KEY_UP = 0x301;
const uint EVENT_TEXT_INPUT = 0x303;

// SDL_Keymod flags
const ushort KMOD_LSHIFT = 0x0001;
const ushort KMOD_RSHIFT = 0x0002;
const ushort KMOD_LCTRL = 0x0040;
const ushort KMOD_RCTRL = 0x0080;
const ushort KMOD_LALT = 0x0100;
const ushort KMOD_RALT = 0x0200;
const ushort KMOD_LGUI = 0x0400;
const ushort KMOD_RGUI = 0x0800;
const ushort KMOD_SHIFT = KMOD_LSHIFT | KMOD_RSHIFT;
const ushort KMOD_CTRL = KMOD_LCTRL | KMOD_RCTRL;
const ushort KMOD_ALT = KMOD_LALT | KMOD_RALT;
const ushort KMOD_GUI = KMOD_LGUI | KMOD_RGUI;

// SDL_Scancode values (USB HID page 0x07)
const int SCANCODE_A = 4;
const int SCANCODE_Z = 29;
const int SCANCODE_1 = 30;
const int SCANCODE_0 = 39;
const int SCANCODE_RETURN = 40;
const int SCANCODE_ESCAPE = 41;
const int SCANCODE_BACKSPACE = 42;
const int SCANCODE_TAB = 43;
const int SCANCODE_F1 = 58;
const int SCANCODE_F12 = 69;
const int SCANCODE_INSERT = 73;
const int SCANCODE_HOME = 74;
const int SCANCODE_PAGEUP = 75;
const int SCANCODE_DELETE = 76;
const int SCANCODE_END = 77;
const int SCANCODE_PAGEDOWN = 78;
const int SCANCODE_RIGHT = 79;
const int SCANCODE_LEFT = 80;
const int SCANCODE_DOWN = 81;
const int SCANCODE_UP = 82;
const int SCANCODE_KP_ENTER = 88;

// SDL3_ttf style flags
const uint TTF_STYLE_NORMAL = 0x00;
const uint TTF_STYLE_BOLD = 0x01;
const uint TTF_STYLE_ITALIC = 0x02;

// SDL_GPU flags & enums
const uint GPU_SHADERFORMAT_SPIRV = 1u << 1;

const uint GPU_TEXTUREUSAGE_SAMPLER = 1u << 0;
const uint GPU_TEXTUREUSAGE_COLOR_TARGET = 1u << 1;

const uint GPU_BUFFERUSAGE_VERTEX = 1u << 0;
const uint GPU_BUFFERUSAGE_GRAPHICS_STORAGE_READ = 1u << 3;

constdef GpuPrimitiveType : int
{
	TRIANGLELIST = 0,
	TRIANGLESTRIP = 1,
}

constdef GpuLoadOp : int
{
	LOAD = 0,
	CLEAR = 1,
	DONT_CARE = 2,
}

constdef GpuStoreOp : int
{
	STORE = 0,
	DONT_CARE = 1,
}

constdef GpuTextureFormat : int
{
	INVALID = 0,
	R8G8B8A8_UNORM = 4,
	B8G8R8A8_UNORM = 12,
	R8G8B8A8_UNORM_SRGB = 52,
	B8G8R8A8_UNORM_SRGB = 53,
}

constdef GpuTextureType : int
{
	D2 = 0,
}

constdef GpuSampleCount : int
{
	COUNT_1 = 0,
}

constdef GpuTransferBufferUsage : int
{
	UPLOAD = 0,
	DOWNLOAD = 1,
}

constdef GpuShaderStage : int
{
	VERTEX = 0,
	FRAGMENT = 1,
}

constdef GpuFillMode : int
{
	FILL = 0,
	LINE = 1,
}

constdef GpuCullMode : int
{
	NONE = 0,
	FRONT = 1,
	BACK = 2,
}

constdef GpuFrontFace : int
{
	COUNTER_CLOCKWISE = 0,
	CLOCKWISE = 1,
}

constdef GpuFilter : int
{
	NEAREST = 0,
	LINEAR = 1,
}

constdef GpuSamplerMipmapMode : int
{
	NEAREST = 0,
	LINEAR = 1,
}

constdef GpuSamplerAddressMode : int
{
	REPEAT = 0,
	MIRRORED_REPEAT = 1,
	CLAMP_TO_EDGE = 2,
}

constdef GpuPresentMode : int
{
	VSYNC = 0,
	IMMEDIATE = 1,
	MAILBOX = 2,
}

constdef GpuSwapchainComposition : int
{
	SDR = 0,
	SDR_LINEAR = 1,
}

struct Color
{
	char r;
	char g;
	char b;
	char a;
}

struct FColor
{
	float r;
	float g;
	float b;
	float a;
}

struct Surface
{
	uint flags;
	uint format;
	int w;
	int h;
	int pitch;
	void* pixels;
	int refcount;
	void* reserved;
}

struct CommonEvent
{
	uint type;
	uint reserved;
	ulong timestamp;
}

struct WindowEvent
{
	uint type;
	uint reserved;
	ulong timestamp;
	uint window_id;
	int data1;
	int data2;
}

struct KeyboardEvent
{
	uint type;
	uint reserved;
	ulong timestamp;
	uint window_id;
	uint which;
	int scancode;
	uint key;
	ushort mod;
	ushort raw;
	bool down;
	bool repeat;
}

struct TextInputEvent
{
	uint type;
	uint reserved;
	ulong timestamp;
	uint window_id;
	ZString text;
}

union Event
{
	uint type;
	CommonEvent common;
	WindowEvent window;
	KeyboardEvent key;
	TextInputEvent text;
	char[128] padding;
}

struct GpuViewport
{
	float x;
	float y;
	float w;
	float h;
	float min_depth;
	float max_depth;
}

struct GpuTextureTransferInfo
{
	GpuTransferBuffer transfer_buffer;
	uint offset;
	uint pixels_per_row;
	uint rows_per_layer;
}

struct GpuTransferBufferLocation
{
	GpuTransferBuffer transfer_buffer;
	uint offset;
}

struct GpuTextureRegion
{
	GpuTexture texture;
	uint mip_level;
	uint layer;
	uint x;
	uint y;
	uint z;
	uint w;
	uint h;
	uint d;
}

struct GpuBufferRegion
{
	GpuBuffer buffer;
	uint offset;
	uint size;
}

struct GpuSamplerCreateInfo
{
	GpuFilter min_filter;
	GpuFilter mag_filter;
	GpuSamplerMipmapMode mipmap_mode;
	GpuSamplerAddressMode address_mode_u;
	GpuSamplerAddressMode address_mode_v;
	GpuSamplerAddressMode address_mode_w;
	float mip_lod_bias;
	float max_anisotropy;
	int compare_op;
	float min_lod;
	float max_lod;
	bool enable_anisotropy;
	bool enable_compare;
	char padding1;
	char padding2;
	uint props;
}

struct GpuVertexInputState
{
	void* vertex_buffer_descriptions;
	uint num_vertex_buffers;
	void* vertex_attributes;
	uint num_vertex_attributes;
}

struct GpuStencilOpState
{
	int fail_op;
	int pass_op;
	int depth_fail_op;
	int compare_op;
}

struct GpuColorTargetBlendState
{
	int src_color_blendfactor;
	int dst_color_blendfactor;
	int color_blend_op;
	int src_alpha_blendfactor;
	int dst_alpha_blendfactor;
	int alpha_blend_op;
	char color_write_mask;
	bool enable_blend;
	bool enable_color_write_mask;
	char padding1;
	char padding2;
}

struct GpuShaderCreateInfo
{
	usz code_size;
	char* code;
	ZString entrypoint;
	uint format;
	GpuShaderStage stage;
	uint num_samplers;
	uint num_storage_textures;
	uint num_storage_buffers;
	uint num_uniform_buffers;
	uint props;
}

struct GpuTextureCreateInfo
{
	GpuTextureType type;
	GpuTextureFormat format;
	uint usage;
	uint width;
	uint height;
	uint layer_count_or_depth;
	uint num_levels;
	GpuSampleCount sample_count;
	uint props;
}

struct GpuBufferCreateInfo
{
	uint usage;
	uint size;
	uint props;
}

struct GpuTransferBufferCreateInfo
{
	GpuTransferBufferUsage usage;
	uint size;
	uint props;
}

struct GpuRasterizerState
{
	GpuFillMode fill_mode;
	GpuCullMode cull_mode;
	GpuFrontFace front_face;
	float depth_bias_constant_factor;
	float depth_bias_clamp;
	float depth_bias_slope_factor;
	bool enable_depth_bias;
	bool enable_depth_clip;
	char padding1;
	char padding2;
}

struct GpuMultisampleState
{
	GpuSampleCount sample_count;
	uint sample_mask;
	bool enable_mask;
	bool enable_alpha_to_coverage;
	char padding2;
	char padding3;
}

struct GpuDepthStencilState
{
	int compare_op;
	GpuStencilOpState back_stencil_state;
	GpuStencilOpState front_stencil_state;
	char compare_mask;
	char write_mask;
	bool enable_depth_test;
	bool enable_depth_write;
	bool enable_stencil_test;
	char padding1;
	char padding2;
	char padding3;
}

struct GpuColorTargetDescription
{
	GpuTextureFormat format;
	GpuColorTargetBlendState blend_state;
}

struct GpuGraphicsPipelineTargetInfo
{
	GpuColorTargetDescription* color_target_descriptions;
	uint num_color_targets;
	GpuTextureFormat depth_stencil_format;
	bool has_depth_stencil_target;
	char padding1;
	char padding2;
	char padding3;
}

struct GpuGraphicsPipelineCreateInfo
{
	GpuShader vertex_shader;
	GpuShader fragment_shader;
	GpuVertexInputState vertex_input_state;
	GpuPrimitiveType primitive_type;
	GpuRasterizerState rasterizer_state;
	GpuMultisampleState multisample_state;
	GpuDepthStencilState depth_stencil_state;
	GpuGraphicsPipelineTargetInfo target_info;
	uint props;
}

struct GpuColorTargetInfo
{
	GpuTexture texture;
	uint mip_level;
	uint layer_or_depth_plane;
	FColor clear_color;
	GpuLoadOp load_op;
	GpuStoreOp store_op;
	GpuTexture resolve_texture;
	uint resolve_mip_level;
	uint resolve_layer;
	bool cycle;
	bool cycle_resolve_texture;
	char padding1;
	char padding2;
}

struct GpuTextureSamplerBinding
{
	GpuTexture texture;
	GpuSampler sampler;
}

// Core SDL3
extern fn bool init(uint flags) @cname("SDL_Init");
extern fn void quit() @cname("SDL_Quit");
extern fn ZString get_error() @cname("SDL_GetError");
extern fn ulong get_ticks_ns() @cname("SDL_GetTicksNS");
extern fn void delay(uint ms) @cname("SDL_Delay");

// Window & input
extern fn Window create_window(ZString title, int w, int h, ulong flags) @cname("SDL_CreateWindow");
extern fn void destroy_window(Window window) @cname("SDL_DestroyWindow");
extern fn bool set_window_size(Window window, int w, int h) @cname("SDL_SetWindowSize");
extern fn bool get_window_size_in_pixels(Window window, int* w, int* h) @cname("SDL_GetWindowSizeInPixels");
extern fn bool start_text_input(Window window) @cname("SDL_StartTextInput");
extern fn bool stop_text_input(Window window) @cname("SDL_StopTextInput");
extern fn bool poll_event(Event* event) @cname("SDL_PollEvent");
extern fn bool wait_event_timeout(Event* event, int timeout_ms) @cname("SDL_WaitEventTimeout");

// Surface
extern fn Surface* convert_surface(Surface* surface, uint format) @cname("SDL_ConvertSurface");
extern fn void destroy_surface(Surface* surface) @cname("SDL_DestroySurface");

// SDL3 GPU
extern fn GpuDevice create_gpu_device(uint format_flags, bool debug_mode, ZString name) @cname("SDL_CreateGPUDevice");
extern fn void destroy_gpu_device(GpuDevice device) @cname("SDL_DestroyGPUDevice");
extern fn ZString get_gpu_device_driver(GpuDevice device) @cname("SDL_GetGPUDeviceDriver");
extern fn bool claim_window_for_gpu_device(GpuDevice device, Window window) @cname("SDL_ClaimWindowForGPUDevice");
extern fn void release_window_from_gpu_device(GpuDevice device, Window window) @cname("SDL_ReleaseWindowFromGPUDevice");
extern fn bool window_supports_gpu_present_mode(
	GpuDevice device,
	Window window,
	GpuPresentMode mode
) @cname("SDL_WindowSupportsGPUPresentMode");
extern fn bool set_gpu_swapchain_parameters(
	GpuDevice device,
	Window window,
	GpuSwapchainComposition composition,
	GpuPresentMode mode
) @cname("SDL_SetGPUSwapchainParameters");
extern fn bool set_gpu_allowed_frames_in_flight(
	GpuDevice device,
	uint allowed_frames_in_flight
) @cname("SDL_SetGPUAllowedFramesInFlight");
extern fn GpuTextureFormat get_gpu_swapchain_texture_format(
	GpuDevice device,
	Window window
) @cname("SDL_GetGPUSwapchainTextureFormat");

extern fn GpuShader create_gpu_shader(GpuDevice device, GpuShaderCreateInfo* createinfo) @cname("SDL_CreateGPUShader");
extern fn void release_gpu_shader(GpuDevice device, GpuShader shader) @cname("SDL_ReleaseGPUShader");
extern fn GpuGraphicsPipeline create_gpu_graphics_pipeline(
	GpuDevice device,
	GpuGraphicsPipelineCreateInfo* createinfo
) @cname("SDL_CreateGPUGraphicsPipeline");
extern fn void release_gpu_graphics_pipeline(
	GpuDevice device,
	GpuGraphicsPipeline pipeline
) @cname("SDL_ReleaseGPUGraphicsPipeline");
extern fn GpuTexture create_gpu_texture(
	GpuDevice device,
	GpuTextureCreateInfo* createinfo
) @cname("SDL_CreateGPUTexture");
extern fn void release_gpu_texture(GpuDevice device, GpuTexture texture) @cname("SDL_ReleaseGPUTexture");
extern fn GpuSampler create_gpu_sampler(
	GpuDevice device,
	GpuSamplerCreateInfo* createinfo
) @cname("SDL_CreateGPUSampler");
extern fn void release_gpu_sampler(GpuDevice device, GpuSampler sampler) @cname("SDL_ReleaseGPUSampler");
extern fn GpuBuffer create_gpu_buffer(GpuDevice device, GpuBufferCreateInfo* createinfo) @cname("SDL_CreateGPUBuffer");
extern fn void release_gpu_buffer(GpuDevice device, GpuBuffer buffer) @cname("SDL_ReleaseGPUBuffer");
extern fn GpuTransferBuffer create_gpu_transfer_buffer(
	GpuDevice device,
	GpuTransferBufferCreateInfo* createinfo
) @cname("SDL_CreateGPUTransferBuffer");
extern fn void release_gpu_transfer_buffer(
	GpuDevice device,
	GpuTransferBuffer transfer_buffer
) @cname("SDL_ReleaseGPUTransferBuffer");

extern fn void* map_gpu_transfer_buffer(
	GpuDevice device,
	GpuTransferBuffer transfer_buffer,
	bool cycle
) @cname("SDL_MapGPUTransferBuffer");
extern fn void unmap_gpu_transfer_buffer(
	GpuDevice device,
	GpuTransferBuffer transfer_buffer
) @cname("SDL_UnmapGPUTransferBuffer");

extern fn GpuCommandBuffer acquire_gpu_command_buffer(GpuDevice device) @cname("SDL_AcquireGPUCommandBuffer");
extern fn bool submit_gpu_command_buffer(GpuCommandBuffer cmd) @cname("SDL_SubmitGPUCommandBuffer");
extern fn bool cancel_gpu_command_buffer(GpuCommandBuffer cmd) @cname("SDL_CancelGPUCommandBuffer");
extern fn bool wait_for_gpu_idle(GpuDevice device) @cname("SDL_WaitForGPUIdle");
extern fn bool wait_and_acquire_gpu_swapchain_texture(
	GpuCommandBuffer cmd,
	Window window,
	GpuTexture* swapchain_texture,
	uint* width,
	uint* height
) @cname("SDL_WaitAndAcquireGPUSwapchainTexture");

extern fn GpuCopyPass begin_gpu_copy_pass(GpuCommandBuffer cmd) @cname("SDL_BeginGPUCopyPass");
extern fn void upload_to_gpu_buffer(
	GpuCopyPass copy_pass,
	GpuTransferBufferLocation* source,
	GpuBufferRegion* destination,
	bool cycle
) @cname("SDL_UploadToGPUBuffer");
extern fn void upload_to_gpu_texture(
	GpuCopyPass copy_pass,
	GpuTextureTransferInfo* source,
	GpuTextureRegion* destination,
	bool cycle
) @cname("SDL_UploadToGPUTexture");
extern fn void end_gpu_copy_pass(GpuCopyPass copy_pass) @cname("SDL_EndGPUCopyPass");

extern fn GpuRenderPass begin_gpu_render_pass(
	GpuCommandBuffer cmd,
	GpuColorTargetInfo* color_target_infos,
	uint num_color_targets,
	void* depth_stencil_target_info
) @cname("SDL_BeginGPURenderPass");
extern fn void bind_gpu_graphics_pipeline(
	GpuRenderPass pass,
	GpuGraphicsPipeline pipeline
) @cname("SDL_BindGPUGraphicsPipeline");
extern fn void set_gpu_viewport(GpuRenderPass pass, GpuViewport* viewport) @cname("SDL_SetGPUViewport");
extern fn void bind_gpu_vertex_storage_buffers(
	GpuRenderPass pass,
	uint first_slot,
	GpuBuffer* storage_buffers,
	uint num_bindings
) @cname("SDL_BindGPUVertexStorageBuffers");
extern fn void bind_gpu_fragment_samplers(
	GpuRenderPass pass,
	uint first_slot,
	GpuTextureSamplerBinding* bindings,
	uint num_bindings
) @cname("SDL_BindGPUFragmentSamplers");
extern fn void push_gpu_vertex_uniform_data(
	GpuCommandBuffer cmd,
	uint slot_index,
	void* data,
	uint length
) @cname("SDL_PushGPUVertexUniformData");
extern fn void push_gpu_fragment_uniform_data(
	GpuCommandBuffer cmd,
	uint slot_index,
	void* data,
	uint length
) @cname("SDL_PushGPUFragmentUniformData");
extern fn void draw_gpu_primitives(
	GpuRenderPass pass,
	uint num_vertices,
	uint num_instances,
	uint first_vertex,
	uint first_instance
) @cname("SDL_DrawGPUPrimitives");
extern fn void end_gpu_render_pass(GpuRenderPass pass) @cname("SDL_EndGPURenderPass");

// SDL3_ttf
extern fn bool ttf_init() @cname("TTF_Init");
extern fn void ttf_quit() @cname("TTF_Quit");
extern fn TtfFont ttf_open_font(ZString file, float ptsize) @cname("TTF_OpenFont");
extern fn void ttf_close_font(TtfFont font) @cname("TTF_CloseFont");
extern fn void ttf_set_font_style(TtfFont font, uint style) @cname("TTF_SetFontStyle");
extern fn int ttf_get_font_height(TtfFont font) @cname("TTF_GetFontHeight");
extern fn int ttf_get_font_ascent(TtfFont font) @cname("TTF_GetFontAscent");
extern fn int ttf_get_font_lineskip(TtfFont font) @cname("TTF_GetFontLineSkip");
extern fn bool ttf_get_string_size(TtfFont font, ZString text, usz length, int* w, int* h) @cname("TTF_GetStringSize");
extern fn Surface* ttf_render_glyph_blended(TtfFont font, uint ch, Color fg) @cname("TTF_RenderGlyph_Blended");
extern fn Surface* ttf_render_text_blended(
	TtfFont font,
	ZString text,
	usz length,
	Color fg
) @cname("TTF_RenderText_Blended");

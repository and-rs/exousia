// SDL3 GPU renderer for Exousia:
// - Single-draw-call instanced terminal grid pass (renders into an offscreen
//   scene texture using a storage buffer of CellInstance + RGBA8 glyph atlas)
// - Fullscreen post-processing shader pass over the grid texture (supports
//   passthrough, built-in CRT/bloom shader, or any user SPIR-V fragment shader)
module exousia::gpu;
import std::io;
import std::io::file;
import std::collections::list;
import libc;
import exousia::sdl3;

const uint ATLAS_SIZE = 1024;
const usz GLYPH_CACHE_CAP = 2048;           // power of 2
const usz GLYPH_CACHE_MASK = GLYPH_CACHE_CAP - 1;
const uint GLYPH_STAGE_BYTES = 1024 * 1024; // 1 MiB per-frame glyph upload staging
const uint MAX_CELLS = 16384;               // up to e.g. 256x64 cells without realloc

// 96 bytes, 16-byte aligned (std140 == std430) matching src/shaders/grid.vert.
struct CellInstance
{
	float[4] rect; // x, y, w, h (pixels)
	float[4] uv; // u0, v0, u1, v1 (normalized atlas coords)
	float[4] fg_color; // r, g, b, a
	float[4] bg_color; // r, g, b, a
	float[4] glyph_rect; // gx, gy, gw, gh relative to cell origin (pixels)
	float[4] flags; // x = style bits, y = cursor kind, z = cursor alpha, w = 0
}

struct GridUniforms
{
	float[4] resolution; // xy = viewport px, zw = cell size px
	float[4] cursor_color; // rgb = cursor color, a = 1
}

struct PostUniforms
{
	float[4] i_resolution; // xy = viewport px, zw = cell size px
	float[4] i_time; // x = elapsed s, y = delta s, z = frame count, w = 0
	float[4] i_cursor; // xy = cursor px, zw = cursor size px (z=0 if hidden)
	float[4] i_bg_color; // rgb = background color, a = 1
}

struct Metrics
{
	int cell_width;
	int cell_height;
	int padding;
	float font_size;
	int ascent;
}

struct GlyphEntry
{
	bool valid;
	bool has_pixels;
	float u0;
	float v0;
	float u1;
	float v1;
	int w;
	int h;
}

struct CacheSlot
{
	bool occupied;
	ulong hash;
	char variant;
	char text_len;
	char[64] text;
	GlyphEntry entry;
}

struct PendingGlyphUpload
{
	uint offset;
	uint x;
	uint y;
	uint w;
	uint h;
}

struct Renderer
{
	sdl3::Window window;
	sdl3::GpuDevice device;
	sdl3::GpuTextureFormat swapchain_format;

	sdl3::GpuGraphicsPipeline grid_pipeline;
	sdl3::GpuGraphicsPipeline post_pipeline;

	sdl3::GpuTexture atlas_tex;
	sdl3::GpuSampler atlas_sampler;
	sdl3::GpuTexture scene_tex;
	sdl3::GpuSampler scene_sampler;
	uint scene_w;
	uint scene_h;

	sdl3::GpuBuffer cell_buffer;
	sdl3::GpuTransferBuffer cell_transfer;
	sdl3::GpuTransferBuffer glyph_transfer;
	char* glyph_stage;
	uint glyph_stage_used;
	List{PendingGlyphUpload} pending_uploads;

	sdl3::TtfFont[4] fonts; // 0=regular, 1=bold, 2=italic, 3=bold+italic
	Metrics metrics;

	uint atlas_x;
	uint atlas_y;
	uint atlas_shelf_h;
	GlyphEntry[128] ascii_regular;
	GlyphEntry[128] ascii_bold;
	CacheSlot* glyph_cache;

	ulong start_ns;
	ulong last_frame_ns;
	ulong frame_count;
	bool animated_post;
}

fn ulong hash_glyph(char* text, usz len, char variant) @inline
{
	ulong h = 14695981039346656037ul;
	for (usz i = 0; i < len; i++)
	{
		h ^= (ulong)(char)text[i];
		h *= 1099511628211ul;
	}
	h ^= (ulong)variant;
	h *= 1099511628211ul;
	return h;
}

fn sdl3::GpuShader load_spirv_shader(
	sdl3::GpuDevice device,
	String path,
	sdl3::GpuShaderStage stage,
	uint num_samplers,
	uint num_storage_buffers,
	uint num_uniform_buffers
)
{
	char[]? bytes = file::load(mem, path);
	if (catch err = bytes)
	{
		io::eprintfn("exousia: failed to read shader '%s': %s", path, err);
		return (sdl3::GpuShader)null;
	}
	defer free(bytes);

	sdl3::GpuShaderCreateInfo info = {
		.code_size = bytes.len,
		.code = bytes.ptr,
		.entrypoint = "main",
		.format = sdl3::GPU_SHADERFORMAT_SPIRV,
		.stage = stage,
		.num_samplers = num_samplers,
		.num_storage_textures = 0,
		.num_storage_buffers = num_storage_buffers,
		.num_uniform_buffers = num_uniform_buffers,
		.props = 0,
	};
	sdl3::GpuShader shader = sdl3::create_gpu_shader(device, &info);
	if (!shader)
	{
		io::eprintfn("exousia: SDL_CreateGPUShader failed for '%s': %s", path, sdl3::get_error());
	}
	return shader;
}

fn bool Renderer.create_scene_texture(&self, uint w, uint h)
{
	if (w == 0 || h == 0) return false;
	if (self.scene_tex && self.scene_w == w && self.scene_h == h) return true;
	if (self.scene_tex)
	{
		sdl3::release_gpu_texture(self.device, self.scene_tex);
		self.scene_tex = (sdl3::GpuTexture)null;
	}
	sdl3::GpuTextureCreateInfo info = {
		.type = sdl3::GpuTextureType.D2,
		.format = self.swapchain_format,
		.usage = sdl3::GPU_TEXTUREUSAGE_COLOR_TARGET | sdl3::GPU_TEXTUREUSAGE_SAMPLER,
		.width = w,
		.height = h,
		.layer_count_or_depth = 1,
		.num_levels = 1,
		.sample_count = sdl3::GpuSampleCount.COUNT_1,
		.props = 0,
	};
	self.scene_tex = sdl3::create_gpu_texture(self.device, &info);
	if (!self.scene_tex)
	{
		io::eprintfn("exousia: failed to create scene texture (%ux%u): %s", w, h, sdl3::get_error());
		return false;
	}
	self.scene_w = w;
	self.scene_h = h;
	return true;
}

fn bool Renderer.flush_glyph_uploads(&self)
{
	if (self.pending_uploads.size == 0) return true;
	sdl3::GpuCommandBuffer cmd = sdl3::acquire_gpu_command_buffer(self.device);
	if (!cmd) return false;
	self.record_glyph_uploads(cmd);
	return sdl3::submit_gpu_command_buffer(cmd);
}

fn void Renderer.record_glyph_uploads(&self, sdl3::GpuCommandBuffer cmd)
{
	if (self.pending_uploads.size == 0) return;
	void* mapped = sdl3::map_gpu_transfer_buffer(self.device, self.glyph_transfer, true);
	if (!mapped)
	{
		self.pending_uploads.clear();
		self.glyph_stage_used = 0;
		return;
	}
	libc::memcpy(mapped, self.glyph_stage, (usz)self.glyph_stage_used);
	sdl3::unmap_gpu_transfer_buffer(self.device, self.glyph_transfer);

	sdl3::GpuCopyPass copy = sdl3::begin_gpu_copy_pass(cmd);
	for (sz i = 0; i < self.pending_uploads.size; i++)
	{
		PendingGlyphUpload u = self.pending_uploads[i];
		sdl3::GpuTextureTransferInfo src = {
			.transfer_buffer = self.glyph_transfer,
			.offset = u.offset,
			.pixels_per_row = u.w,
			.rows_per_layer = u.h,
		};
		sdl3::GpuTextureRegion dst = {
			.texture = self.atlas_tex,
			.mip_level = 0,
			.layer = 0,
			.x = u.x,
			.y = u.y,
			.z = 0,
			.w = u.w,
			.h = u.h,
			.d = 1,
		};
		sdl3::upload_to_gpu_texture(copy, &src, &dst, false);
	}
	sdl3::end_gpu_copy_pass(copy);
	self.pending_uploads.clear();
	self.glyph_stage_used = 0;
}

fn void Renderer.reset_atlas(&self)
{
	self.atlas_x = 1;
	self.atlas_y = 1;
	self.atlas_shelf_h = 0;
	for (int i = 0; i < 128; i++)
	{
		self.ascii_regular[i] = {};
		self.ascii_bold[i] = {};
	}
	if (self.glyph_cache)
	{
		libc::memset(self.glyph_cache, 0, GLYPH_CACHE_CAP * CacheSlot::size);
	}
}

fn GlyphEntry Renderer.rasterize_and_pack(&self, char* utf8, usz len, char variant)
{
	GlyphEntry empty = { .valid = true, .has_pixels = false };
	if (len == 0) return empty;

	sdl3::TtfFont font = self.fonts[variant & 3];
	sdl3::Color white = { .r = 255, .g = 255, .b = 255, .a = 255 };
	sdl3::Surface* raw = sdl3::ttf_render_text_blended(font, (ZString)utf8, len, white);
	if (!raw) return empty;
	defer sdl3::destroy_surface(raw);

	if (raw.w <= 0 || raw.h <= 0) return empty;

	sdl3::Surface* rgba = sdl3::convert_surface(raw, sdl3::PIXELFORMAT_RGBA32);
	if (!rgba) return empty;
	defer sdl3::destroy_surface(rgba);

	uint gw = (uint)rgba.w;
	uint gh = (uint)rgba.h;
	if (gw > ATLAS_SIZE - 2 || gh > ATLAS_SIZE - 2) return empty;

	if (self.atlas_x + gw + 1 > ATLAS_SIZE)
	{
		self.atlas_x = 1;
		self.atlas_y += self.atlas_shelf_h + 1;
		self.atlas_shelf_h = 0;
	}
	if (self.atlas_y + gh + 1 > ATLAS_SIZE)
	{
		self.flush_glyph_uploads();
		self.reset_atlas();
	}

	uint bytes_needed = gw * gh * 4;
	uint aligned_offset = (self.glyph_stage_used + 15u) & ~15u;
	if (aligned_offset + bytes_needed > GLYPH_STAGE_BYTES)
	{
		self.flush_glyph_uploads();
		aligned_offset = 0;
	}

	char* dst = self.glyph_stage + aligned_offset;
	char* src = (char*)rgba.pixels;
	uint row_bytes = gw * 4;
	for (uint row = 0; row < gh; row++)
	{
		libc::memcpy(dst + (usz)(row * row_bytes), src + (usz)(row * (uint)rgba.pitch), (usz)row_bytes);
	}
	self.glyph_stage_used = aligned_offset + bytes_needed;

	uint ax = self.atlas_x;
	uint ay = self.atlas_y;
	self.atlas_x += gw + 1;
	if (gh > self.atlas_shelf_h) self.atlas_shelf_h = gh;

	self.pending_uploads.push(
		{
			.offset = aligned_offset,
			.x = ax,
			.y = ay,
			.w = gw,
			.h = gh,
		}
	);

	float inv = 1.0f / (float)ATLAS_SIZE;
	return {
		.valid = true,
		.has_pixels = true,
		.u0 = (float)ax * inv,
		.v0 = (float)ay * inv,
		.u1 = (float)(ax + gw) * inv,
		.v1 = (float)(ay + gh) * inv,
		.w = (int)gw,
		.h = (int)gh,
	};
}

fn GlyphEntry Renderer.get_glyph(&self, char* utf8, usz len, char variant)
{
	// Fast path for single-byte printable ASCII (regular or bold).
	if (len == 1 && (variant == 0 || variant == 1))
	{
		char ch = utf8[0];
		if (ch >= 0x20 && ch < 0x7f)
		{
			GlyphEntry* slot = (variant == 0) ? &self.ascii_regular[(int)ch] : &self.ascii_bold[(int)ch];
			if (!slot.valid)
			{
				char[2] tmp = { ch, 0 };
				*slot = self.rasterize_and_pack(&tmp[0], 1, variant);
			}
			return *slot;
		}
	}

	ulong h = hash_glyph(utf8, len, variant);
	usz idx = (usz)(h & GLYPH_CACHE_MASK);
	for (usz probe = 0; probe < 32; probe++)
	{
		CacheSlot* s = &self.glyph_cache[(idx + probe) & GLYPH_CACHE_MASK];
		if (!s.occupied)
		{
			GlyphEntry entry = self.rasterize_and_pack(utf8, len, variant);
			s.occupied = true;
			s.hash = h;
			s.variant = variant;
			s.text_len = (char)len;
			libc::memcpy(&s.text[0], utf8, len);
			s.entry = entry;
			return entry;
		}
		if (s.hash == h && s.variant == variant && (usz)s.text_len == len && libc::memcmp(&s.text[0], utf8, len) == 0)
		{
			return s.entry;
		}
	}

	// Table probe saturated: evict slot at base index.
	CacheSlot* evict = &self.glyph_cache[idx];
	GlyphEntry entry = self.rasterize_and_pack(utf8, len, variant);
	evict.occupied = true;
	evict.hash = h;
	evict.variant = variant;
	evict.text_len = (char)len;
	libc::memcpy(&evict.text[0], utf8, len);
	evict.entry = entry;
	return entry;
}

fn bool Renderer.init(
	&self,
	ZString font_path,
	float font_size,
	int padding,
	ushort cols,
	ushort rows,
	String post_shader_path,
	bool animated_post,
	sdl3::GpuPresentMode requested_present_mode,
	bool has_present_mode_override
)
{
	*self = {};
	self.animated_post = animated_post;
	self.pending_uploads.init(mem, 128);

	if (!sdl3::init(sdl3::INIT_VIDEO))
	{
		io::eprintfn("exousia: SDL_Init failed: %s", sdl3::get_error());
		return false;
	}
	if (!sdl3::ttf_init())
	{
		io::eprintfn("exousia: TTF_Init failed: %s", sdl3::get_error());
		sdl3::quit();
		return false;
	}

	// Open 4 font handles for regular/bold/italic/bold-italic so TTF's internal
	// glyph cache is never invalidated by runtime style switching.
	uint[4] styles = {
		sdl3::TTF_STYLE_NORMAL,
		sdl3::TTF_STYLE_BOLD,
		sdl3::TTF_STYLE_ITALIC,
		sdl3::TTF_STYLE_BOLD | sdl3::TTF_STYLE_ITALIC,
	};
	for (int i = 0; i < 4; i++)
	{
		self.fonts[i] = sdl3::ttf_open_font(font_path, font_size);
		if (!self.fonts[i])
		{
			io::eprintfn("exousia: failed to open font '%s': %s", font_path, sdl3::get_error());
			self.deinit();
			return false;
		}
		if (styles[i] != 0) sdl3::ttf_set_font_style(self.fonts[i], styles[i]);
	}

	int mw = 0;
	int mh = 0;
	sdl3::ttf_get_string_size(self.fonts[0], "M", 1, &mw, &mh);
	int font_h = sdl3::ttf_get_font_lineskip(self.fonts[0]);
	if (font_h < mh) font_h = mh;
	if (mw < 1) mw = 10;
	if (font_h < 1) font_h = 20;

	self.metrics = {
		.cell_width = mw,
		.cell_height = font_h + 2,
		.padding = padding,
		.font_size = font_size,
		.ascent = sdl3::ttf_get_font_ascent(self.fonts[0]),
	};

	int win_w = (int)cols * self.metrics.cell_width + padding * 2;
	int win_h = (int)rows * self.metrics.cell_height + padding * 2;

	self.window = sdl3::create_window("Exousia", win_w, win_h, 0);
	if (!self.window)
	{
		io::eprintfn("exousia: SDL_CreateWindow failed: %s", sdl3::get_error());
		self.deinit();
		return false;
	}
	sdl3::start_text_input(self.window);

	self.device = sdl3::create_gpu_device(sdl3::GPU_SHADERFORMAT_SPIRV, false, null);
	if (!self.device)
	{
		io::eprintfn("exousia: SDL_CreateGPUDevice(SPIRV) failed: %s", sdl3::get_error());
		self.deinit();
		return false;
	}
	if (!sdl3::claim_window_for_gpu_device(self.device, self.window))
	{
		io::eprintfn("exousia: SDL_ClaimWindowForGPUDevice failed: %s", sdl3::get_error());
		self.deinit();
		return false;
	}

	// Pick lowest-latency tear-free present mode by default (MAILBOX > VSYNC).
	sdl3::GpuPresentMode present_mode = sdl3::GpuPresentMode.VSYNC;
	if (has_present_mode_override)
	{
		if (sdl3::window_supports_gpu_present_mode(self.device, self.window, requested_present_mode))
		{
			present_mode = requested_present_mode;
		}
		else
		{
			io::eprintfn("exousia: requested present mode unsupported; falling back to VSYNC");
		}
	}
	else if (sdl3::window_supports_gpu_present_mode(self.device, self.window, sdl3::GpuPresentMode.MAILBOX))
	{
		present_mode = sdl3::GpuPresentMode.MAILBOX;
	}
	sdl3::set_gpu_swapchain_parameters(self.device, self.window, sdl3::GpuSwapchainComposition.SDR, present_mode);
	sdl3::set_gpu_allowed_frames_in_flight(self.device, 1);

	self.swapchain_format = sdl3::get_gpu_swapchain_texture_format(self.device, self.window);

	// Load and build Pass 1 (instanced terminal grid) pipeline.
	sdl3::GpuShader grid_vs = load_spirv_shader(
		self.device,
		"src/shaders/compiled/grid.vert.spv",
		sdl3::GpuShaderStage.VERTEX,
		0,
		1,
		1
	);
	sdl3::GpuShader grid_fs = load_spirv_shader(
		self.device,
		"src/shaders/compiled/grid.frag.spv",
		sdl3::GpuShaderStage.FRAGMENT,
		1,
		0,
		0
	);
	if (!grid_vs || !grid_fs)
	{
		if (grid_vs) sdl3::release_gpu_shader(self.device, grid_vs);
		if (grid_fs) sdl3::release_gpu_shader(self.device, grid_fs);
		self.deinit();
		return false;
	}

	sdl3::GpuColorTargetDescription color_target = {
		.format = self.swapchain_format,
		.blend_state = {},
	};
	sdl3::GpuGraphicsPipelineCreateInfo grid_pipe_info = {
		.vertex_shader = grid_vs,
		.fragment_shader = grid_fs,
		.vertex_input_state = {},
		.primitive_type = sdl3::GpuPrimitiveType.TRIANGLELIST,
		.rasterizer_state = {
			.fill_mode = sdl3::GpuFillMode.FILL,
			.cull_mode = sdl3::GpuCullMode.NONE,
			.front_face = sdl3::GpuFrontFace.COUNTER_CLOCKWISE,
		},
		.multisample_state = { .sample_count = sdl3::GpuSampleCount.COUNT_1 },
		.depth_stencil_state = {},
		.target_info = {
			.color_target_descriptions = &color_target,
			.num_color_targets = 1,
		},
		.props = 0,
	};
	self.grid_pipeline = sdl3::create_gpu_graphics_pipeline(self.device, &grid_pipe_info);
	sdl3::release_gpu_shader(self.device, grid_vs);
	sdl3::release_gpu_shader(self.device, grid_fs);
	if (!self.grid_pipeline)
	{
		io::eprintfn("exousia: failed to create grid graphics pipeline: %s", sdl3::get_error());
		self.deinit();
		return false;
	}

	// Load and build Pass 2 (fullscreen post-processing shader) pipeline.
	sdl3::GpuShader post_vs = load_spirv_shader(
		self.device,
		"src/shaders/compiled/post.vert.spv",
		sdl3::GpuShaderStage.VERTEX,
		0,
		0,
		0
	);
	sdl3::GpuShader post_fs = load_spirv_shader(self.device, post_shader_path, sdl3::GpuShaderStage.FRAGMENT, 1, 0, 1);
	if (!post_vs || !post_fs)
	{
		if (post_vs) sdl3::release_gpu_shader(self.device, post_vs);
		if (post_fs) sdl3::release_gpu_shader(self.device, post_fs);
		self.deinit();
		return false;
	}

	sdl3::GpuGraphicsPipelineCreateInfo post_pipe_info = {
		.vertex_shader = post_vs,
		.fragment_shader = post_fs,
		.vertex_input_state = {},
		.primitive_type = sdl3::GpuPrimitiveType.TRIANGLELIST,
		.rasterizer_state = {
			.fill_mode = sdl3::GpuFillMode.FILL,
			.cull_mode = sdl3::GpuCullMode.NONE,
			.front_face = sdl3::GpuFrontFace.COUNTER_CLOCKWISE,
		},
		.multisample_state = { .sample_count = sdl3::GpuSampleCount.COUNT_1 },
		.depth_stencil_state = {},
		.target_info = {
			.color_target_descriptions = &color_target,
			.num_color_targets = 1,
		},
		.props = 0,
	};
	self.post_pipeline = sdl3::create_gpu_graphics_pipeline(self.device, &post_pipe_info);
	sdl3::release_gpu_shader(self.device, post_vs);
	sdl3::release_gpu_shader(self.device, post_fs);
	if (!self.post_pipeline)
	{
		io::eprintfn("exousia: failed to create post-process pipeline: %s", sdl3::get_error());
		self.deinit();
		return false;
	}

	// Glyph atlas texture + samplers.
	sdl3::GpuTextureCreateInfo atlas_info = {
		.type = sdl3::GpuTextureType.D2,
		.format = sdl3::GpuTextureFormat.R8G8B8A8_UNORM,
		.usage = sdl3::GPU_TEXTUREUSAGE_SAMPLER,
		.width = ATLAS_SIZE,
		.height = ATLAS_SIZE,
		.layer_count_or_depth = 1,
		.num_levels = 1,
		.sample_count = sdl3::GpuSampleCount.COUNT_1,
		.props = 0,
	};
	self.atlas_tex = sdl3::create_gpu_texture(self.device, &atlas_info);

	sdl3::GpuSamplerCreateInfo nearest_sampler = {
		.min_filter = sdl3::GpuFilter.NEAREST,
		.mag_filter = sdl3::GpuFilter.NEAREST,
		.mipmap_mode = sdl3::GpuSamplerMipmapMode.NEAREST,
		.address_mode_u = sdl3::GpuSamplerAddressMode.CLAMP_TO_EDGE,
		.address_mode_v = sdl3::GpuSamplerAddressMode.CLAMP_TO_EDGE,
		.address_mode_w = sdl3::GpuSamplerAddressMode.CLAMP_TO_EDGE,
	};
	self.atlas_sampler = sdl3::create_gpu_sampler(self.device, &nearest_sampler);

	sdl3::GpuSamplerCreateInfo linear_sampler = {
		.min_filter = sdl3::GpuFilter.LINEAR,
		.mag_filter = sdl3::GpuFilter.LINEAR,
		.mipmap_mode = sdl3::GpuSamplerMipmapMode.NEAREST,
		.address_mode_u = sdl3::GpuSamplerAddressMode.CLAMP_TO_EDGE,
		.address_mode_v = sdl3::GpuSamplerAddressMode.CLAMP_TO_EDGE,
		.address_mode_w = sdl3::GpuSamplerAddressMode.CLAMP_TO_EDGE,
	};
	self.scene_sampler = sdl3::create_gpu_sampler(self.device, &linear_sampler);

	// Cell instance GPU storage buffer + transfer buffers.
	uint cell_buf_bytes = MAX_CELLS * (uint)CellInstance::size;
	sdl3::GpuBufferCreateInfo cell_buf_info = {
		.usage = sdl3::GPU_BUFFERUSAGE_GRAPHICS_STORAGE_READ,
		.size = cell_buf_bytes,
		.props = 0,
	};
	self.cell_buffer = sdl3::create_gpu_buffer(self.device, &cell_buf_info);

	sdl3::GpuTransferBufferCreateInfo cell_xfer_info = {
		.usage = sdl3::GpuTransferBufferUsage.UPLOAD,
		.size = cell_buf_bytes,
		.props = 0,
	};
	self.cell_transfer = sdl3::create_gpu_transfer_buffer(self.device, &cell_xfer_info);

	sdl3::GpuTransferBufferCreateInfo glyph_xfer_info = {
		.usage = sdl3::GpuTransferBufferUsage.UPLOAD,
		.size = GLYPH_STAGE_BYTES,
		.props = 0,
	};
	self.glyph_transfer = sdl3::create_gpu_transfer_buffer(self.device, &glyph_xfer_info);

	self.glyph_stage = (char*)libc::malloc((usz)GLYPH_STAGE_BYTES);
	self.glyph_cache = (CacheSlot*)libc::calloc(GLYPH_CACHE_CAP, CacheSlot::size);

	if (!self.atlas_tex || !self.atlas_sampler || !self.scene_sampler || !self.cell_buffer || !self.cell_transfer
		|| !self.glyph_transfer
		|| !self.glyph_stage
		|| !self.glyph_cache)
	{
		io::eprintfn("exousia: failed to allocate SDL3 GPU resources: %s", sdl3::get_error());
		self.deinit();
		return false;
	}

	int px_w = win_w;
	int px_h = win_h;
	sdl3::get_window_size_in_pixels(self.window, &px_w, &px_h);
	if (!self.create_scene_texture((uint)px_w, (uint)px_h))
	{
		self.deinit();
		return false;
	}

	// Pre-warm printable ASCII (regular + bold) in a single startup upload.
	self.reset_atlas();
	for (int ch = 0x20; ch < 0x7f; ch++)
	{
		char[2] tmp = { (char)ch, 0 };
		self.get_glyph(&tmp[0], 1, 0);
		self.get_glyph(&tmp[0], 1, 1);
	}
	self.flush_glyph_uploads();

	self.start_ns = sdl3::get_ticks_ns();
	self.last_frame_ns = self.start_ns;
	return true;
}

fn void Renderer.deinit(&self)
{
	if (self.device)
	{
		sdl3::wait_for_gpu_idle(self.device);
		if (self.glyph_transfer) sdl3::release_gpu_transfer_buffer(self.device, self.glyph_transfer);
		if (self.cell_transfer) sdl3::release_gpu_transfer_buffer(self.device, self.cell_transfer);
		if (self.cell_buffer) sdl3::release_gpu_buffer(self.device, self.cell_buffer);
		if (self.scene_sampler) sdl3::release_gpu_sampler(self.device, self.scene_sampler);
		if (self.scene_tex) sdl3::release_gpu_texture(self.device, self.scene_tex);
		if (self.atlas_sampler) sdl3::release_gpu_sampler(self.device, self.atlas_sampler);
		if (self.atlas_tex) sdl3::release_gpu_texture(self.device, self.atlas_tex);
		if (self.post_pipeline) sdl3::release_gpu_graphics_pipeline(self.device, self.post_pipeline);
		if (self.grid_pipeline) sdl3::release_gpu_graphics_pipeline(self.device, self.grid_pipeline);
		if (self.window) sdl3::release_window_from_gpu_device(self.device, self.window);
		sdl3::destroy_gpu_device(self.device);
	}
	if (self.window)
	{
		sdl3::stop_text_input(self.window);
		sdl3::destroy_window(self.window);
	}
	for (int i = 0; i < 4; i++)
	{
		if (self.fonts[i]) sdl3::ttf_close_font(self.fonts[i]);
	}
	if (self.glyph_stage) libc::free(self.glyph_stage);
	if (self.glyph_cache) libc::free(self.glyph_cache);
	self.pending_uploads.free();
	sdl3::ttf_quit();
	sdl3::quit();
	*self = {};
}

// Submit one two-pass GPU frame:
//   Copy pass:   upload newly rasterized glyphs + cell instance buffer
//   Render pass 1: instanced terminal grid -> offscreen scene_tex
//   Render pass 2: post-processing shader (scene_tex) -> swapchain texture
fn bool Renderer.present_frame(
	&self,
	CellInstance* cells,
	uint cell_count,
	sdl3::FColor clear_bg,
	float[4] cursor_color,
	float[4] cursor_rect
)
{
	sdl3::GpuCommandBuffer cmd = sdl3::acquire_gpu_command_buffer(self.device);
	if (!cmd)
	{
		io::eprintfn("exousia: SDL_AcquireGPUCommandBuffer failed: %s", sdl3::get_error());
		return false;
	}

	sdl3::GpuTexture swapchain = (sdl3::GpuTexture)null;
	uint sw = 0;
	uint sh = 0;
	if (!sdl3::wait_and_acquire_gpu_swapchain_texture(cmd, self.window, &swapchain, &sw, &sh))
	{
		io::eprintfn("exousia: SDL_WaitAndAcquireGPUSwapchainTexture failed: %s", sdl3::get_error());
		sdl3::cancel_gpu_command_buffer(cmd);
		return false;
	}

	// Minimized or occluded window: skip rendering cleanly.
	if (!swapchain || sw == 0 || sh == 0)
	{
		sdl3::submit_gpu_command_buffer(cmd);
		return true;
	}

	if (!self.create_scene_texture(sw, sh))
	{
		sdl3::submit_gpu_command_buffer(cmd);
		return false;
	}

	// Upload any newly rasterized glyphs to the atlas texture.
	self.record_glyph_uploads(cmd);

	// Upload cell instances to the GPU storage buffer.
	uint upload_count = cell_count;
	if (upload_count > MAX_CELLS) upload_count = MAX_CELLS;
	if (upload_count > 0)
	{
		uint bytes = upload_count * (uint)CellInstance::size;
		void* mapped = sdl3::map_gpu_transfer_buffer(self.device, self.cell_transfer, true);
		if (!mapped)
		{
			sdl3::submit_gpu_command_buffer(cmd);
			return false;
		}
		libc::memcpy(mapped, cells, (usz)bytes);
		sdl3::unmap_gpu_transfer_buffer(self.device, self.cell_transfer);

		sdl3::GpuCopyPass copy = sdl3::begin_gpu_copy_pass(cmd);
		sdl3::GpuTransferBufferLocation src = { .transfer_buffer = self.cell_transfer, .offset = 0 };
		sdl3::GpuBufferRegion dst = { .buffer = self.cell_buffer, .offset = 0, .size = bytes };
		sdl3::upload_to_gpu_buffer(copy, &src, &dst, true);
		sdl3::end_gpu_copy_pass(copy);
	}

	sdl3::GpuViewport vp = {
		.x = 0.0f,
		.y = 0.0f,
		.w = (float)sw,
		.h = (float)sh,
		.min_depth = 0.0f,
		.max_depth = 1.0f,
	};

	// Pass 1: Render instanced terminal grid into offscreen scene_tex.
	sdl3::GpuColorTargetInfo grid_target = {
		.texture = self.scene_tex,
		.clear_color = clear_bg,
		.load_op = sdl3::GpuLoadOp.CLEAR,
		.store_op = sdl3::GpuStoreOp.STORE,
		.cycle = true,
	};
	sdl3::GpuRenderPass grid_pass = sdl3::begin_gpu_render_pass(cmd, &grid_target, 1, null);
	if (upload_count > 0)
	{
		sdl3::bind_gpu_graphics_pipeline(grid_pass, self.grid_pipeline);
		sdl3::set_gpu_viewport(grid_pass, &vp);

		GridUniforms guniforms = {
			.resolution = { (float)sw, (float)sh, (float)self.metrics.cell_width, (float)self.metrics.cell_height },
			.cursor_color = cursor_color,
		};
		sdl3::push_gpu_vertex_uniform_data(cmd, 0, &guniforms, (uint)GridUniforms::size);

		sdl3::GpuBuffer storage = self.cell_buffer;
		sdl3::bind_gpu_vertex_storage_buffers(grid_pass, 0, &storage, 1);

		sdl3::GpuTextureSamplerBinding atlas_bind = {
			.texture = self.atlas_tex,
			.sampler = self.atlas_sampler,
		};
		sdl3::bind_gpu_fragment_samplers(grid_pass, 0, &atlas_bind, 1);
		sdl3::draw_gpu_primitives(grid_pass, 6, upload_count, 0, 0);
	}
	sdl3::end_gpu_render_pass(grid_pass);

	// Pass 2: Fullscreen post-processing shader over scene_tex -> swapchain.
	ulong now_ns = sdl3::get_ticks_ns();
	float elapsed_s = (float)((double)(now_ns - self.start_ns) * 1e-9);
	float delta_s = (float)((double)(now_ns - self.last_frame_ns) * 1e-9);
	self.last_frame_ns = now_ns;
	self.frame_count++;

	sdl3::GpuColorTargetInfo post_target = {
		.texture = swapchain,
		.clear_color = clear_bg,
		.load_op = sdl3::GpuLoadOp.DONT_CARE,
		.store_op = sdl3::GpuStoreOp.STORE,
		.cycle = false,
	};
	sdl3::GpuRenderPass post_pass = sdl3::begin_gpu_render_pass(cmd, &post_target, 1, null);
	sdl3::bind_gpu_graphics_pipeline(post_pass, self.post_pipeline);
	sdl3::set_gpu_viewport(post_pass, &vp);

	PostUniforms puniforms = {
		.i_resolution = { (float)sw, (float)sh, (float)self.metrics.cell_width, (float)self.metrics.cell_height },
		.i_time = { elapsed_s, delta_s, (float)self.frame_count, 0.0f },
		.i_cursor = cursor_rect,
		.i_bg_color = { clear_bg.r, clear_bg.g, clear_bg.b, clear_bg.a },
	};
	sdl3::push_gpu_fragment_uniform_data(cmd, 0, &puniforms, (uint)PostUniforms::size);

	sdl3::GpuTextureSamplerBinding scene_bind = {
		.texture = self.scene_tex,
		.sampler = self.scene_sampler,
	};
	sdl3::bind_gpu_fragment_samplers(post_pass, 0, &scene_bind, 1);
	sdl3::draw_gpu_primitives(post_pass, 3, 1, 0, 0);
	sdl3::end_gpu_render_pass(post_pass);

	return sdl3::submit_gpu_command_buffer(cmd);
}

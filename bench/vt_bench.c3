// Headless libghostty-vt throughput microbenchmark:
// 1. Feeds the exact 8,388,705-byte colored log (build/bench-log.txt) directly
//    into libghostty::terminal_vt_write + render_state_update to measure the
//    pure VT-engine upper bound without PTY or GPU overhead.
// 2. Runs vtebench-style synthetic workloads (dense_cells, scrolling, unicode).
module exousia::vt_bench;
import std::io;
import std::io::file;
import std::collections::list;
import libc;
import exousia::libghostty;
import exousia::sdl3;

fn double run_vt_payload(
	ushort cols,
	ushort rows,
	char* data,
	usz len,
	int warmup,
	int runs,
	double* out_min,
	double* out_max
)
{
	libghostty::Terminal term;
	libghostty::RenderState state;
	libghostty::terminal_new(null, &term, cols, rows);
	libghostty::render_state_new(null, &state);
	defer libghostty::render_state_free(state);
	defer libghostty::terminal_free(term);

	for (int i = 0; i < warmup; i++)
	{
		libghostty::terminal_vt_write(term, data, len);
		libghostty::render_state_update(state, term);
		libghostty::render_state_clean(state);
	}

	double total_ms = 0.0;
	double min_ms = 1e9;
	double max_ms = 0.0;
	for (int i = 0; i < runs; i++)
	{
		ulong t0 = sdl3::get_ticks_ns();
		libghostty::terminal_vt_write(term, data, len);
		libghostty::render_state_update(state, term);
		libghostty::render_state_clean(state);
		double ms = (double)(sdl3::get_ticks_ns() - t0) * 1e-6;
		total_ms += ms;
		if (ms < min_ms) min_ms = ms;
		if (ms > max_ms) max_ms = ms;
	}
	*out_min = min_ms;
	*out_max = max_ms;
	return total_ms / (double)runs;
}

fn int main(String[] args)
{
	String log_path = (args.len > 1) ? args[1] : "build/bench-log.txt";
	char[]? log_bytes = file::load(mem, log_path);
	if (catch err = log_bytes)
	{
		io::eprintfn("vt_bench: failed to load '%s': %s", log_path, err);
		return 1;
	}
	defer free(log_bytes);

	double min_ms = 0;
	double max_ms = 0;

	double mean_80 = run_vt_payload(80, 24, log_bytes.ptr, log_bytes.len, 2, 10, &min_ms, &max_ms);
	double speed_80 = ((double)log_bytes.len / 1_000_000.0) / (mean_80 / 1000.0);
	io::printfn(
		"headless_log_80x24: bytes=%d mean_ms=%.2f min_ms=%.2f max_ms=%.2f speed=%.1f MB/s",
		(int)log_bytes.len,
		mean_80,
		min_ms,
		max_ms,
		speed_80
	);

	double mean_191 = run_vt_payload(191, 48, log_bytes.ptr, log_bytes.len, 2, 10, &min_ms, &max_ms);
	double speed_191 = ((double)log_bytes.len / 1_000_000.0) / (mean_191 / 1000.0);
	io::printfn(
		"headless_log_191x48: bytes=%d mean_ms=%.2f min_ms=%.2f max_ms=%.2f speed=%.1f MB/s",
		(int)log_bytes.len,
		mean_191,
		min_ms,
		max_ms,
		speed_191
	);

	// Synthetic vtebench-style payloads (~2 MB each).
	List{char} dense;
	dense.init(mem, 2_200_000);
	defer dense.free();
	String dense_chunk = "\x1b[H\x1b[38;2;240;180;80;48;2;24;28;36mABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcdefghijklmnopqrstuvwxyz!@#$%^&*()_+-=[]{}\r\n";
	while (dense.size < 2_000_000) dense.push_all(dense_chunk);
	double dense_ms = run_vt_payload(80, 24, dense.entries, (usz)dense.size, 2, 10, &min_ms, &max_ms);
	io::printfn(
		"headless_dense_cells: bytes=%d mean_ms=%.2f speed=%.1f MB/s",
		(int)dense.size,
		dense_ms,
		((double)dense.size / 1_000_000.0) / (dense_ms / 1000.0)
	);

	List{char} scroll;
	scroll.init(mem, 2_200_000);
	defer scroll.free();
	String scroll_chunk = "2026-12-20 INFO scrolling benchmark line 0123456789 abcdefghijklmnopqrstuvwxyz\r\n";
	while (scroll.size < 2_000_000) scroll.push_all(scroll_chunk);
	double scroll_ms = run_vt_payload(80, 24, scroll.entries, (usz)scroll.size, 2, 10, &min_ms, &max_ms);
	io::printfn(
		"headless_scrolling: bytes=%d mean_ms=%.2f speed=%.1f MB/s",
		(int)scroll.size,
		scroll_ms,
		((double)scroll.size / 1_000_000.0) / (scroll_ms / 1000.0)
	);

	List{char} uni;
	uni.init(mem, 2_200_000);
	defer uni.free();
	String uni_chunk = "東京サーバー 处理请求 서울노드 🚀 👍🏽 👨‍👩‍👧‍👦 a\xCC\x81e\xCC\x82\xCC\xA3\r\n";
	while (uni.size < 2_000_000) uni.push_all(uni_chunk);
	double uni_ms = run_vt_payload(80, 24, uni.entries, (usz)uni.size, 2, 10, &min_ms, &max_ms);
	io::printfn(
		"headless_unicode: bytes=%d mean_ms=%.2f speed=%.1f MB/s",
		(int)uni.size,
		uni_ms,
		((double)uni.size / 1_000_000.0) / (uni_ms / 1000.0)
	);

	return 0;
}

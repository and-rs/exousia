// Pure C3 benchmark utility replacing the previous Python scripts.
// Subcommands:
//   bench_tool generate [out_path]
//     Generates the deterministic 8,388,705-byte colored log workload.
//   bench_tool throughput
//     Runs inside a terminal PTY to time bench/sync_cat.sh (cat + ESC[6n] DSR)
//     and writes JSON summary stats to $EXOUSIA_BENCH_OUT.
module exousia::bench_tool;
import std::io;
import std::io::file;
import std::math;
import std::os::posix;
import libc;
import exousia::sdl3;

const usz TARGET_BYTES = 8_388_705;

extern fn Pid_t fork();
extern fn CInt execvp(ZString file, ZString* argv);
extern fn CInt usleep(uint usec);

fn int run_generate(String out_path)
{
	String[4] lvl_tags = {
		"\x1b[32mINFO \x1b[0m",
		"\x1b[33mWARN \x1b[0m",
		"\x1b[1;31mERROR\x1b[0m",
		"\x1b[36mDEBUG\x1b[0m",
	};
	String[4] lvl_msgs = {
		"request completed",
		"slow upstream response",
		"retry budget exceeded",
		"cache lookup hit",
	};
	String[4] samples = {
		"处理请求 東京サーバー 서울노드",
		"deploy 👍🏽 🚀 🇯🇵 👨‍👩‍👧‍👦 ok",
		"a\u0301e\u0302\u0323o\u0308\u0304\u0327 שָׁלוֹם مَرْحَبًا",
		"\x1b[3;38;2;255;160;64;48;5;236mstyled\x1b[0m \x1b[9mdeprecated\x1b[0m \x1b[4:3;58;2;255;80;80mcurly\x1b[0m \x1b[4:4;58;5;39mdotted\x1b[0m",
	};

	char* buf = (char*)libc::malloc(TARGET_BYTES);
	if (!buf)
	{
		io::eprintfn("bench_tool: out of memory allocating %d bytes", (int)TARGET_BYTES);
		return 1;
	}
	defer libc::free(buf);

	usz total = 0;
	int i = 0;
	char[1024] line_buf;

	while (total < TARGET_BYTES)
	{
		int li = i % 4;
		int worker_color = 33 + (i % 190);
		int shard = i % 16;
		int req = i % 10000;
		int hh = (i / 3600) % 60;
		int mm = (i / 60) % 60;
		int ms = i % 1000;

		String line = (String)io::bprintf(
			&line_buf,
			"\x1b[2m2026-11-09T12:%02d:%02d.%03dZ\x1b[0m\t"
				"%s\t"
				"\x1b[38;5;%dm[worker-%02d]\x1b[0m\t"
				"\x1b[35mid=\x1b[1;37m%06d\x1b[0m\t"
				"\x1b[36mpath=\x1b[0m\x1b]8;;file:///var/log/exousia/shard-%d/req-%d.log\x1b\\"
				"\x1b[38;2;120;190;255m/var/log/exousia/shard-%d/req-%d.log\x1b[0m\x1b]8;;\x1b\\\t"
				"%s: %s\n",
			hh,
			mm,
			ms,
			lvl_tags[li],
			worker_color,
			shard,
			i,
			shard,
			req,
			shard,
			req,
			lvl_msgs[li],
			samples[li]
		)!!;

		if (total + line.len > TARGET_BYTES)
		{
			usz rem = TARGET_BYTES - total;
			if (rem > 1) libc::memset(buf + total, 'x', rem - 1);
			buf[TARGET_BYTES - 1] = '\n';
			total = TARGET_BYTES;
			break;
		}
		libc::memcpy(buf + total, line.ptr, line.len);
		total += line.len;
		i++;
	}

	if (catch err = file::save(out_path, buf[:total]))
	{
		io::eprintfn("bench_tool: failed to write '%s': %s", out_path, err);
		return 1;
	}
	io::printfn("generated %s: %d bytes, %d lines", out_path, (int)total, i);
	return 0;
}

fn int parse_env_int(ZString name, int fallback)
{
	ZString val = libc::getenv(name);
	if (!val || val[0] == 0) return fallback;
	int v = 0;
	for (usz i = 0; val[i] != 0; i++)
	{
		char c = val[i];
		if (c < '0' || c > '9') return fallback;
		v = v * 10 + (int)(c - '0');
	}
	return v;
}

fn bool run_sync_cat(ZString sync_cat_path, ZString log_path)
{
	Pid_t pid = fork();
	if (pid < 0) return false;
	if (pid == 0)
	{
		ZString[4] argv = { "bash", sync_cat_path, log_path, null };
		execvp("bash", &argv[0]);
		libc::_exit(127);
	}
	CInt status = 0;
	Pid_t r;
	do
	{
		r = posix::waitpid(pid, &status, 0);
	} while (r < 0 && libc::errno() == Errno.EINTR);
	return r == pid && status == 0;
}

fn int run_throughput()
{
	ZString log_env = libc::getenv("EXOUSIA_BENCH_LOG");
	ZString out_env = libc::getenv("EXOUSIA_BENCH_OUT");
	ZString log_path = (log_env && log_env[0] != 0) ? log_env : "build/bench-log.txt";
	String out_path = (out_env && out_env[0] != 0) ? out_env.str_view() : "build/bench-throughput.json";
	int warmup = parse_env_int("EXOUSIA_BENCH_WARMUP", 2);
	int runs = parse_env_int("EXOUSIA_BENCH_RUNS", 10);
	if (runs < 1) runs = 1;
	if (runs > 1000) runs = 1000;

	long? size_opt = file::get_size(log_path.str_view());
	if (catch err = size_opt)
	{
		io::eprintfn("bench_tool: cannot stat '%s': %s", log_path, err);
		return 1;
	}
	usz size_bytes = (usz)size_opt;

	// Allow initial window setup, then reset & clear screen.
	usleep(500_000);
	String reset = "\x1b[m\x1b[?1l\x1b[r\x1b[H\x1b[2J";
	libc::write(1, reset.ptr, reset.len);

	ZString sync_cat = "tools/bench/sync_cat.sh";
	for (int i = 0; i < warmup; i++)
	{
		if (!run_sync_cat(sync_cat, log_path)) return 1;
	}

	double* times = (double*)libc::calloc((usz)runs, double::size);
	double* sorted = (double*)libc::calloc((usz)runs, double::size);
	if (!times || !sorted) return 1;
	defer libc::free(times);
	defer libc::free(sorted);

	for (int i = 0; i < runs; i++)
	{
		ulong t0 = sdl3::get_ticks_ns();
		if (!run_sync_cat(sync_cat, log_path)) return 1;
		ulong t1 = sdl3::get_ticks_ns();
		times[i] = (double)(t1 - t0) * 1e-9;
		sorted[i] = times[i];
	}

	// Sort copy for median/min/max.
	for (int i = 1; i < runs; i++)
	{
		double key = sorted[i];
		int j = i;
		while (j > 0 && sorted[j - 1] > key)
		{
			sorted[j] = sorted[j - 1];
			j--;
		}
		sorted[j] = key;
	}

	double sum = 0.0;
	for (int i = 0; i < runs; i++) sum += times[i];
	double mean_s = sum / (double)runs;
	double var_sum = 0.0;
	for (int i = 0; i < runs; i++)
	{
		double d = times[i] - mean_s;
		var_sum += d * d;
	}
	double stdev_s = (runs > 1) ? math::sqrt(var_sum / (double)(runs - 1)) : 0.0;
	double median_s = (runs % 2 == 1) ? sorted[runs / 2] : 0.5 * (sorted[runs / 2 - 1] + sorted[runs / 2]);
	double min_s = sorted[0];
	double max_s = sorted[runs - 1];
	double mb_per_s = ((double)size_bytes / 1_000_000.0) / mean_s;

	DString json;
	json.init(mem, 1024);
	defer json.free();
	json.appendf(
		"{\n\t\"bytes\": %d,\n\t\"warmup\": %d,\n\t\"runs\": %d,\n\t\"times_s\": [\n",
		(int)size_bytes,
		warmup,
		runs
	);
	for (int i = 0; i < runs; i++)
	{
		json.appendf("\t\t%.9f%s\n", times[i], (i + 1 < runs) ? "," : "");
	}
	json.appendf(
		"\t],\n\t\"mean_ms\": %.3f,\n\t\"stdev_ms\": %.3f,\n\t\"median_ms\": %.3f,\n\t\"min_ms\": %.3f,\n\t\"max_ms\": %.3f,\n\t\"mb_per_s\": %.3f\n}\n",
		mean_s * 1000.0,
		stdev_s * 1000.0,
		median_s * 1000.0,
		min_s * 1000.0,
		max_s * 1000.0,
		mb_per_s
	);

	if (catch err = file::save(out_path, json.str_view()))
	{
		io::eprintfn("bench_tool: failed to write '%s': %s", out_path, err);
		return 1;
	}
	return 0;
}

fn int main(String[] args)
{
	if (args.len < 2)
	{
		io::eprintfn("usage: bench_tool <generate [out_path] | throughput>");
		return 1;
	}
	if (args[1] == "generate")
	{
		String out_path = (args.len > 2) ? args[2] : "build/bench-log.txt";
		return run_generate(out_path);
	}
	if (args[1] == "throughput")
	{
		return run_throughput();
	}
	io::eprintfn("bench_tool: unknown subcommand '%s'", args[1]);
	return 1;
}

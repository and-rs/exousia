// Linux PTY session: one shell on a nonblocking master fd, plus an outbound
// byte queue that preserves partial writes and VT replies under backpressure.
module exousia::pty;
import std::io;
import libc;
import std::os::posix;
import std::collections::list;
import exousia::libghostty;

struct WinSize
{
	ushort ws_row;
	ushort ws_col;
	ushort ws_xpixel;
	ushort ws_ypixel;
}

extern fn CInt forkpty(CInt* amaster, char* name, void* termp, void* winp);
extern fn CInt execl(ZString path, ZString arg, ...);
extern fn CInt usleep(uint usec);

// Linux x86_64 values from fcntl.h.
const CInt F_GETFL    = 3;
const CInt F_SETFL    = 4;
const CInt O_NONBLOCK = 0x800;

const CInt READS_PER_FRAME = 32;

struct Pty
{
	CInt master;
	Pid_t child;
	bool reaped;
	CInt status;
	bool eof;
	List{char} pending;
	sz pending_offset;
}

// Start one shell in a new session/controlling terminal. This must run before
// Raylib initializes graphics threads. Only the direct child PID is ever
// signalled by Exousia.
fn bool Pty.spawn(&self, ushort cols, ushort rows)
{
	self.master = -1;
	self.child = -1;
	self.reaped = false;
	self.status = 0;
	self.eof = false;
	self.pending_offset = 0;
	self.pending.init(mem, 256);
	WinSize ws  =  { .ws_row = rows, .ws_col = cols };
	CInt master = -1;
	Pid_t pid   =  forkpty(&master, null, null, &ws);
	if (pid < 0)
	{
		io::eprintfn("exousia: forkpty failed: %s", libc::strerror((CInt)libc::errno()));
		return false;
	}
	if (pid == 0)
	{
		// Child: no C3 allocations, no GUI work after this point.
		ZString shell = libc::getenv("SHELL");
		if (!shell || shell[0] == 0) shell = "/bin/sh";
		libc::setenv("TERM", "xterm-256color", 1);
		ZString slash = (ZString)libc::strrchr(shell, '/');
		ZString argv0 = slash ? slash + 1 : shell;
		execl(shell, argv0, (ZString)null);
		libc::_exit(127);
	}

	self.master = master;
	self.child = pid;
	CInt flags = libc::fcntl(master, F_GETFL);
	if (flags < 0 || libc::fcntl(master, F_SETFL, flags | O_NONBLOCK) < 0)
	{
		io::eprintfn("exousia: cannot make PTY nonblocking: %s", libc::strerror((CInt)libc::errno()));
		return false;
	}
	return true;
}

// Queue bytes without touching the VT library or blocking. The queue is
// drained by flush() from the main loop, including replies from callbacks.
fn void Pty.queue(&self, char* data, usz len)
{
	if (!data || len == 0) return;
	self.pending.push_all(data[:len]);
}

// Flush as much of the outbound queue as the PTY accepts right now.
fn void Pty.flush(&self)
{
	if (self.master < 0) return;
	while (self.pending_offset < self.pending.size)
	{
		sz n = libc::write(self.master, &self.pending.entries[self.pending_offset], (usz)(self.pending.size - self.pending_offset));
		if (n > 0)
		{
			self.pending_offset += n;
			continue;
		}
		if (n < 0)
		{
			Errno err = libc::errno();
			if (err == Errno.EINTR) continue;
			if (err == Errno.EAGAIN || err == Errno.EWOULDBLOCK) return;
			io::eprintfn("exousia: PTY write failed: %s", libc::strerror((CInt)err));
		}
		// The PTY is gone or write failed; discard the undeliverable tail and
		// report the failure above rather than spinning on it.
		self.pending.clear();
		self.pending_offset = 0;
		return;
	}
	self.pending.clear();
	self.pending_offset = 0;
}

fn void Pty.send(&self, char* data, usz len)
{
	self.queue(data, len);
	self.flush();
}

enum ReadStatus : int
{
	OK,
	EOF,
	ERROR,
}

// Drain a bounded amount of PTY output so a noisy child cannot starve input or
// rendering. More data remains readable on the next frame.
fn ReadStatus Pty.drain(&self, libghostty::Terminal terminal)
{
	char[4096] buf;
	for (int i = 0; i < READS_PER_FRAME; i++)
	{
		sz n = libc::read(self.master, &buf[0], buf.len);
		if (n > 0)
		{
			libghostty::terminal_vt_write(terminal, &buf[0], (usz)n);
			continue;
		}
		if (n == 0) return ReadStatus.EOF;
		Errno err = libc::errno();
		if (err == Errno.EINTR) continue;
		if (err == Errno.EAGAIN || err == Errno.EWOULDBLOCK) return ReadStatus.OK;
		// Linux returns EIO when the last slave fd closes, often instead of 0.
		if (err == Errno.EIO) return ReadStatus.EOF;
		io::eprintfn("exousia: PTY read failed: %s", libc::strerror((CInt)err));
		return ReadStatus.ERROR;
	}
	return ReadStatus.OK;
}

// Reap a child that has already exited without blocking the frame loop.
fn bool Pty.reap_nonblocking(&self)
{
	if (self.child <= 0 || self.reaped) return self.reaped;
	CInt st;
	Pid_t r;
	do
	{
		r = posix::waitpid(self.child, &st, posix::WNOHANG);
	} while (r < 0 && libc::errno() == Errno.EINTR);
	if (r == self.child)
	{
		self.reaped = true;
		self.status = st;
		return true;
	}
	if (r < 0 && libc::errno() == Errno.ECHILD)
	{
		self.reaped = true;
		self.child = -1;
		return true;
	}
	return false;
}

// Close the PTY and reap only our direct child. Closing the master hangs up
// the terminal's foreground job; if the shell outlives that, escalate once
// after a bounded wait and then reap.
fn void Pty.close(&self)
{
	self.eof = true;
	if (self.master >= 0)
	{
		libc::close(self.master);
		self.master = -1;
	}
	if (self.child > 0 && !self.reaped)
	{
		if (!self.reap_nonblocking())
		{
			posix::kill(self.child, libc::SIGHUP);
			for (int i = 0; i < 50; i++)
			{
				if (self.reap_nonblocking()) break;
				usleep(10000);
			}
		}
		if (!self.reaped)
		{
			posix::kill(self.child, libc::SIGKILL);
			CInt st;
			Pid_t r;
			do
			{
				r = posix::waitpid(self.child, &st, 0);
			} while (r < 0 && libc::errno() == Errno.EINTR);
			if (r == self.child)
			{
				self.reaped = true;
				self.status = st;
			}
		}
	}
	self.pending.free();
}

#!/usr/bin/env python3
"""Re-runnable nvim benchmark: startup, find files, grep.

Every number is from a real nvim TUI in a private tmux session (200x50),
so it includes drawing. Medians are reported with [min-max].

  startup  `nvim --startuptime` until NVIM STARTED, for no file, a .cpp
           and a .py; "cold" clears nvim's luac cache first (not the OS cache)
  ff       <leader>ff, type the query, until the target row is listed,
           then Enter until the file is open
  grep     <leader>fg, type the query, until results are listed and the
           counter reaches the expected hit count

Run it against a scratch HOME so your live config and plugins stay as they are:

  scripts/bench.py --home ~/.dotfiles-test --dir ~/src/big-repo \\
      --cpp src/main.cpp --py tools/run.py \\
      --ff-query hkysyserver --ff-target hkysy_server.py \\
      --grep-query MaxCxt --grep-hits 25

Defaults (--dir, files, queries) are the ones used for the numbers in BUILD.md.
Needs tmux and python3; nothing else.
"""
import argparse
import os
import re
import shlex
import statistics
import subprocess
import sys
import tempfile
import time

S = "nvbench"


def tm(*a):
    return subprocess.run(["tmux", "-L", S, "-f", "/dev/null", *a], capture_output=True, text=True).stdout


def screen():
    return tm("capture-pane", "-p", "-t", S)


def wait(pred, timeout=60):
    t0 = time.perf_counter()
    while time.perf_counter() - t0 < timeout:
        s = screen()
        if pred(s):
            return s
        time.sleep(0.002)
    raise TimeoutError("timed out; screen was:\n" + screen())


def keys(text, lit=True):
    tm("send-keys", "-t", S, *(["-l"] if lit else []), text)


def env_prefix(a):
    env = f"HOME={shlex.quote(a.home)}"
    if a.appname:
        env += f" NVIM_APPNAME={shlex.quote(a.appname)}"
    return env


def spawn(a, cmd):
    tm("kill-session", "-t", S)
    subprocess.run(["tmux", "-L", S, "-f", "/dev/null", "new-session", "-d", "-s", S, "-x", "200", "-y", "50",
                    "-c", a.dir, f"{env_prefix(a)} {cmd}"], check=True)


def med(xs):
    return f"{statistics.median(xs):.1f}[{min(xs):.0f}-{max(xs):.0f}]" if xs else "-"


# ---------------------------------------------------------------- startup
def startup(a, label, file):
    data_name = a.appname or "nvim"
    luac = os.path.join(a.home, ".cache", data_name, "luac")
    out = {}
    with tempfile.TemporaryDirectory() as d:
        for mode in ("cold", "warm"):
            xs = []
            for i in range(a.runs):
                if mode == "cold":
                    subprocess.run(["rm", "-rf", luac])
                log = os.path.join(d, f"{mode}{i}.log")
                quit_ = "autocmd VimEnter * ++once lua vim.defer_fn(function() vim.cmd([[qa!]]) end, 50)"
                spawn(a, f"nvim --startuptime {log} {shlex.quote(file) if file else ''} -c {shlex.quote(quit_)}")
                t0 = time.perf_counter()
                while subprocess.run(["tmux", "-L", S, "-f", "/dev/null", "has-session", "-t", S],
                                     capture_output=True).returncode == 0:
                    if time.perf_counter() - t0 > 30:
                        raise TimeoutError("nvim did not exit; screen was:\n" + screen())
                    time.sleep(0.02)
                with open(log) as f:
                    v = [float(l.split()[0]) for l in f if "NVIM STARTED" in l]
                xs.append(v[-1])
            out[mode] = xs
    print(f"startup {label:6s} cold={med(out['cold'])} warm={med(out['warm'])} ms (n={a.runs})", flush=True)


# ---------------------------------------------------------------- pickers
def ready(s):
    return "╭" in s or "┌" in s


def open_nvim(a, file):
    spawn(a, f"nvim {shlex.quote(file)}")
    wait(lambda s: " 1:1 " in s or "1,1" in s, 30)
    time.sleep(1.5)  # let VeryLazy / BufRead work settle, as a person would


def picker(a, kind):
    gap = 0.15  # a human pause between opening the picker and typing
    if kind == "ff":
        open_key, q = " ff", a.ff_query
        listed = lambda s: any(a.ff_target in l and "│" in l and q not in l for l in s.splitlines())
        done = lambda s: a.ff_target in s.splitlines()[-2] and not ready(s)
    else:
        open_key, q = " fg", a.grep_query
        listed = lambda s: sum(q in l for l in s.splitlines()) >= 2
        pat = re.compile(rf"(?<!\d){a.grep_hits} ?/ ?{a.grep_hits}(?!\d)")
        done = lambda s: pat.search(s)
    res = {"ready": [], "listed": [], "done": []}
    for i in range(a.runs + 1):  # run 0 warms the OS cache and is discarded
        open_nvim(a, a.start_file)
        t0 = time.perf_counter()
        ms = lambda: (time.perf_counter() - t0) * 1000
        keys(open_key)
        wait(ready)
        r_ready = ms()
        time.sleep(gap)
        keys(q)
        wait(listed)
        r_listed = ms() - gap * 1000
        if kind == "ff":
            keys("Enter", lit=False)
        wait(done)
        r_done = ms() - gap * 1000
        if i:
            res["ready"].append(r_ready)
            res["listed"].append(r_listed)
            res["done"].append(r_done)
    tm("kill-session", "-t", S)
    last = "opened" if kind == "ff" else "all-hits"
    print(f"{kind:7s} ready={med(res['ready'])} listed={med(res['listed'])} "
          f"{last}={med(res['done'])} ms (n={a.runs})", flush=True)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--home", default=os.path.expanduser("~/.dotfiles-test"), help="HOME for nvim (default: %(default)s)")
    p.add_argument("--appname", default="", help="NVIM_APPNAME, to bench a second config side by side")
    p.add_argument("--dir", default=os.path.expanduser("~/diag/diag_tng"), help="project to run in (default: %(default)s)")
    p.add_argument("--runs", type=int, default=10)
    p.add_argument("--cpp", default="app/check_deps/test/unit/software/check_asset_deps_test.cpp", help=".cpp file, relative to --dir")
    p.add_argument("--py", default="device/support/pmm/agm_ai_agent.py", help=".py file, relative to --dir")
    p.add_argument("--start-file", default="README.rst", help="file open when a picker is used")
    p.add_argument("--ff-query", default="hkysyserver")
    p.add_argument("--ff-target", default="hkysy_server.py")
    p.add_argument("--grep-query", default="MaxCxt")
    p.add_argument("--grep-hits", type=int, default=25)
    p.add_argument("only", nargs="*", help="what to run (default: all)")
    a = p.parse_args()
    a.home, a.dir = os.path.abspath(a.home), os.path.abspath(a.dir)
    if subprocess.run(["tmux", "-V"], capture_output=True).returncode:
        sys.exit("bench.py needs tmux")
    # private tmux server (-L): never touches your running tmux sessions
    subprocess.run(["tmux", "-L", S, "-f", "/dev/null", "kill-server"], capture_output=True)
    which = a.only or ["startup", "ff", "grep"]
    print(f"# HOME={a.home} NVIM_APPNAME={a.appname or '-'} dir={a.dir}", flush=True)
    if "startup" in which:
        startup(a, "empty", "")
        startup(a, "cpp", a.cpp)
        startup(a, "py", a.py)
    if "ff" in which:
        picker(a, "ff")
    if "grep" in which:
        picker(a, "grep")
    subprocess.run(["tmux", "-L", S, "-f", "/dev/null", "kill-server"], capture_output=True)


if __name__ == "__main__":
    main()

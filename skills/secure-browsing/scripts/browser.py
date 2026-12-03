"""Keep one hardened Playwright Firefox open and run Python in it, one call at a time.

`start` runs a small server that owns the browser, so it stays open between separate shell calls;
`exec` sends it Python, which runs with `page` (the current tab) and `ctx` (the browser context)
already defined. Logins stay in the profile from setup_profile.py after the browser closes.

Every `start` first brings everything to its newest version, and refuses to start when it cannot:
the Playwright package (newest on PyPI), its Firefox build, Betterfox and uBlock Origin. It also says
when that Firefox build is older than Mozilla's current release.

A running server holds a lock on run/serve.lock for its whole life. The lock, not a saved pid, says
whether the browser runs: a lock dies with its process, while a pid can belong to another program
after a crash or a reboot.

Code and output pass as UTF-8 on every system, so text in any language survives the round trip.

Usage:
  browser.py start [--url URL] [--headless] [--profile DIR]
  browser.py exec [--timeout SECONDS] [FILE]     # Python from FILE, or from stdin
  browser.py status
  browser.py stop

Helpers inside exec: info() -> url and title; controls() -> visible buttons, links and text boxes;
shot(path) -> screenshot of the current tab. Names assigned in one exec stay for the next one.
"""

import argparse
import contextlib
import io
import json
import os
import signal
import subprocess
import sys
import time
import traceback
import urllib.request
import uuid
from pathlib import Path

HOME = Path.home() / ".qingyi" / "secure-browsing"
RUN = HOME / "run"
PID_FILE = RUN / "serve.pid"
LOCK_FILE = RUN / "serve.lock"
READY_FILE = RUN / "ready.json"
STOP_FILE = RUN / "stop"
LOG_FILE = RUN / "serve.log"
CMD_DIR = RUN / "cmd"

# Playwright's Firefox build ships playwright.cfg, which turns these off for test runs. They are the
# Firefox defaults that Betterfox builds on, so the launcher sets them back over the Juggler protocol.
# The build has no Google Safe Browsing key, so the Google malware and phishing lists never download;
# the safebrowsing switches still matter for Mozilla's own lists, such as blockedURIs.
RESTORED_PREFS = {
    "browser.safebrowsing.malware.enabled": True,
    "browser.safebrowsing.phishing.enabled": True,
    "browser.safebrowsing.blockedURIs.enabled": True,
    "browser.safebrowsing.downloads.enabled": True,
    "browser.safebrowsing.provider.mozilla.updateURL": "moz-sbrs:://antitracking",
    "privacy.trackingprotection.enabled": True,
    "privacy.trackingprotection.pbmode.enabled": True,
    "network.cookie.cookieBehavior": 5,
    "dom.security.https_first": True,
    "services.settings.server": "https://firefox.settings.services.mozilla.com/v1",
    "security.enterprise_roots.enabled": False,
    "extensions.blocklist.enabled": True,  # Mozilla's block list of malicious add-ons
    "extensions.update.enabled": True,  # add-ons the skill does not manage still get updates
    "security.fileuri.strict_origin_policy": True,  # a local HTML file cannot read the files beside it
}
MOZILLA_VERSIONS = "https://product-details.mozilla.org/1.0/firefox_versions.json"

CONTROLS_JS = """() => {
  const vis = e => !!(e.offsetWidth || e.offsetHeight || e.getClientRects().length);
  const label = e => (e.innerText || e.getAttribute('aria-label') || e.getAttribute('title')
    || e.getAttribute('placeholder') || '').trim().replace(/\\s+/g, ' ').slice(0, 60);
  const pick = sel => [...document.querySelectorAll(sel)].filter(vis);
  return {
    buttons: pick('button,[role=button],input[type=submit]').map(label).filter(Boolean).slice(0, 60),
    links: pick('a[href]').map(label).filter(Boolean).slice(0, 40),
    inputs: pick('input:not([type=hidden]):not([type=submit]),textarea,[contenteditable=true],[role=textbox]')
      .map(e => ({tag: e.tagName.toLowerCase(), type: e.type || '', name: e.name || '', label: label(e),
                  cls: (e.className || '').toString().slice(0, 60)})).slice(0, 30),
  };
}"""


def open_lock() -> int:
    RUN.mkdir(parents=True, exist_ok=True)
    return os.open(LOCK_FILE, os.O_RDWR | os.O_CREAT)


def try_lock(fd: int) -> bool:
    """Take the run lock without waiting. Return True when this process now holds it."""
    try:
        if os.name == "nt":
            import msvcrt

            os.lseek(fd, 0, os.SEEK_SET)
            msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)
        else:
            import fcntl

            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return False
    return True


def server_running() -> bool:
    """True while a server holds the run lock."""
    fd = open_lock()
    try:
        if not try_lock(fd):
            return True
        if os.name == "nt":  # Windows frees a lock left on a closed file only eventually
            import msvcrt

            os.lseek(fd, 0, os.SEEK_SET)
            msvcrt.locking(fd, msvcrt.LK_UNLCK, 1)
        return False
    finally:
        os.close(fd)


def server_pid() -> int | None:
    """The pid of the running server, or None when no server holds the lock."""
    if not server_running():
        return None
    try:
        return int(PID_FILE.read_text())
    except (OSError, ValueError):
        return None


def read_log(chars: int) -> str:
    return LOG_FILE.read_text(encoding="utf-8", errors="replace")[-chars:]


def kill_tree(pid: int) -> None:
    """Kill the server and the Firefox it started."""
    if os.name == "nt":
        taskkill = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32" / "taskkill.exe"
        subprocess.run([str(taskkill), "/PID", str(pid), "/T", "/F"], capture_output=True, check=False)
    else:
        with contextlib.suppress(ProcessLookupError):
            os.killpg(pid, signal.SIGKILL)  # start_new_session made the server a group leader


def version_tuple(text: str) -> tuple[int, ...]:
    return tuple(int(part) for part in text.split(".") if part.isdigit())


def ensure_latest_firefox() -> str | None:
    """Get the newest Playwright's Firefox in place. Return an error message, or None when done."""
    from importlib.metadata import version

    installed = version("playwright")
    request = urllib.request.Request("https://pypi.org/pypi/playwright/json", headers={"User-Agent": "qingyi"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            latest = json.load(response)["info"]["version"]
    except OSError as error:
        return f"cannot check PyPI for a newer Playwright ({error}); not starting an unchecked browser"
    if version_tuple(installed) < version_tuple(latest):
        return (
            f"Playwright {installed} is older than {latest}; start again with "
            "`uv run --refresh-package playwright --with playwright ...` so uv fetches the new one"
        )
    install = subprocess.run(
        [sys.executable, "-m", "playwright", "install", "firefox"], capture_output=True, text=True, check=False
    )
    if install.returncode != 0:
        return "playwright install firefox failed:\n" + (install.stdout + install.stderr)[-2000:]
    return None


def mozilla_latest_firefox() -> str | None:
    """Mozilla's current Firefox release, or None when it cannot be read."""
    request = urllib.request.Request(MOZILLA_VERSIONS, headers={"User-Agent": "qingyi"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.load(response)["LATEST_FIREFOX_VERSION"]
    except (OSError, ValueError, KeyError):
        return None


def firefox_gap(build: str, latest: str | None) -> str | None:
    """A note for the user when Playwright's Firefox build is older than Mozilla's release."""
    if latest is None:
        return "behind: could not read Mozilla's current Firefox version, so the build was not compared"
    if version_tuple(build) < version_tuple(latest):
        return (
            f"behind: Playwright's newest Firefox is {build}, Mozilla's current release is {latest}; "
            f"security fixes released after {build} are missing"
        )
    return None


def reset_run_dir() -> None:
    RUN.mkdir(parents=True, exist_ok=True)
    CMD_DIR.mkdir(exist_ok=True)
    for path in [READY_FILE, STOP_FILE, *CMD_DIR.iterdir()]:
        path.unlink(missing_ok=True)


# ---------- server ----------


def serve(args) -> int:
    lock = open_lock()  # stays open, and so locked, until this process ends
    for _ in range(50):  # a client may hold the lock for a moment while it checks
        if try_lock(lock):
            break
        time.sleep(0.1)
    else:
        print("another server holds the run lock; not starting a second one", flush=True)
        return 1
    PID_FILE.write_text(str(os.getpid()))
    try:
        return serve_browser(args)
    finally:
        READY_FILE.unlink(missing_ok=True)
        PID_FILE.unlink(missing_ok=True)


def serve_browser(args) -> int:
    from playwright.sync_api import Error, sync_playwright

    profile = Path(args.profile).expanduser().resolve()
    with sync_playwright() as p:
        ctx = p.firefox.launch_persistent_context(
            str(profile), headless=args.headless, firefox_user_prefs=RESTORED_PREFS, accept_downloads=True
        )
        page = ctx.pages[0] if ctx.pages else ctx.new_page()
        if args.url:
            try:
                page.goto(args.url)
            except Error as error:  # a blocked or slow start page must not stop the browser
                print(f"start page: {str(error).splitlines()[0]}", flush=True)

        ns: dict = {"ctx": ctx, "page": page, "p": p}

        def current():
            pg = ns.get("page")
            if pg is None or pg.is_closed():
                open_pages = [x for x in ctx.pages if not x.is_closed()]
                pg = ns["page"] = open_pages[-1] if open_pages else ctx.new_page()
            return pg

        ns["info"] = lambda: {"url": current().url, "title": current().title()}
        ns["controls"] = lambda: current().evaluate(CONTROLS_JS)
        ns["shot"] = lambda path: current().screenshot(path=str(path)) and str(path)

        ini = (Path(p.firefox.executable_path).parent / "application.ini").read_text(errors="replace")
        firefox = next((line[8:] for line in ini.splitlines() if line.startswith("Version=")), "unknown")
        READY_FILE.write_text(json.dumps({"pid": os.getpid(), "profile": str(profile), "firefox": firefox}))
        print("ready", flush=True)
        while not STOP_FILE.exists():
            for cmd in sorted(CMD_DIR.glob("*.py")):
                run_command(cmd, ns, current)
            try:
                current().wait_for_timeout(200)  # also lets Playwright handle browser events
            except Error:
                print("browser closed", flush=True)
                break
        with contextlib.suppress(Error):
            ctx.close()  # a normal shutdown, so Firefox saves the session to the profile
    return 0


def run_command(cmd: Path, ns: dict, current) -> None:
    out, ok = io.StringIO(), True
    try:
        code = cmd.read_text(encoding="utf-8")
        cmd.unlink()  # whoever deletes the file first owns it: here the server, in exec_code the caller
    except FileNotFoundError:
        return  # the caller withdrew it after a timeout, so it must not run
    try:
        current()
        with contextlib.redirect_stdout(out):
            exec(compile(code, cmd.name, "exec"), ns)  # noqa: S102 - running the caller's code is this tool's job
    except BaseException:  # noqa: BLE001 - report every failure, including SystemExit, to the caller
        ok = False
        out.write(traceback.format_exc())
    result = cmd.with_suffix(".json")
    tmp = result.with_suffix(".tmp")
    tmp.write_text(json.dumps({"ok": ok, "output": out.getvalue()}), encoding="utf-8")
    tmp.replace(result)


# ---------- client ----------


def start(args) -> int:
    if server_running():
        print(f"already running (pid {server_pid() or 'unknown'}); use exec, or stop first")
        return 1
    profile = Path(args.profile).expanduser().resolve()
    if error := ensure_latest_firefox():
        print(error)
        return 1
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from setup_profile import UBO_ID, refresh  # the newest Betterfox and uBlock Origin, before every start

    try:
        for line in refresh(profile):
            print(f"updated: {line}")
    except (Exception, SystemExit) as error:  # noqa: BLE001 - any failure leaves the profile unchecked
        print(f"could not bring the profile up to date ({type(error).__name__}: {error}); not starting")
        return 1
    others = sorted(
        name for item in (profile / "extensions").glob("*") if (name := item.name.removesuffix(".xpi")) != UBO_ID
    )
    if others:
        print(
            f"other add-ons: {', '.join(others)} (not managed by this skill; "
            "Firefox checks them for updates while it runs)"
        )
    latest = mozilla_latest_firefox()
    reset_run_dir()
    cmd = [sys.executable, "-I", str(Path(__file__).resolve()), "serve", "--profile", str(args.profile)]
    if args.url:
        cmd += ["--url", args.url]
    if args.headless:
        cmd.append("--headless")
    kwargs = {"stdout": LOG_FILE.open("wb"), "stderr": subprocess.STDOUT, "stdin": subprocess.DEVNULL}
    if os.name == "nt":
        # Break away from the caller's job object, so the browser outlives the shell that started it.
        detached = subprocess.DETACHED_PROCESS | subprocess.CREATE_NEW_PROCESS_GROUP
        try:
            proc = subprocess.Popen(cmd, creationflags=detached | subprocess.CREATE_BREAKAWAY_FROM_JOB, **kwargs)
        except PermissionError:  # the job forbids breakaway
            proc = subprocess.Popen(cmd, creationflags=detached, **kwargs)
    else:
        proc = subprocess.Popen(cmd, start_new_session=True, **kwargs)
    deadline = time.time() + 90
    while time.time() < deadline:
        if READY_FILE.exists():
            ready = json.loads(READY_FILE.read_text())
            print(
                f"ready: Firefox {ready['firefox']} (Playwright's newest build), pid {ready['pid']}, "
                f"profile {ready['profile']}"
            )
            if gap := firefox_gap(ready["firefox"], latest):
                print(gap)
            return 0
        if proc.poll() is not None:
            break
        time.sleep(0.3)
    if proc.poll() is None:
        kill_tree(proc.pid)  # our own child, so this pid is certain
        PID_FILE.unlink(missing_ok=True)
    print("browser did not start; log:\n" + read_log(3000))
    return 1


def exec_code(args) -> int:
    if not server_running():
        print("not running; run: browser.py start --url <url>")
        return 1
    # Read bytes and decode them as UTF-8: a piped stdin would otherwise use the Windows code page.
    raw = Path(args.file).read_bytes() if args.file else sys.stdin.buffer.read()
    code = raw.decode("utf-8-sig")
    name = f"{time.time_ns()}-{uuid.uuid4().hex[:6]}"
    tmp = CMD_DIR / f"{name}.tmp"
    tmp.write_text(code, encoding="utf-8")
    command = CMD_DIR / f"{name}.py"
    tmp.replace(command)
    result = CMD_DIR / f"{name}.json"
    deadline = time.time() + args.timeout
    while time.time() < deadline:
        if result.exists():
            data = json.loads(result.read_text(encoding="utf-8"))
            result.unlink()
            print(data["output"], end="")
            return 0 if data["ok"] else 1
        if not server_running():
            print("the browser server stopped; log:\n" + read_log(2000))
            return 1
        time.sleep(0.2)
    try:
        command.unlink()  # still queued: withdraw it, so it cannot run later
        print(f"no result after {args.timeout} s; the browser was busy, and this code was withdrawn without running")
    except FileNotFoundError:
        print(f"no result after {args.timeout} s; the code is still running. Check with info() before acting again")
    return 2


def status(_args) -> int:
    print(f"running (pid {server_pid() or 'unknown'})" if server_running() else "not running")
    return 0


def stop(_args) -> int:
    if not server_running():
        PID_FILE.unlink(missing_ok=True)  # left by a server that did not exit cleanly; its pid may be reused
        print("not running")
        return 0
    STOP_FILE.touch()
    deadline = time.time() + 30
    while time.time() < deadline and server_running():
        time.sleep(0.3)
    if not server_running():
        print("stopped; logins stay in the profile")
        return 0
    # An exec that never returns keeps the server from reading the stop request. The server still holds
    # the lock, so the pid it wrote is its own, not a reused one.
    pid = server_pid()
    if pid is None:
        print("the server did not exit in 30 s and its pid file is unreadable, so nothing was killed")
        return 1
    kill_tree(pid)
    PID_FILE.unlink(missing_ok=True)
    print(f"server pid {pid} did not exit in 30 s, so it and Firefox were killed; the last changes may be lost")
    return 1


def main() -> int:
    # Piped output uses the Windows code page, which cannot hold most text; -I also ignores PYTHONUTF8.
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("start", "serve"):
        sp = sub.add_parser(name)
        sp.add_argument("--url")
        sp.add_argument("--headless", action="store_true")
        sp.add_argument("--profile", default=str(HOME / "firefox-profile"))
    sp = sub.add_parser("exec")
    sp.add_argument("file", nargs="?")
    sp.add_argument("--timeout", type=float, default=120)
    sub.add_parser("status")
    sub.add_parser("stop")
    args = parser.parse_args()
    handlers = {"start": start, "serve": serve, "exec": exec_code, "status": status, "stop": stop}
    return handlers[args.command](args)


if __name__ == "__main__":
    sys.exit(main())

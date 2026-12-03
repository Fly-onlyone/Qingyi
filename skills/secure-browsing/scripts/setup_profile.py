"""Build or refresh the hardened Firefox profile that the secure-browsing skill drives.

The profile gets Betterfox user.js (latest GitHub release), the Optional Hardening overrides below,
and the signed uBlock Origin XPI from addons.mozilla.org, checked against the SHA-256 that the
addons.mozilla.org API lists for it (Firefox then checks the Mozilla signature). `browser.py start`
calls refresh() before every start, so both stay at their newest versions; running this script
rebuilds them in full.
It writes only inside the profile folder and refuses while the secure browser runs.

Usage: setup_profile.py [--profile DIR]
"""

import argparse
import datetime
import hashlib
import io
import json
import sys
import urllib.request
import zipfile
from pathlib import Path

DEFAULT_HOME = Path.home() / ".qingyi" / "secure-browsing"
BETTERFOX_RELEASE_API = "https://api.github.com/repos/yokoffing/Betterfox/releases/latest"
BETTERFOX_USER_JS = "https://raw.githubusercontent.com/yokoffing/Betterfox/{tag}/user.js"
AMO = "https://addons.mozilla.org/"
UBO_API = AMO + "api/v5/addons/addon/ublock-origin/"
STATE_FILE = "qingyi-secure-browsing.json"
UBO_ID = "uBlock0@raymondhill.net"
USER_AGENT = "qingyi-secure-browsing"
OVERRIDES_MARK = "QINGYI SECURE-BROWSING OVERRIDES"

# Betterfox wiki, Optional Hardening: https://github.com/yokoffing/Betterfox/wiki/Optional-Hardening
OVERRIDES = [
    ("Public Key Pinning: strict", [("security.cert_pinning.enforcement_level", 2)]),
    (
        "Downloads: always ask where to save, ask for new file types",
        [
            ("browser.download.useDownloadDir", False),
            ("browser.download.always_ask_before_handling_new_types", True),
        ],
    ),
    (
        "New tab shortcuts: hide top sites",
        [
            ("browser.newtabpage.activity-stream.feeds.topsites", False),
            ("browser.newtabpage.activity-stream.showWeather", False),
            ("browser.urlbar.suggest.topsites", False),
        ],
    ),
    (
        "Secure DNS: DNSwarden (Hagezi Normal + TIF), Option 1 Increased Protection",
        [
            ("network.trr.uri", "https://dns.dnswarden.com/00000000000000000000028"),
            ("network.trr.mode", 2),
            ("network.trr.max-fails", 5),
        ],
    ),
    (
        "Passwords, cards, addresses: not saved (passkeys stay on: security.webauth.webauthn is left alone)",
        [
            ("signon.rememberSignons", False),
            ("extensions.formautofill.addresses.enabled", False),
            ("extensions.formautofill.creditCards.enabled", False),
        ],
    ),
    (
        # Set explicitly: deleting a pref from user.js leaves its last value in prefs.js.
        "Keep logins: clear nothing when Firefox closes",
        [
            ("privacy.sanitize.sanitizeOnShutdown", False),
            ("privacy.clearOnShutdown_v2.cookiesAndStorage", False),
        ],
    ),
]


def fetch(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read()


def overrides_block() -> str:
    lines = [
        "",
        "/****************************************************************************",
        f" * {OVERRIDES_MARK}",
        " * Written by qingyi secure-browsing setup_profile.py. A rerun rewrites this file.",
        " ****************************************************************************/",
    ]
    for title, prefs in OVERRIDES:
        lines.append(f"// {title}")
        lines += [f"user_pref({json.dumps(name)}, {json.dumps(value)});" for name, value in prefs]
    return "\n".join(lines) + "\n"


def install_user_js(profile: Path, tag: str) -> None:
    betterfox = fetch(BETTERFOX_USER_JS.format(tag=tag)).decode("utf-8")
    if "Betterfox" not in betterfox[:2000] or "user_pref(" not in betterfox:
        raise SystemExit(f"Betterfox user.js at tag {tag} does not look like Betterfox; nothing written")
    (profile / "user.js").write_text(betterfox.rstrip() + "\n" + overrides_block(), encoding="utf-8")


def install_ublock(profile: Path, release: dict) -> str:
    """Install the XPI that `release` (the API's current_version) names, after checking its SHA-256."""
    algorithm, _, expected = release["file"]["hash"].partition(":")
    if algorithm != "sha256" or not expected:
        raise SystemExit(f"addons.mozilla.org lists hash {release['file']['hash']!r}, not a SHA-256; nothing written")
    url = release["file"]["url"]
    if not url.startswith(AMO):  # the address comes from the API, so pin where it may point
        raise SystemExit(f"addons.mozilla.org lists the XPI at {url!r}, outside {AMO}; nothing written")
    data = fetch(url)
    if hashlib.sha256(data).hexdigest() != expected.lower():
        raise SystemExit("downloaded XPI does not match the SHA-256 addons.mozilla.org lists; nothing written")
    with zipfile.ZipFile(io.BytesIO(data)) as xpi:
        names = set(xpi.namelist())
        manifest = json.loads(xpi.read("manifest.json"))
    gecko = manifest.get("browser_specific_settings", manifest.get("applications", {})).get("gecko", {})
    if gecko.get("id") != UBO_ID:
        raise SystemExit(f"downloaded XPI has id {gecko.get('id')!r}, not {UBO_ID}; nothing written")
    if not {"META-INF/mozilla.rsa", "META-INF/cose.sig"} & names:
        raise SystemExit("downloaded XPI has no Mozilla signature; nothing written")
    extensions = profile / "extensions"
    extensions.mkdir(parents=True, exist_ok=True)
    (extensions / f"{UBO_ID}.xpi").write_bytes(data)
    # Firefox caches the add-on list here; without it, the next start rescans and loads the new XPI.
    (profile / "addonStartup.json.lz4").unlink(missing_ok=True)
    return manifest["version"]


def refresh(profile: Path, force: bool = False) -> list[str]:
    """Bring Betterfox, the overrides and uBlock Origin to their newest versions. Return what changed.

    browser.py start calls this before every start; it downloads only what is out of date.
    """
    profile.mkdir(parents=True, exist_ok=True)
    state_file = profile / STATE_FILE
    try:
        state = json.loads(state_file.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        state = {}
    now = datetime.datetime.now(datetime.UTC).isoformat(timespec="seconds")
    changed = []

    tag = json.loads(fetch(BETTERFOX_RELEASE_API))["tag_name"]
    overrides = hashlib.sha256(overrides_block().encode("utf-8")).hexdigest()[:12]
    stale_user_js = state.get("betterfox_release") != tag or state.get("overrides") != overrides
    if force or stale_user_js or not (profile / "user.js").exists():
        install_user_js(profile, tag)
        changed.append(f"Betterfox user.js release {tag} with {sum(len(p) for _, p in OVERRIDES)} hardening prefs")

    release = json.loads(fetch(UBO_API))["current_version"]
    ubo = release["version"]
    if force or state.get("ublock_origin") != ubo or not (profile / "extensions" / f"{UBO_ID}.xpi").exists():
        ubo = install_ublock(profile, release)
        changed.append(f"uBlock Origin {ubo}")

    state.update(betterfox_release=tag, overrides=overrides, ublock_origin=ubo, checked=now)
    if changed:
        state["updated"] = now
    state_file.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
    return changed


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--profile", type=Path, default=DEFAULT_HOME / "firefox-profile")
    args = parser.parse_args()
    profile: Path = args.profile.expanduser().resolve()

    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from browser import server_running  # browser.py imports only the standard library at load time

    if server_running():
        print("The secure browser is running. Stop it first: browser.py stop", file=sys.stderr)
        return 1
    print(f"profile: {profile}")
    for line in refresh(profile, force=True):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())

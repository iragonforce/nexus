# Clipboard capture for Bash and Zsh on Nexus (Debian).
# Local desktop: rich HTML using Wayland or X11.
# SSH/tmux: preserve OSC52/tmux clipboard forwarding and add OSC5522 HTML.
# Capture files live in /dev/shm and are deleted after copying.

_capture_osc52() {
    local encoded
    encoded="$(base64 < "$1" | tr -d '\r\n')" || return 1
    printf '\033]52;c;%s\a' "$encoded" > /dev/tty
}

_capture_copy_file() {
    local file="$1" bytes
    bytes="$(wc -c < "$file" | tr -d '[:space:]')"

    if [ "$bytes" -gt "${CAPTURE_MAX_CLIP_BYTES:-262144}" ]; then
        printf 'Clipboard limit exceeded (%s bytes).\n' "$bytes" >&2
        return 1
    fi

    if [ -n "${TMUX:-}" ]; then
        tmux load-buffer -w "$file"
    elif [ -n "${SSH_CONNECTION:-}${SSH_TTY:-}" ]; then
        _capture_osc52 "$file"
    elif [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1; then
        wl-copy < "$file"
    elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard < "$file"
    else
        _capture_osc52 "$file"
    fi
}

clip() {
    local tmp rc
    tmp="$(mktemp "${TMPDIR:-/tmp}/capture-clip.XXXXXX")" || return 1
    cat > "$tmp"
    _capture_copy_file "$tmp"
    rc=$?
    rm -f "$tmp"
    return "$rc"
}

_capture_copy_html() {
    local file="$1" bytes
    bytes="$(wc -c < "$file" | tr -d '[:space:]')"
    if [ "$bytes" -gt "${CAPTURE_MAX_CLIP_BYTES:-262144}" ]; then
        return 1
    fi

    if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1; then
        (
            set -o pipefail
            python3 - "$file" <<'PY' | wl-copy --type text/html
import html
import pathlib
import sys

raw = pathlib.Path(sys.argv[1]).read_text(
    encoding="utf-8", errors="replace"
)
print("<pre><code>" + html.escape(raw) + "</code></pre>", end="")
PY
        )
    elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
        (
            set -o pipefail
            python3 - "$file" <<'PY' | xclip -selection clipboard -t text/html
import html
import pathlib
import sys

raw = pathlib.Path(sys.argv[1]).read_text(
    encoding="utf-8", errors="replace"
)
print("<pre><code>" + html.escape(raw) + "</code></pre>", end="")
PY
        )
    else
        return 1
    fi
}

# Rich clipboard over SSH using OSC 5522, with tmux passthrough.
_capture_copy_rich_osc5522() {
    local file="$1" bytes
    bytes="$(wc -c < "$file" | tr -d '[:space:]')"
    if [ "$bytes" -gt "${CAPTURE_MAX_CLIP_BYTES:-262144}" ]; then
        return 1
    fi

    python3 - "$file" <<'PY'
import base64
import html
import os
import pathlib
import sys

raw = pathlib.Path(sys.argv[1]).read_bytes()
text = raw.decode("utf-8", errors="replace")
rich = ("<pre><code>" + html.escape(text) + "</code></pre>").encode("utf-8")

def b64(data):
    return base64.b64encode(data)

def packet(payload):
    seq = b"\x1b]5522;" + payload + b"\x1b\\"
    if os.environ.get("TMUX"):
        seq = (
            b"\x1bPtmux;"
            + seq.replace(b"\x1b", b"\x1b\x1b")
            + b"\x1b\\"
        )
    return seq

with open("/dev/tty", "wb", buffering=0) as tty:
    tty.write(packet(b"type=write"))
    for mime, data in ((b"text/plain", raw), (b"text/html", rich)):
        encoded_mime = b64(mime)
        for pos in range(0, len(data), 4096):
            chunk = data[pos:pos + 4096]
            tty.write(
                packet(
                    b"type=wdata:mime="
                    + encoded_mime
                    + b";"
                    + b64(chunk)
                )
            )
    tty.write(packet(b"type=wdata"))
PY
}

capture() {
    local dir logfile rc copy_rc

    dir="/dev/shm/capture-$(id -u)"
    mkdir -p -m 700 "$dir" || return 1
    logfile="$(mktemp "$dir/$(hostname)-$(date +%Y%m%d-%H%M%S).XXXXXX")" || return 1

    if [ "$#" -eq 0 ]; then
        (
            set -o pipefail
            cat | tee "$logfile"
        )
    else
        (
            set -o pipefail
            "$@" 2>&1 | tee "$logfile"
        )
    fi
    rc=$?

    if [ -n "${SSH_CONNECTION:-}${SSH_TTY:-}" ] || [ -n "${TMUX:-}" ]; then
        # Keep the original remote clipboard mechanism first.
        _capture_copy_file "$logfile"
        copy_rc=$?

        # Upgrade to an HTML code block where the managing terminal supports it.
        if [ "$copy_rc" -eq 0 ]; then
            _capture_copy_rich_osc5522 "$logfile" || true
        fi
    elif _capture_copy_html "$logfile"; then
        copy_rc=0
    else
        _capture_copy_file "$logfile"
        copy_rc=$?
    fi

    if [ "$copy_rc" -eq 0 ]; then
        printf '\nClipboard transfer requested.\n' >&2
    else
        printf '\nClipboard unavailable.\n' >&2
    fi

    rm -f "$logfile"
    return "$rc"
}

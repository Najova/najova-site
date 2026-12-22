#!/bin/sh
# Copyright (c) 2026 MENZEEKO. Licensed under the Apache License 2.0 (see LICENSE).
# Najova Site: the container's first program (under tini). It installs Najova on the first start, starts Caddy in front
# (sign-in for /panel, everything else to the site), the panel and the site, restarts what stops, and does what the
# panel or the Console asks: start, stop, restart, pull, update, status, help.
# Everything it keeps is under /home/container, the only folder BitQate keeps between restarts.
set -u
# The container has a terminal, so git must never stop to ask for a user name there: it fails and says so instead.
export GIT_TERMINAL_PROMPT=0

H="${HOME:-/home/container}"
APP=/opt/najova-site
PANEL="$H/.panel"
INBOX="$PANEL/inbox"
LOGS="$H/logs"
SITE="$H/site"
NAJOVA="$H/najova"
PORT="${NAJOVA_SITE_PORT:-8080}"
PANEL_PORT=8781
SITE_PORT=8782
mkdir -p "$PANEL" "$INBOX" "$LOGS" "$SITE" "$NAJOVA" "$PANEL/caddy"
chmod 700 "$PANEL"

say() {
	echo "[najova] $*"
	echo "$(date -u '+%Y-%m-%d %H:%M:%S') $*" >> "$LOGS/panel.log"
}
# The status the panel shows: one "key: value" per line in .panel/status (written whole, then moved into place).
status() {
	{
		echo "site: $SITE_STATE"
		echo "since: $SITE_SINCE"
		echo "najova: $(naja_version)"
		echo "last: $LAST"
		echo "git: $(cat "$PANEL/git-url" 2>/dev/null || true)"
	} > "$PANEL/status.new" && mv "$PANEL/status.new" "$PANEL/status"
}
naja_bin() {
	for n in "$NAJOVA/naja" "$NAJOVA/bin/naja"; do
		[ -x "$n" ] && { echo "$n"; return 0; }
	done
	return 1
}
naja_version() {
	b="$(naja_bin)" || { echo "not installed"; return; }
	"$b" version 2>/dev/null | head -n 1
}
# Keeps a log under about 2 MB: past that, only its last 1 MB stays.
trim() {
	f="$1"
	[ -f "$f" ] || return 0
	s="$(wc -c < "$f")"
	if [ "$s" -gt 2097152 ]; then
		tail -c 1048576 "$f" > "$f.cut" && mv "$f.cut" "$f"
	fi
}

SITE_STATE=starting
SITE_SINCE="$(date -u '+%Y-%m-%d %H:%M:%S')"
LAST="Starting up"
status

# 1. Najova, the first time (and again if its folder was emptied): the newest Release Candidate, from najova.com.
install_najova() {
	say "Installing Najova (Release Candidate) from najova.com..."
	if curl -fsSL https://najova.com/install.sh | sh -s -- -channel rc -folder "$NAJOVA" -no-path >> "$LOGS/panel.log" 2>&1; then
		say "Installed $(naja_version)."
		return 0
	fi
	say "Najova could not be installed (no network, or najova.com did not answer). Trying again in 30 seconds."
	return 1
}
until naja_bin > /dev/null; do
	install_najova || sleep 30
done
NAJA="$(naja_bin)"

# 2. The panel password: hashed with bcrypt by Caddy at every start, so changing the input and restarting changes it.
# The password itself is never written down, and the site's programs never see it.
if [ -n "${NAJOVA_PANEL_PASSWORD:-}" ]; then
	if [ "${#NAJOVA_PANEL_PASSWORD}" -lt 12 ]; then
		say "The panel password is shorter than 12 characters, so the panel stays closed. Set a longer one and restart."
		rm -f "$PANEL/password.hash"
	else
		printf '%s\n%s\n' "$NAJOVA_PANEL_PASSWORD" "$NAJOVA_PANEL_PASSWORD" | caddy hash-password > "$PANEL/password.hash.new" 2>> "$LOGS/panel.log" \
			&& mv "$PANEL/password.hash.new" "$PANEL/password.hash"
		chmod 600 "$PANEL/password.hash" 2>/dev/null
	fi
fi
unset NAJOVA_PANEL_PASSWORD

# 3. Caddy: the only program the world reaches. /panel needs the panel password; everything else goes to the site.
write_caddyfile() {
	{
		echo "{"
		echo "	admin off"
		echo "	auto_https off"
		echo "	persist_config off"
		echo "	log {"
		echo "		output file $LOGS/caddy.log {"
		echo "			roll_size 1MiB"
		echo "			roll_keep 2"
		echo "		}"
		echo "	}"
		echo "}"
		echo ":$PORT {"
		echo "	header {"
		echo "		-Server"
		echo "		X-Content-Type-Options nosniff"
		echo "	}"
		echo "	@panel path /panel /panel/*"
		echo "	handle @panel {"
		if [ -s "$PANEL/password.hash" ]; then
			echo "		basic_auth {"
			echo "			panel $(cat "$PANEL/password.hash")"
			echo "		}"
			echo "		header {"
			echo "			X-Frame-Options DENY"
			echo "			Referrer-Policy no-referrer"
			echo "			Cache-Control no-store"
			echo "		}"
			echo "		reverse_proxy 127.0.0.1:$PANEL_PORT"
		else
			echo "		respond \"The panel is closed: give this server a panel password of 12 characters or more, then restart it.\" 503"
		fi
		echo "	}"
		echo "	handle {"
		echo "		reverse_proxy 127.0.0.1:$SITE_PORT"
		echo "	}"
		echo "	handle_errors 502 503 504 {"
		echo "		respond \"This site is starting or stopped. Its owner can open /panel to see why.\" 503"
		echo "	}"
		echo "}"
	} > "$PANEL/Caddyfile"
}
write_caddyfile

# 4. The site, the first time: from the Git URL given at deploy, or the starter site that says how to put yours here.
url_ok() {
	case "$1" in
		https://*) case "$1" in *' '*|*'	'*) return 1 ;; esac; return 0 ;;
		*) return 1 ;;
	esac
}
if [ -z "$(ls -A "$SITE" 2>/dev/null)" ]; then
	if [ -n "${NAJOVA_PROJECT_GIT:-}" ] && url_ok "$NAJOVA_PROJECT_GIT"; then
		echo "$NAJOVA_PROJECT_GIT" > "$PANEL/git-url"
		say "Getting the site from $NAJOVA_PROJECT_GIT..."
		if git clone --depth 1 -- "$NAJOVA_PROJECT_GIT" "$SITE.new" >> "$LOGS/panel.log" 2>&1; then
			rmdir "$SITE" && mv "$SITE.new" "$SITE"
		else
			rm -rf "$SITE.new"
			say "That repository could not be fetched (is it public?). The starter site is shown until it can be."
		fi
	elif [ -n "${NAJOVA_PROJECT_GIT:-}" ]; then
		say "The Git URL must start with https:// and have no spaces, so it was not used."
	fi
	[ -z "$(ls -A "$SITE" 2>/dev/null)" ] && cp -R "$APP/starter/." "$SITE/"
fi

# The programs. Each runs in the background; its number is kept so it can be stopped and watched.
CADDY_PID=""
PANEL_PID=""
SITE_PID=""
WANT_SITE=yes
BACKOFF=2
NEXT_TRY=0
PANEL_TRIED=0
CADDY_TRIED=0

start_caddy() {
	caddy run --config "$PANEL/Caddyfile" --adapter caddyfile >> "$LOGS/caddy.log" 2>&1 &
	CADDY_PID=$!
}
start_panel() {
	(cd "$APP/panel" && NAJOVA_SITE_HOME="$H" exec "$NAJA" serve . --port=$PANEL_PORT --host=any --noreload) >> "$LOGS/panel-serve.log" 2>&1 &
	PANEL_PID=$!
}
start_site() {
	(cd "$SITE" && exec env -u NAJOVA_PROJECT_GIT "$NAJA" serve . --port=$SITE_PORT --host=any) >> "$LOGS/site.log" 2>&1 &
	SITE_PID=$!
	SITE_STATE=running
	SITE_SINCE="$(date -u '+%Y-%m-%d %H:%M:%S')"
	say "Site started."
}
stop_one() {
	p="$1"
	[ -n "$p" ] || return 0
	kill "$p" 2>/dev/null || return 0
	i=0
	while kill -0 "$p" 2>/dev/null && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
	kill -9 "$p" 2>/dev/null
	wait "$p" 2>/dev/null
}
stop_site() {
	stop_one "$SITE_PID"
	SITE_PID=""
}
shutdown() {
	say "Stopping."
	stop_site
	stop_one "$PANEL_PID"
	stop_one "$CADDY_PID"
	exit 0
}
trap shutdown TERM INT

# Swaps a fresh copy of the site in, keeping the one before as site.previous.
swap_in() {
	rm -rf "$SITE.previous"
	mv "$SITE" "$SITE.previous" && mv "$1" "$SITE"
}
pull() {
	url="$(cat "$PANEL/git-url" 2>/dev/null || true)"
	if [ -d "$SITE/.git" ]; then
		say "Pulling the newest version from Git..."
		if git -C "$SITE" pull --ff-only >> "$LOGS/panel.log" 2>&1; then LAST="Pulled from Git"; else LAST="Git pull failed: see the log"; fi
	elif [ -n "$url" ] && url_ok "$url"; then
		say "Getting the site from $url..."
		rm -rf "$SITE.new"
		if git clone --depth 1 -- "$url" "$SITE.new" >> "$LOGS/panel.log" 2>&1; then swap_in "$SITE.new"; LAST="Got the site from Git"; else rm -rf "$SITE.new"; LAST="Git clone failed: see the log"; fi
	else
		LAST="No Git URL to pull from: add one in the panel"
	fi
	say "$LAST"
}
unpack() {
	z="$INBOX/upload.zip"
	# The panel sends the zip as base64 text (upload.b64), then asks for "upload".
	if [ -f "$INBOX/upload.b64" ]; then
		base64 -d "$INBOX/upload.b64" > "$z" 2>> "$LOGS/panel.log" || rm -f "$z"
		rm -f "$INBOX/upload.b64"
	fi
	[ -f "$z" ] || { LAST="No upload arrived"; say "$LAST"; return 0; }
	rm -rf "$SITE.new"
	mkdir -p "$SITE.new"
	if unzip -q "$z" -d "$SITE.new" >> "$LOGS/panel.log" 2>&1; then
		# A zip of one folder: use what is inside it.
		set -- "$SITE.new"/*
		if [ $# -eq 1 ] && [ -d "$1" ] && [ -z "$(ls -A "$SITE.new" | grep -v "^$(basename "$1")\$")" ]; then
			mv "$1" "$SITE.inner" && rm -rf "$SITE.new" && mv "$SITE.inner" "$SITE.new"
		fi
		swap_in "$SITE.new"
		LAST="Uploaded a new site"
	else
		rm -rf "$SITE.new"
		LAST="That upload is not a zip file Najova can unpack"
	fi
	rm -f "$z"
	say "$LAST"
}
update() {
	say "Updating Najova..."
	before="$(naja_version)"
	if install_najova; then LAST="Najova: $before -> $(naja_version)"; else LAST="Update failed: see the log"; fi
	NAJA="$(naja_bin)"
	stop_one "$PANEL_PID"
	start_panel
}
# One request, from the panel (a file in .panel/inbox) or the Console (a line typed there).
handle() {
	case "$1" in
		start) WANT_SITE=yes; BACKOFF=2; NEXT_TRY=0; [ -z "$SITE_PID" ] && start_site; LAST="Started" ;;
		stop) WANT_SITE=no; stop_site; SITE_STATE=stopped; LAST="Stopped"; say "Site stopped." ;;
		restart) stop_site; WANT_SITE=yes; BACKOFF=2; start_site; LAST="Restarted" ;;
		pull) stop_site; pull; WANT_SITE=yes; start_site ;;
		upload) stop_site; unpack; WANT_SITE=yes; start_site ;;
		update) stop_site; update; WANT_SITE=yes; start_site ;;
		status) say "Site: $SITE_STATE since $SITE_SINCE. $(naja_version). Last: $LAST" ;;
		help|"") say "Commands: status, start, stop, restart, pull (from Git), update (Najova), help. The panel is at /panel on this server's link." ;;
		*) say "There is no command $1. Type help to see them." ;;
	esac
	status
}

start_caddy
start_panel
start_site
LAST="Running"
status
say "Ready on port $PORT. Panel: /panel (user name panel, your panel password)."

# The Console's command line: each line typed there becomes a request like the panel's.
# BitQate runs the container with a terminal (TTY); a plain pipe works too. (A background part of a script reads nothing
# unless it is given stdin by hand: fd 3 carries it.) On a terminal, an end of input (Ctrl+D) is not the last word.
exec 3<&0
(while :; do
	if IFS= read -r line <&3; then
		cmd="$(printf '%s' "$line" | tr 'A-Z' 'a-z' | tr -cd 'a-z')"
		[ -n "$cmd" ] && : > "$INBOX/$cmd"
	else
		[ -t 3 ] || break
		sleep 1
	fi
done) &

# Shows the site's own output in the Console as it comes.
tail -n 0 -F "$LOGS/site.log" 2>/dev/null &

TICK=0
while :; do
	for f in "$INBOX"/*; do
		[ -e "$f" ] || continue
		name="$(basename "$f")"
		case "$name" in upload.zip|upload.b64|*.part) continue ;; esac
		rm -f "$f"
		handle "$name"
	done
	if [ -n "$SITE_PID" ] && ! kill -0 "$SITE_PID" 2>/dev/null; then
		wait "$SITE_PID" 2>/dev/null
		code=$?
		SITE_PID=""
		SITE_STATE=crashed
		LAST="The site stopped (exit $code): starting it again in $BACKOFF s"
		say "$LAST"
		NEXT_TRY=$(( $(date +%s) + BACKOFF ))
		BACKOFF=$(( BACKOFF * 2 )); [ $BACKOFF -gt 60 ] && BACKOFF=60
		status
	fi
	if [ -z "$SITE_PID" ] && [ "$WANT_SITE" = yes ] && [ "$(date +%s)" -ge "$NEXT_TRY" ]; then
		start_site
		status
	fi
	# The panel and Caddy are started again too, at most every 10 seconds (their own logs say why they stopped).
	now="$(date +%s)"
	if ! kill -0 "$PANEL_PID" 2>/dev/null && [ $((now - PANEL_TRIED)) -ge 10 ]; then PANEL_TRIED=$now; start_panel; say "The panel stopped and was started again (logs/panel-serve.log says why)."; fi
	if ! kill -0 "$CADDY_PID" 2>/dev/null && [ $((now - CADDY_TRIED)) -ge 10 ]; then CADDY_TRIED=$now; start_caddy; say "Caddy stopped and was started again (logs/caddy.log says why)."; fi
	TICK=$((TICK + 1))
	if [ $((TICK % 300)) -eq 0 ]; then
		for l in site.log panel.log panel-serve.log; do trim "$LOGS/$l"; done
		# A site that ran a while without stopping gets a short wait again next time.
		[ "$SITE_STATE" = running ] && BACKOFF=2
	fi
	sleep 1
done

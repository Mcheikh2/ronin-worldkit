#!/usr/bin/env bash
# import_trials.sh - count crashes of Godot's first headless import on fresh clones of this repository.
#
#   bash tests/import_trials.sh RUNS LABEL [--threads=as-is|off|on] [--seed-home=DIR] [--rev=REV]
#
# Each of the RUNS runs:
#   1. git clone of this repository (at REV, default HEAD) into $TRIALS_DIR/LABEL/clone;
#   2. a new, empty Godot home for this run only (APPDATA and LOCALAPPDATA on Windows, the XDG_* folders
#      elsewhere), so no editor settings, editor caches or user:// data are shared between runs; with
#      --seed-home=DIR, the contents of DIR are copied into it first (for example an editor
#      documentation cache, to stand for a machine where Godot has run before);
#   3. with --threads=off (or on), editor/import/use_multiple_threads is set to false (or true) in the
#      clone's project.godot; --threads=as-is (default) leaves the committed file alone;
#   4. Godot --headless --path <clone> --import, with a 300 s timeout, run with that home: through the
#      RONIN workspace's isolation helper when $GODOT_ISO is set, otherwise "$GODOT" with APPDATA,
#      LOCALAPPDATA and the XDG folders pointed into the home (what the helper does).
# A run counts as a crash when Godot exits with a code other than 0 or prints its crash handler.
# The import is "complete" when every file named in a dest_files list of the clone's .import files
# exists and no .tmp file is left in .godot/imported. One line per run and a summary are printed and
# written to $TRIALS_DIR/LABEL/summary.txt; each run's Godot output is kept in run-NN.log.
#
# GODOT: the Godot 4.5.1 executable (default "godot"). TRIALS_DIR: scratch folder (default
# .wave2/import-trials in this repository, which is git-ignored and holds a .gdignore).
set -uo pipefail

if [ $# -lt 2 ]; then
	sed -n '2,20p' "$0"
	exit 2
fi
runs="$1"
label="$2"
shift 2
threads="as-is"
seed_home=""
rev="HEAD"
for a in "$@"; do
	case "$a" in
		--threads=*) threads="${a#*=}" ;;
		--seed-home=*) seed_home="${a#*=}" ;;
		--rev=*) rev="${a#*=}" ;;
		*) echo "unknown option: $a" >&2; exit 2 ;;
	esac
done
case "$threads" in as-is|off|on) ;; *) echo "--threads must be as-is, off or on" >&2; exit 2 ;; esac

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot="${GODOT:-godot}"
# Runs Godot with a home of its own (editor settings, caches and user:// go there) and a time limit:
#   run_godot HOME SECONDS godot-arguments...
run_godot() {
	local h="$1" limit="$2"
	shift 2
	mkdir -p "$h/appdata" "$h/localappdata" "$h/xdg/config" "$h/xdg/data" "$h/xdg/cache"
	if [ -n "${GODOT_ISO:-}" ] && [ -f "$GODOT_ISO" ]; then
		XDG_CONFIG_HOME="$h/xdg/config" XDG_DATA_HOME="$h/xdg/data" XDG_CACHE_HOME="$h/xdg/cache" \
			RONIN_GODOT_HOME="$h" timeout "$limit" bash "$GODOT_ISO" "$@"
	elif command -v cygpath > /dev/null 2>&1; then
		APPDATA="$(cygpath -w "$h/appdata")" LOCALAPPDATA="$(cygpath -w "$h/localappdata")" \
			XDG_CONFIG_HOME="$h/xdg/config" XDG_DATA_HOME="$h/xdg/data" XDG_CACHE_HOME="$h/xdg/cache" \
			timeout "$limit" "$godot" "$@"
	else
		XDG_CONFIG_HOME="$h/xdg/config" XDG_DATA_HOME="$h/xdg/data" XDG_CACHE_HOME="$h/xdg/cache" \
			timeout "$limit" "$godot" "$@"
	fi
}
trials="${TRIALS_DIR:-$repo/.wave2/import-trials}"
out="$trials/$label"
mkdir -p "$out"
touch "$trials/.gdignore"
summary="$out/summary.txt"
commit="$(git -C "$repo" rev-parse --short "$rev")"
{
	echo "import trials: $label"
	echo "repository: $(basename "$repo") at $commit; threads=$threads; seed home: ${seed_home:-none}"
	echo "godot: $(run_godot "$out/version-home" 60 --version 2>/dev/null | tr -d '\r' | tail -n 1)"
	echo "started: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
} | tee "$summary"
rm -rf "$out/version-home"

set_threads() { # project.godot, true|false
	local f="$1" v="$2"
	if grep -q '^import/use_multiple_threads=' "$f"; then
		sed -i "s/^import\/use_multiple_threads=.*/import\/use_multiple_threads=$v/" "$f"
	elif grep -q '^\[editor\]' "$f"; then
		sed -i "s/^\[editor\]/[editor]\n\nimport\/use_multiple_threads=$v/" "$f"
	else
		printf '\n[editor]\n\nimport/use_multiple_threads=%s\n' "$v" >> "$f"
	fi
}

crashes=0
incomplete=0
total_ms=0
for i in $(seq 1 "$runs"); do
	n="$(printf '%02d' "$i")"
	clone="$out/clone"
	home="$out/home"
	rm -rf "$clone" "$home"
	git clone -q "$repo" "$clone" && git -C "$clone" checkout -q "$commit"
	mkdir -p "$home"
	if [ -n "$seed_home" ]; then
		cp -r "$seed_home/." "$home/"
	fi
	case "$threads" in
		off) set_threads "$clone/project.godot" false ;;
		on) set_threads "$clone/project.godot" true ;;
	esac
	t0="$(date +%s%N)"
	(cd "$clone" && run_godot "$home" 300 --headless --path . --import) > "$out/run-$n.log" 2>&1
	code=$?
	t1="$(date +%s%N)"
	ms=$(( (t1 - t0) / 1000000 ))
	total_ms=$(( total_ms + ms ))
	crashed="no"
	if [ "$code" -ne 0 ] || grep -q -E 'CrashHandlerException|Program crashed' "$out/run-$n.log"; then
		crashed="yes"
		crashes=$(( crashes + 1 ))
	fi
	# Source files Godot imports, outside .godot/, .git/ and folders that hold a .gdignore.
	sources=0
	no_import=0
	while IFS= read -r f; do
		d="$(dirname "$f")"
		skip=0
		while [ "${#d}" -ge "${#clone}" ]; do
			[ -f "$d/.gdignore" ] && skip=1 && break
			d="$(dirname "$d")"
		done
		[ "$skip" -eq 1 ] && continue
		sources=$(( sources + 1 ))
		[ -f "$f.import" ] || no_import=$(( no_import + 1 ))
	done < <(find "$clone" \( -path "$clone/.godot" -o -path "$clone/.git" \) -prune -o -type f \
		\( -iname '*.ttf' -o -iname '*.otf' -o -iname '*.woff' -o -iname '*.woff2' -o -iname '*.png' -o -iname '*.svg' \
		-o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.wav' -o -iname '*.ogg' -o -iname '*.mp3' \
		-o -iname '*.csv' \) -print)
	listed=0
	present=0
	while IFS= read -r dest; do
		listed=$(( listed + 1 ))
		[ -f "$clone/${dest#res://}" ] && present=$(( present + 1 ))
	done < <(find "$clone" \( -path "$clone/.godot" -o -path "$clone/.git" \) -prune -o -name '*.import' -print0 \
		| xargs -0 -r grep -h '^dest_files=' | grep -o 'res://[^"]*')
	tmp_left="$(find "$clone/.godot/imported" -name '*.tmp' 2> /dev/null | wc -l)"
	classes="no"; [ -f "$clone/.godot/global_script_class_cache.cfg" ] && classes="yes"
	uids="no"; [ -f "$clone/.godot/uid_cache.bin" ] && uids="yes"
	complete="yes"
	if [ "$no_import" -ne 0 ] || [ "$present" -ne "$listed" ] || [ "$tmp_left" -ne 0 ] || [ "$uids" = "no" ]; then
		complete="no"
		incomplete=$(( incomplete + 1 ))
	fi
	printf 'run %s  exit %3d  %6.1f s  crash %-3s  import complete %-3s  (sources %s, without .import %s, products %s/%s, .tmp left %s, class cache %s, uid cache %s)\n' \
		"$n" "$code" "$(awk "BEGIN{print $ms/1000}")" "$crashed" "$complete" "$sources" "$no_import" "$present" "$listed" "$tmp_left" "$classes" "$uids" | tee -a "$summary"
	rm -rf "$clone" "$home"
done
{
	echo "summary: $crashes of $runs runs crashed, $incomplete of $runs left the import incomplete, mean $(awk "BEGIN{printf \"%.1f\", $total_ms/1000/$runs}") s a run"
	echo "finished: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
} | tee -a "$summary"

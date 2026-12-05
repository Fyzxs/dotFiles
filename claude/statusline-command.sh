#!/usr/bin/env bash
# Claude Code status line: one line, where-am-I -> session state.
# Fields come from jq when present, else from statusline-extract.py (python -I),
# which is located next to this script, wherever the clone lives.

input=$(cat)
sep=$'\x1f'
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Windows means Git Bash / MSYS / Cygwin; anything else is treated as POSIX.
case "$(uname -s 2>/dev/null)" in
  MINGW*|MSYS*|CYGWIN*) is_windows=1 ;;
  *) is_windows=0 ;;
esac

if command -v jq >/dev/null 2>&1; then
  fields=$(printf '%s' "$input" | jq -r '[
    (.workspace.current_dir // .cwd // ""),
    (.workspace.git_worktree // .worktree.name // ""),
    (.model.display_name // ""),
    (.effort.level // ""),
    (.context_window.used_percentage // ""),
    (.rate_limits.five_hour.used_percentage // ""),
    (.rate_limits.seven_day.used_percentage // ""),
    (.pr.number // ""),
    (.pr.kind // ""),
    (.pr.review_state // ""),
    (if .prompt_cache.caching_observed == true and .prompt_cache.warm == false then (.prompt_cache.last_miss_cause.causes[0] // "unknown") else "" end),
    (.session_name // ""),
    (.agent.name // "")
  ] | map(tostring) | join("\u001f")')
else
  if [ "$is_windows" = 1 ]; then
    pys=(python)
  else
    pys=(python3 python)
  fi
  py=""
  for cand in "${pys[@]}"; do
    if command -v "$cand" >/dev/null 2>&1; then py=$cand; break; fi
  done
  fields=""
  [ -n "$py" ] && fields=$(printf '%s' "$input" | "$py" -I "$here/statusline-extract.py")
fi

IFS="$sep" read -r cwd wt model effort ctx five seven prnum prkind prstate cold sess agent <<<"$fields"

# Windows payloads may carry backslashes; on POSIX a backslash is a legal name character.
[ "$is_windows" = 1 ] && cwd=${cwd//\\//}
[ -z "$cwd" ] && cwd=$PWD

# ANSI styles. Only used on segments, never inside the path.
R=$'\033[0m'; DIM=$'\033[2m'; RED=$'\033[31m'; GREEN=$'\033[32m'
YELLOW=$'\033[33m'; MAGENTA=$'\033[35m'; CYAN=$'\033[36m'; DIMRED=$'\033[2;31m'
SEP="${DIM} | ${R}"

# Windows: full native path (pasteable into PowerShell/Explorer). Accepts D:/x,
# D:\x (already slash-normalised above) and MSYS /d/x forms. Elsewhere the
# POSIX path is shown unchanged, so /home/... or a /c directory is never rewritten.
winpath=$cwd
if [ "$is_windows" != 1 ]; then
  :
elif [[ $cwd =~ ^/([a-zA-Z])(/.*)?$ ]]; then
  drive=${BASH_REMATCH[1]}
  rest=${BASH_REMATCH[2]}
  winpath="${drive^^}:${rest//\//\\}"
elif [[ $cwd =~ ^([a-zA-Z]):(/.*)?$ ]]; then
  drive=${BASH_REMATCH[1]}
  rest=${BASH_REMATCH[2]}
  winpath="${drive^^}:${rest//\//\\}"
fi

parts=()

# Where am I: path is plain text, the worktree marker is its own segment
parts+=("$winpath")
[ -n "$wt" ] && parts+=("wt: $wt")

# Branch, dirty counts, ahead/behind: one git call
if status=$(git -C "$cwd" --no-optional-locks status --porcelain=v2 --branch 2>/dev/null); then
  head=""; oid=""; ahead=""; behind=""; staged=0; modified=0; untracked=0; conflicts=0
  while IFS= read -r line; do
    case "$line" in
      "# branch.head "*) head=${line#"# branch.head "} ;;
      "# branch.oid "*) oid=${line#"# branch.oid "} ;;
      "# branch.ab "*)
        ab=${line#"# branch.ab "}
        ahead=${ab%% *}; ahead=${ahead#+}
        behind=${ab##* }; behind=${behind#-}
        ;;
      "1 "*|"2 "*)
        xy=${line:2:2}
        [ "${xy:0:1}" != "." ] && staged=$((staged + 1))
        [ "${xy:1:1}" != "." ] && modified=$((modified + 1))
        ;;
      "u "*) conflicts=$((conflicts + 1)) ;;
      "? "*) untracked=$((untracked + 1)) ;;
    esac
  done <<<"$status"

  [ "$head" = "(detached)" ] && head="detached@${oid:0:7}"
  br="${CYAN}${head}${R}"
  d=""
  [ "$staged" -gt 0 ] && d="$d +$staged"
  [ "$modified" -gt 0 ] && d="$d *$modified"
  [ "$untracked" -gt 0 ] && d="$d ?$untracked"
  [ "$conflicts" -gt 0 ] && d="$d !$conflicts"
  if [ -n "$d" ]; then
    br="$br ${YELLOW}${d# }${R}"
  else
    br="$br ${GREEN}clean${R}"
  fi
  parts+=("$br")

  if [ -n "$ahead$behind" ]; then
    [ "$ahead" -gt 0 ] && upc=$MAGENTA || upc=$DIM
    [ "$behind" -gt 0 ] && dnc=$MAGENTA || dnc=$DIM
    parts+=("${upc}up ${ahead}${R} ${dnc}down ${behind}${R}")
  fi
fi

# PR / MR
if [ -n "$prnum" ]; then
  [ "$prkind" = "mr" ] && label="MR !$prnum" || label="PR #$prnum"
  parts+=("$label (${prstate:-open})")
fi

# Session identity
[ -n "$sess" ] && parts+=("$sess")
[ -n "$agent" ] && parts+=("agent: $agent")

# Model + effort
if [ -n "$model" ]; then
  m="$model"
  [ -n "$effort" ] && m="$m · $effort"
  parts+=("${DIM}${m}${R}")
fi

# Context %: green <50, yellow <80, red above
if [ -n "$ctx" ]; then
  pct=$(printf '%.0f' "$ctx")
  if [ "$pct" -lt 50 ]; then c=$GREEN
  elif [ "$pct" -lt 80 ]; then c=$YELLOW
  else c=$RED; fi
  parts+=("ctx ${c}${pct}%${R}")
fi

# Rate limits, only above 50%: yellow, red above 80
rate_seg() {
  local label=$1 raw=$2 n col
  n=$(printf '%.0f' "$raw")
  [ "$n" -gt 80 ] && col=$RED || col=$YELLOW
  printf '%s %s%s%%%s' "$label" "$col" "$n" "$R"
}
rl=""
if [ -n "$five" ] && [ "$(printf '%.0f' "$five")" -gt 50 ]; then rl=$(rate_seg 5h "$five"); fi
if [ -n "$seven" ] && [ "$(printf '%.0f' "$seven")" -gt 50 ]; then rl="${rl:+$rl }$(rate_seg 7d "$seven")"; fi
[ -n "$rl" ] && parts+=("$rl")

# Cold prompt cache
[ -n "$cold" ] && parts+=("${DIMRED}cache cold: ${cold}${R}")

out=""
for p in "${parts[@]}"; do
  out="${out:+$out$SEP}$p"
done
printf '%s\n' "$out"

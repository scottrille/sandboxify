#!/bin/bash
input=$(cat)

MODEL=$(echo "$input" | jq -r '.model.display_name')
DIR=$(echo "$input" | jq -r '.workspace.current_dir')
COST=$(echo "$input" | jq -r '.cost.total_cost_usd // 0')
PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
DURATION_MS=$(echo "$input" | jq -r '.cost.total_duration_ms // 0')

# Plan usage windows. `// empty` rather than `// 0` on purpose: a missing
# field must hide its bar, not render a misleading 0%.
PCT_5H=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty' | cut -d. -f1)
PCT_7D=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty' | cut -d. -f1)

CYAN='\033[36m'; GREEN='\033[32m'; YELLOW='\033[33m'; RED='\033[31m'; RESET='\033[0m'

# Shared: colour by how consumed something is, then draw a 10-cell bar.
bar_color() {
  if [ "$1" -ge 90 ]; then printf '%b' "$RED"
  elif [ "$1" -ge 70 ]; then printf '%b' "$YELLOW"
  else printf '%b' "$GREEN"; fi
}
draw_bar() {
  local pct=$1 filled empty fill pad
  filled=$((pct / 10)); [ "$filled" -gt 10 ] && filled=10
  empty=$((10 - filled))
  printf -v fill "%${filled}s"; printf -v pad "%${empty}s"
  printf '%s' "${fill// /█}${pad// /░}"
}

BAR_COLOR=$(bar_color "$PCT")
BAR=$(draw_bar "$PCT")

# Usage bars are narrower (5 cells) so all three fit on one line.
draw_small() {
  local pct=$1 filled empty fill pad
  filled=$((pct / 20)); [ "$filled" -gt 5 ] && filled=5
  empty=$((5 - filled))
  printf -v fill "%${filled}s"; printf -v pad "%${empty}s"
  printf '%s' "${fill// /█}${pad// /░}"
}

USAGE=""
if [ -n "$PCT_5H" ]; then
  USAGE="$USAGE | 5h: $(bar_color "$PCT_5H")$(draw_small "$PCT_5H")${RESET} ${PCT_5H}%"
fi
if [ -n "$PCT_7D" ]; then
  USAGE="$USAGE | 7d: $(bar_color "$PCT_7D")$(draw_small "$PCT_7D")${RESET} ${PCT_7D}%"
fi

MINS=$((DURATION_MS / 60000)); SECS=$(((DURATION_MS % 60000) / 1000))

BRANCH=""
git rev-parse --git-dir > /dev/null 2>&1 && BRANCH=" | 🌿 $(git branch --show-current 2>/dev/null)"

echo -e "${CYAN}[$MODEL]${RESET} 📁 ${DIR##*/}$BRANCH"
COST_FMT=$(printf '$%.2f' "$COST")
echo -e "${BAR_COLOR}${BAR}${RESET} ${PCT}%${USAGE} | ${YELLOW}${COST_FMT}${RESET} | ⏱️ ${MINS}m ${SECS}s"

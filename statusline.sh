#!/bin/bash
# Claude Code statusline: per-response deltas + daily totals + pixel fire animation
input=$(cat)

# ── Frame counter (advances each Claude response) ────────────
FF="/tmp/claude_anim_f"
F=$(cat "$FF" 2>/dev/null || echo "0")
echo $(( (F + 1) % 4 )) > "$FF"

# ── Status data ───────────────────────────────────────────────
jqr() { echo "$input" | jq -r "${1} // ${2}" 2>/dev/null; }

MODEL=$(jqr '.model.display_name' '"Claude"')
PCT=$(jqr '.context_window.used_percentage' '0' | cut -d. -f1)
USED=$(jqr '.context_window.total_input_tokens' '0')
MAX=$(jqr  '.context_window.context_window_size' '200000')
OUT=$(jqr  '.context_window.total_output_tokens' '0')
CACHE_R=$(jqr '.context_window.current_usage.cache_read_input_tokens' '0')
CACHE_W=$(jqr '.context_window.current_usage.cache_creation_input_tokens' '0')
COST=$(jqr    '.cost.total_cost_usd' '0')
DUR_MS=$(jqr  '.cost.total_duration_ms' '0')
API_MS=$(jqr  '.cost.total_api_duration_ms' '0')
L_ADD=$(jqr   '.cost.total_lines_added' '0')
L_DEL=$(jqr   '.cost.total_lines_removed' '0')

# ── Delta & daily tracking ────────────────────────────────────
STATE_FILE="/tmp/claude_sl_state.json"
DAILY_FILE="$HOME/.claude/statusline_daily.json"
TODAY=$(date +%Y-%m-%d)

# Read previous cumulative state (from last response in this session)
if [ -f "$STATE_FILE" ]; then
  PREV_COST=$(jq -r '.cost   // 0' "$STATE_FILE" 2>/dev/null || echo "0")
  PREV_API=$(jq  -r '.api_ms // 0' "$STATE_FILE" 2>/dev/null || echo "0")
  PREV_ADD=$(jq  -r '.l_add  // 0' "$STATE_FILE" 2>/dev/null || echo "0")
  PREV_DEL=$(jq  -r '.l_del  // 0' "$STATE_FILE" 2>/dev/null || echo "0")
else
  PREV_COST=0; PREV_API=0; PREV_ADD=0; PREV_DEL=0
fi

# Per-response deltas (awk for float math; clamp negatives to 0 on session reset)
D_COST=$(awk "BEGIN{ d=$COST-$PREV_COST; print (d>0?d:0) }")
D_API=$(awk  "BEGIN{ d=$API_MS-$PREV_API; print (d>0?int(d):0) }")
D_ADD=$(( L_ADD > PREV_ADD ? L_ADD - PREV_ADD : 0 ))
D_DEL=$(( L_DEL > PREV_DEL ? L_DEL - PREV_DEL : 0 ))

# Read daily totals (reset on new calendar day)
if [ -f "$DAILY_FILE" ]; then
  FILE_DATE=$(jq -r '.date // ""' "$DAILY_FILE" 2>/dev/null || echo "")
  if [ "$FILE_DATE" = "$TODAY" ]; then
    DAY_COST=$(jq -r '.cost   // 0' "$DAILY_FILE" 2>/dev/null || echo "0")
    DAY_API=$(jq  -r '.api_ms // 0' "$DAILY_FILE" 2>/dev/null || echo "0")
    DAY_ADD=$(jq  -r '.l_add  // 0' "$DAILY_FILE" 2>/dev/null || echo "0")
    DAY_DEL=$(jq  -r '.l_del  // 0' "$DAILY_FILE" 2>/dev/null || echo "0")
  else
    DAY_COST=0; DAY_API=0; DAY_ADD=0; DAY_DEL=0
  fi
else
  DAY_COST=0; DAY_API=0; DAY_ADD=0; DAY_DEL=0
fi

# Accumulate delta into daily totals
DAY_COST=$(awk  "BEGIN{ printf \"%.6f\", $DAY_COST + $D_COST }")
DAY_API=$(awk   "BEGIN{ print int($DAY_API + $D_API) }")
DAY_ADD=$(( DAY_ADD + D_ADD ))
DAY_DEL=$(( DAY_DEL + D_DEL ))

# Persist state files
printf '{"cost":%s,"api_ms":%s,"l_add":%s,"l_del":%s}\n' \
  "$COST" "$API_MS" "$L_ADD" "$L_DEL" > "$STATE_FILE"
printf '{"date":"%s","cost":%s,"api_ms":%s,"l_add":%s,"l_del":%s}\n' \
  "$TODAY" "$DAY_COST" "$DAY_API" "$DAY_ADD" "$DAY_DEL" > "$DAILY_FILE"

# ── Formatters ────────────────────────────────────────────────
fk()  { [ "$1" -ge 1000 ] && printf "%.1fk" "$(echo "scale=1; $1/1000" | bc)" || echo "$1"; }
fms() { local s=$(( $1 / 1000 )); [ $s -ge 60 ] && echo "$((s/60))m$((s%60))s" || echo "${s}s"; }
fco() { printf "\$%.4f" "$1"; }
fdc() { printf "\$%.2f" "$1"; }  # compact 2dp for deltas

# ── Progress bar ──────────────────────────────────────────────
BW=12; FL=$(( PCT * BW / 100 )); EM=$(( BW - FL ))
BAR=""
[ $FL -gt 0 ] && BAR=$(printf "%${FL}s" | tr ' ' '▓')
[ $EM -gt 0 ] && BAR="${BAR}$(printf "%${EM}s" | tr ' ' '░')"

# ── Build COLORED stat lines ──────────────────────────────────
[ "$PCT" -ge 90 ] && BC="\033[31m" || { [ "$PCT" -ge 70 ] && BC="\033[33m" || BC="\033[32m"; }
Z="\033[0m"; DM="\033[2m"; BD="\033[1m"; CY="\033[36m"; MG="\033[35m"; GR="\033[32m"; YL="\033[33m"; RD="\033[31m"

S1C="${BD}${CY}${MODEL}${Z} ${BC}[${BAR}] ${PCT}%${Z}  ${DM}ctx:${Z}$(fk $USED)/$(fk $MAX)  ${DM}out:${Z}$(fk $OUT)  ${DM}cache r:${Z}$(fk $CACHE_R) ${DM}w:${Z}$(fk $CACHE_W)"
S2C="${DM}cost:${Z}${MG}$(fco $COST)${Z}  ${DM}wall:${Z}$(fms $DUR_MS)  ${DM}api:${Z}$(fms $API_MS)  ${DM}lines:${Z}${GR}+${L_ADD}${Z}${DM}/${RD}-${L_DEL}${Z}"
S3C="  ${DM}Δ${Z} ${YL}$(fdc $D_COST)${Z} ${DM}$(fms $D_API)${Z}  ${GR}+${D_ADD}${Z}${DM}/${RD}-${D_DEL}${Z}${DM} lines  |  today:${Z} ${MG}$(fdc $DAY_COST)${Z} ${DM}$(fms $DAY_API)${Z}  ${GR}+${DAY_ADD}${Z}${DM}/${RD}-${DAY_DEL}${Z}${DM} lines${Z}"

# ── Pixel art fire animation ──────────────────────────────────
DR=140; DG=20;  DB=5
FR=230; FG=50;  FB=0
OR=255; OG=130; OB=0
YR=255; YG=210; YB=0
WR=255; WG=255; WB=180

px() { printf "\033[48;2;%d;%d;%dm  \033[0m" $1 $2 $3; }
ep() { printf "  "; }

fire() {
  local f=$1 r=$2
  case "${f}_${r}" in
    "0_0") ep;  ep;  px $YR $YG $YB; ep;  px $YR $YG $YB; ep;  ep;  ep  ;;
    "0_1") ep;  px $OR $OG $OB; px $YR $YG $YB; px $OR $OG $OB; ep;  px $OR $OG $OB; px $YR $YG $YB; ep  ;;
    "0_2") px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB ;;
    "0_3") px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB ;;
    "1_0") ep;  ep;  ep;  px $YR $YG $YB; ep;  px $WR $WG $WB; ep;  ep  ;;
    "1_1") px $OR $OG $OB; ep;  px $OR $OG $OB; px $YR $YG $YB; ep;  px $OR $OG $OB; ep;  px $OR $OG $OB ;;
    "1_2") px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB ;;
    "1_3") px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB ;;
    "2_0") ep;  px $WR $WG $WB; ep;  ep;  px $YR $YG $YB; ep;  ep;  px $YR $YG $YB ;;
    "2_1") ep;  px $OR $OG $OB; px $YR $YG $YB; ep;  px $OR $OG $OB; ep;  px $OR $OG $OB; ep  ;;
    "2_2") px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB ;;
    "2_3") px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB ;;
    "3_0") px $YR $YG $YB; ep;  ep;  px $WR $WG $WB; ep;  ep;  ep;  px $YR $YG $YB ;;
    "3_1") ep;  px $OR $OG $OB; ep;  px $YR $YG $YB; ep;  px $OR $OG $OB; px $YR $YG $YB; ep  ;;
    "3_2") px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB; px $OR $OG $OB; px $FR $FG $FB ;;
    "3_3") px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB; px $DR $DG $DB ;;
  esac
}

right_line() { fire $1 $2; printf "\n"; }

printf "%b\n" "$S1C"
printf "%b\n" "$S2C"
printf "%b\n" "$S3C"
right_line $F 0
right_line $F 1
right_line $F 2
right_line $F 3

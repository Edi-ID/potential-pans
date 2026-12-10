#!/bin/bash
# ────────────────────────────────────────────────────────
#   ID VPN SCRIPT - SERVICE STATUS ON/OFF MENU (ADDON)
# ────────────────────────────────────────────────────────

SCRIPT_DIR="/etc/vpn-script"
source "$SCRIPT_DIR/lib.sh"

# ─── Helper tampilan Potato (echo/printf biasa, lebar total 58 kolom) ──
PM_C='\033[0;36m'          # cyan  : garis box
PM_G='\033[0;32m'          # hijau : teks utama
PM_O='\033[38;5;208m'      # oranye: angka / nilai penting
PM_Y='\033[1;33m'          # kuning
PM_R='\033[0;31m'          # merah
PM_D='\033[2m'             # redup
PM_B='\033[1m'
PM_N='\033[0m'
PM_W=54                     # lebar isi (di dalam │ ... │)
PM_IND=""                   # indent box

pm_setw() {   # $1 = lebar isi, $2 = indent
  PM_W="$1"; PM_IND="$(printf '%*s' "${2:-0}" '')"
  PM_BAR=""; local i
  for ((i = 0; i < PM_W + 2; i++)); do PM_BAR+="─"; done
}
pm_setw 54 0
pm_top() { printf '%s%b╭%s╮%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }
pm_mid() { printf '%s%b├%s┤%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }
pm_bot() { printf '%s%b╰%s╯%b\n' "$PM_IND" "$PM_C" "$PM_BAR" "$PM_N"; }

pm_len() {    # panjang tampilan (tanpa kode warna)
  local plain
  plain=$(printf '%b' "$1" | sed 's/\x1b\[[0-9;]*m//g')
  printf '%s' "$plain" | LC_ALL=C.UTF-8 wc -m | tr -d ' '
}
pm_raw() {    # satu baris isi yang pasti muat
  local n pad
  n=$(pm_len "$1"); [[ "$n" =~ ^[0-9]+$ ]] || n=0
  pad=$((PM_W - n)); ((pad < 0)) && pad=0
  printf '%s%b│%b %b%*s %b│%b\n' "$PM_IND" "$PM_C" "$PM_N" "$1" "$pad" "" "$PM_C" "$PM_N"
}
pm_line() {   # isi box; terlalu panjang -> dipecah per kata, link/payload dicetak utuh
  local t="$1" n plain l
  n=$(pm_len "$t"); [[ "$n" =~ ^[0-9]+$ ]] || n=0
  if (( n <= PM_W )); then pm_raw "$t"; return; fi
  plain=$(printf '%b' "$t" | sed 's/\x1b\[[0-9;]*m//g')
  if [[ "$plain" == *"://"* || "$plain" == *"[crlf]"* || "$plain" != *" "* ]]; then
    printf '%s %b\n' "$PM_IND" "$t"       # link/payload: tanpa tepi supaya aman disalin
    return
  fi
  while IFS= read -r l; do pm_raw "$l"; done < <(python3 - "$PM_W" "$t" <<'PYW' 2>/dev/null || printf '%s\n' "$t"
import re, sys
w = int(sys.argv[1]); text = sys.argv[2].replace('\\033', '\x1b').replace('\\e', '\x1b')
esc = re.compile(r'\x1b\[[0-9;]*m')
lead = len(text) - len(text.lstrip(' '))
words, out, cur, cl, active = text.strip(' ').split(' '), [], ' ' * lead, lead, ''
for wd in words:
    vis = len(esc.sub('', wd))
    if cl + vis + (1 if cl > lead else 0) > w and cl > lead:
        out.append(cur + '\x1b[0m'); cur, cl = ' ' * lead + active, lead
    cur += (' ' if cl > lead else '') + wd; cl += vis + (1 if cl > lead else 0)
    for m in esc.findall(wd):
        active = '' if m == '\x1b[0m' else m
out.append(cur)
print('\n'.join(out))
PYW
)
}
pm_center() {
  local n padl
  n=$(pm_len "$1"); [[ "$n" =~ ^[0-9]+$ ]] || n=0
  padl=$(( (PM_W - n) / 2 )); ((padl < 0)) && padl=0
  pm_raw "$(printf '%*s' "$padl" '')$1"
}
pm_kv() {     # label nilai [warna]
  local lab val="$2" col="${3:-$PM_O}" max plain
  printf -v lab '%-13s' "$1"
  max=$((PM_W - 15))
  plain=$(printf '%b' "$val" | sed 's/\x1b\[[0-9;]*m//g')
  if [[ "$val" != *$'\033'* && "$val" != *'\033'* ]] && (( ${#plain} > max )); then val="${val:0:$((max - 1))}…"; fi
  pm_line "${PM_G}${lab}${PM_N}: ${col}${val}${PM_N}"
}
pm_dot() { [[ "$1" == "1" ]] && printf '%b●%b' "$PM_G" "$PM_N" || printf '%b○%b' "$PM_R" "$PM_N"; }
pm_num() {    # nomor label [warna]  -> "[NN] label" (nomor oranye, RED/DIM dihormati)
  local col="$PM_O"
  [[ "${3:-}" == "$PM_R" ]] && col="$PM_R"
  [[ "${3:-}" == "$PM_D" ]] && col="$PM_D"
  printf '%b[%s]%b %b%s%b' "$col" "$1" "$PM_N" "$PM_G" "$2" "$PM_N"
}
pm_2col() {   # dua sel (lebar 26 per sel)
  local n1 n2 p1 p2
  n1=$(pm_len "$1"); n2=$(pm_len "$2")
  p1=$((26 - n1)); ((p1 < 1)) && p1=1
  pm_line " ${1}$(printf '%*s' "$p1" '')${2}"
}
pm_dots_st() { [[ "$1" == "1" ]] && printf '%b● RUNNING%b' "$PM_G" "$PM_N" || printf '%b● STOPPED%b' "$PM_R" "$PM_N"; }
pm_prompt() { echo -ne "  ${PM_G}${PM_B}$1${PM_N} : "; }
pm_bar() {    # persen -> bar 8 kotak
  local pct="${1:-0}" f i b=""
  [[ "$pct" =~ ^[0-9]+$ ]] || { printf 'n/a'; return; }
  f=$((pct * 8 / 100)); ((f > 8)) && f=8
  for ((i = 0; i < 8; i++)); do ((i < f)) && b+="#" || b+="."; done
  printf '%s' "$b"
}
pm_item() {   # nomor label [warna-nomor]  -> isi ke $CELL (lebar 26)
  local num="$1" label="$2" col="${3:-$PM_O}" pad
  if [[ -z "$num" ]]; then CELL="$(printf '%26s' '')"; return; fi
  pad=$((26 - ${#num} - 3 - ${#label})); ((pad < 0)) && pad=0
  CELL="$(printf '%b[%s]%b %b%s%b%*s' "$col" "$num" "$PM_N" "$PM_G" "$label" "$PM_N" "$pad" '')"
}
pm_row2() {   # no1 label1 no2 label2 [warna-no1] [warna-no2]
  local c1
  pm_item "$1" "$2" "$5"; c1="$CELL"
  pm_item "$3" "$4" "$6"
  pm_line " ${c1}${CELL}"
}
pm_st() {     # label 1|0 -> "label  RUNNING/STOPPED" (lebar 26)
  local lab="$1" txt col pad
  if [[ "$2" == "1" ]]; then txt="RUNNING"; col="$PM_G"; else txt="STOPPED"; col="$PM_R"; fi
  pad=$((26 - ${#lab} - 9)); ((pad < 0)) && pad=0
  printf '%b%s%b  %b%s%b%*s' "$PM_G" "$lab" "$PM_N" "$col" "$txt" "$PM_N" "$pad" ''
}
pm_section() { pm_mid; pm_line " ${PM_C}${PM_B}$(printf '%s' "$1" | sed 's/^ *//')${PM_N}"; }
pm_head() { clear; pm_top; pm_center "${PM_B}$1${PM_N}"; pm_bot; }


services_header() {
  clear
  pm_top
  pm_center "${PM_B}STATUS LAYANAN (ON/OFF)${PM_N}"
  pm_mid
  pm_line "$(printf " ${PM_G}${PM_B}%-5s %-24s %-12s %s${PM_N}" "NO" "LAYANAN" "STATUS" "INSTALLED")"
  pm_mid

  local i=1
  for svc in "${MANAGED_SERVICES[@]}"; do
    local name=$(service_display_name "$svc")
    local st inst row stpad
    if is_service_installed "$svc"; then
      inst="${PM_G}YA${PM_N}"
      systemctl is-active --quiet "$svc" && st="${PM_G}● ON${PM_N}" || st="${PM_R}● OFF${PM_N}"
    else
      inst="${PM_D}TIDAK${PM_N}"
      st="${PM_D}- N/A -${PM_N}"
    fi
    stpad=$((12 - $(pm_len "$st"))); ((stpad < 1)) && stpad=1
    printf -v row " ${PM_O}[%-2s]${PM_N} ${PM_G}%-24s${PM_N} " "$i" "$name"
    row+="$st$(printf '%*s' "$stpad" '')$inst"
    pm_line "$row"
    ((i++))
  done
  pm_bot
}

services_menu() {
  services_header
  pm_top
  pm_2col "$(pm_num 01 'Start Layanan' "$GREEN")"     "$(pm_num 02 'Stop Layanan' "$RED")"
  pm_2col "$(pm_num 03 'Restart Layanan')"             "$(pm_num 04 'Enable Auto-Start')"
  pm_2col "$(pm_num 05 'Disable Auto-Start')"          ""
  pm_mid
  pm_line "$(pm_num 00 'Kembali ke Menu Utama' "$DIM")"
  pm_bot
  echo ""
  echo -ne "  ${PM_G}${PM_B}[?] Pilih aksi [0-5]${PM_N} : "
  read -r action

  [[ "$action" == "0" ]] && { bash "$SCRIPT_DIR/menu.sh"; return; }
  if [[ ! "$action" =~ ^[1-5]$ ]]; then
    echo -e "  ${RED}[!] Pilihan tidak valid${NC}"; sleep 1; services_menu; return
  fi

  echo ""
  echo -e "  ${WHITE}Pilih layanan (bisa lebih dari satu, pisahkan spasi, atau 'all'):${NC}"
  local i=1
  for svc in "${MANAGED_SERVICES[@]}"; do
    echo -e "    ${YELLOW}[$i]${NC} $(service_display_name "$svc")"
    ((i++))
  done
  echo -ne "  ${WHITE}Pilihan${NC}: "
  read -r picks

  local targets=()
  if [[ "$picks" == "all" ]]; then
    targets=("${MANAGED_SERVICES[@]}")
  else
    for p in $picks; do
      [[ "$p" =~ ^[0-9]+$ ]] && [[ $p -ge 1 && $p -le ${#MANAGED_SERVICES[@]} ]] \
        && targets+=("${MANAGED_SERVICES[$((p-1))]}")
    done
  fi

  if [[ ${#targets[@]} -eq 0 ]]; then
    echo -e "  ${RED}[!] Tidak ada layanan valid dipilih${NC}"; sleep 2; services_menu; return
  fi

  echo ""
  for svc in "${targets[@]}"; do
    if ! is_service_installed "$svc"; then
      echo -e "  ${YELLOW}[!] $(service_display_name "$svc") belum terinstall, dilewati${NC}"
      continue
    fi
    case "$action" in
      1) service_toggle_start "$svc";   echo -e "  ${GREEN}[✓] $(service_display_name "$svc") distart${NC}" ;;
      2) service_toggle_stop "$svc";    echo -e "  ${YELLOW}[✓] $(service_display_name "$svc") dihentikan${NC}" ;;
      3) service_toggle_restart "$svc"; echo -e "  ${GREEN}[✓] $(service_display_name "$svc") direstart${NC}" ;;
      4) systemctl enable "$svc" 2>/dev/null;  echo -e "  ${GREEN}[✓] $(service_display_name "$svc") auto-start diaktifkan${NC}" ;;
      5) systemctl disable "$svc" 2>/dev/null; echo -e "  ${YELLOW}[✓] $(service_display_name "$svc") auto-start dinonaktifkan${NC}" ;;
    esac
  done

  echo ""
  echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r
  services_menu
}

services_menu

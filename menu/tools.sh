#!/bin/bash
# ────────────────────────────────────────────────────────
#   ID VPN SCRIPT - MONITOR & TOOLS (ADDON)
#
#   Lewat menu  : vpn -> "Monitor & Tools"
#   Langsung    : bash tools.sh online | kick-ssh <user>
#                 bash tools.sh speedtest
#                 bash tools.sh vnstat-install | vnstat-show [s|d|m]
#                 bash tools.sh swap-status | swap-on [MB] | swap-off
#                 bash tools.sh tune-on | tune-off | tune-status
#                 bash tools.sh logrotate | logrotate-status
#                 tambahkan -y di belakang untuk lewati konfirmasi
# ────────────────────────────────────────────────────────

SCRIPT_DIR="${VPN_SCRIPT_DIR:-/etc/vpn-script}"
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


SYSCTL_DIR="${SYSCTL_DIR:-/etc/sysctl.d}"
SWAPFILE="${SWAPFILE:-/swapfile-vpn}"
FSTAB="${FSTAB:-/etc/fstab}"
SWAP_SYSCTL="$SYSCTL_DIR/99-vpn-swap.conf"
TUNE_CONF="$SYSCTL_DIR/99-vpn-tune.conf"
TUNE_PREV="${TUNE_PREV:-$SCRIPT_DIR/.tune-prev}"
LOGROTATE_CONF="${LOGROTATE_CONF:-/etc/logrotate.d/vpn-script}"
JOURNALD_CONF="${JOURNALD_CONF:-/etc/systemd/journald.conf.d/vpn-script.conf}"
SPEED_DOWN_URL="${SPEED_DOWN_URL:-https://speed.cloudflare.com/__down?bytes=25000000}"
SPEED_PING_URL="${SPEED_PING_URL:-https://speed.cloudflare.com/__down?bytes=0}"
SPEED_UP_URL="${SPEED_UP_URL:-https://speed.cloudflare.com/__up}"

CLI=0
ASSUME_YES=0

# ─── Helper ────────────────────────────────────────────────
pause() { [[ "$CLI" == "1" ]] && return; echo ""; echo -ne "  ${DIM}Tekan Enter untuk kembali...${NC}"; read -r; }

confirm() {
  [[ "$ASSUME_YES" == "1" ]] && return 0
  echo -ne "  ${WHITE}$1 [y/N]${NC}: "
  read -r a
  [[ "$a" =~ ^[Yy]$ ]]
}

sysctl_get() { sysctl -n "$1" 2>/dev/null; }
default_iface() { ip route show default 2>/dev/null | awk '/default/ {for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}'; }
apt_install() { DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$@" >/dev/null 2>&1; }

# ────────────────────────────────────────────────────────
#  1. USER ONLINE & KICK
# ────────────────────────────────────────────────────────

# ── Dropbear: sesi tunnel (80/443/WS) TIDAK punya proses milik user (anak dropbear tetap root),
#    jadi nama user hanya ada di log login Dropbear: "[PID] Mon DD HH:MM:SS Password auth succeeded for 'user' ..."
#    PID di baris log = PID anak dropbear yang melayani sesi itu. Sesi dianggap aktif selama PID-nya masih hidup.
#    Sumber log: /var/log/dropbear-auth.log (dipasang fix-dropbear-log.sh) atau, jika tidak ada, journal unit dropbear.
DB_AUTHLOG="${DB_AUTHLOG:-/var/log/dropbear-auth.log}"

dropbear_log_stream() {
  local since="$1" f
  if [[ -s "$DB_AUTHLOG" ]]; then
    for f in $(ls -v "$DB_AUTHLOG".[0-9]* 2>/dev/null | tac); do cat "$f" 2>/dev/null; done
    cat "$DB_AUTHLOG" 2>/dev/null
  else
    journalctl -u dropbear -o cat --no-pager ${since:+-S "@$since"} 2>/dev/null
  fi
}

# Keluaran per baris: "user|pid" (sesi terlacak) atau "?|pid" (sesi Dropbear yang namanya tidak diketahui)
dropbear_sessions() {
  local now pid ppid comm et maxet=0
  local -A isdb=() kidet=() seen=()
  local -a rows=()
  now=$(date +%s)
  while read -r pid ppid comm et; do
    [[ "$comm" == dropbear && "$pid" =~ ^[0-9]+$ ]] || continue
    isdb[$pid]=1; rows+=("$pid $ppid ${et:-0}")
  done < <(ps -eo pid=,ppid=,comm=,etimes= 2>/dev/null)
  local r
  for r in "${rows[@]}"; do
    read -r pid ppid et <<< "$r"
    [[ -n "${isdb[$ppid]:-}" ]] || continue          # hanya anak (sesi), bukan induk
    kidet[$pid]="$et"; (( et > maxet )) && maxet=$et
  done
  (( ${#kidet[@]} )) || return 0
  local user t
  while IFS='|' read -r pid user t; do
    [[ -n "${kidet[$pid]:-}" ]] || continue
    seen[$pid]=1; echo "${user}|${pid}"
  done < <(dropbear_log_stream "$(( now - maxet - 30 ))" | awk '
    $1 ~ /^\[[0-9]+\]$/ {
      pid = substr($1, 2, length($1) - 2)
      if (match($0, "auth succeeded for \047[^\047]*\047")) {
        s = substr($0, RSTART, RLENGTH)
        sub("^auth succeeded for \047", "", s); sub("\047$", "", s)
        u[pid] = s; t[pid] = $2 " " $3 " " $4
      } else if (index($0, " Exit ")) { delete u[pid]; delete t[pid] }
    }
    END { for (p in u) print p "|" u[p] "|" t[p] }')
  for pid in "${!kidet[@]}"; do
    [[ -n "${seen[$pid]:-}" ]] || echo "?|${pid}"
  done
}

# PID Dropbear milik satu user. Arg: user, keluaran dropbear_sessions (opsional)
dropbear_user_pids() {
  local user="$1" ds="${2-}"
  [[ -n "$ds" ]] || ds=$(dropbear_sessions)
  { awk -F'|' -v u="$user" '$1==u {print $2}' <<< "$ds"
    pgrep -u "$user" -x dropbear 2>/dev/null; } | sed '/^$/d' | sort -un
}

dropbear_untracked_count() {
  local ds="${1-}"
  [[ -n "$ds" ]] || ds=$(dropbear_sessions)
  awk -F'|' '$1=="?"' <<< "$ds" | sed '/^$/d' | wc -l
}

# Akun SSH yang sedang punya sesi: "user|dropbear|openssh"
ssh_online() {
  local user d o ds
  ds=$(dropbear_sessions)
  while IFS='|' read -r user _; do
    [[ -z "$user" ]] && continue
    d=$(dropbear_user_pids "$user" "$ds" | wc -l)
    o=$(pgrep -u "$user" -x sshd 2>/dev/null | wc -l)
    (( d + o > 0 )) && echo "${user}|${d}|${o}"
  done < <(list_ssh)
}

# Akun Xray yang sedang online: "email|jumlah|sumber|ip1,ip2"
# sumber: stat (Stats API), ip (statsonlineiplist), log (access.log, perkiraan), traffic (hanya aktif/tidak)
xray_online() {
  local json out em n ips probe_user rows
  # 1) Stats API ">>>online" (jumlah IP aktif per user)
  json=$(xray_stat_query ">>>online") || json=""
  if [[ -n "$json" ]]; then
    out=$(echo "$json" | jq -r '.stat[]? | select(.name | startswith("user>>>") and endswith(">>>online"))
      | [(.name | split(">>>")[1]), ((.value // 0) | tonumber)] | join("|")' 2>/dev/null | awk -F'|' '$2 > 0')
    if [[ -n "$out" ]]; then
      while IFS='|' read -r em n; do
        ips=$(get_xray_user_ips "$em" 2>/dev/null | paste -sd, -)
        echo "${em}|${n}|stat|${ips}"
      done <<< "$out"
      return 0
    fi
  fi
  # 2) statsonlineiplist per user, lalu 3) access.log
  probe_user=$({ list_vmess; list_vless; list_trojan; list_ss; } | head -n1 | cut -d'|' -f1)
  if [[ -n "$probe_user" ]] && command -v xray >/dev/null 2>&1 \
     && { timeout 5 xray api statsonlineiplist --server="$XRAY_API_ADDR" -email="$probe_user" 2>/dev/null \
          || timeout 5 xray api statsonlineiplist --server="$XRAY_API_ADDR" "$probe_user" 2>/dev/null; } | jq -e '.name' >/dev/null 2>&1; then
    rows=$(while IFS='|' read -r em _; do
      [[ -z "$em" ]] && continue
      ips=$(get_xray_user_ips "$em" 2>/dev/null)
      n=$(echo "$ips" | grep -c .)
      (( n > 0 )) && echo "${em}|${n}|ip|$(echo "$ips" | paste -sd, -)"
    done < <({ list_vmess; list_vless; list_trojan; list_ss; } | cut -d'|' -f1 | sort -u))
    if [[ -n "$rows" ]]; then echo "$rows"; return 0; fi
  fi
  rows=$(xray_log_ips | cut -d'|' -f1 | sort -u | while read -r em; do
    [[ -z "$em" ]] && continue
    xray_user_active "$em" || continue
    ips=$(xray_log_ips "$em" | xray_group_ips)
    n=$(echo "$ips" | grep -c .)
    (( n > 0 )) && echo "${em}|${n}|log|$(echo "$ips" | paste -sd, -)"
  done)
  if [[ -n "$rows" ]]; then echo "$rows"; return 0; fi
  # Terakhir: akun aktif lewat gerakan trafik; kalau IP-nya diketahui dari log, tampilkan juga
  xray_active_by_traffic | while IFS='|' read -r em n _; do
    ips=$(get_xray_user_ips "$em" 2>/dev/null)
    if [[ -n "$ips" ]]; then echo "${em}|$(echo "$ips" | grep -c .)|log|$(echo "$ips" | paste -sd, -)"
    else echo "${em}|1|traffic|"; fi
  done
}

# Cadangan: statistik "online" bawaan Xray sering kosong (mis. di belakang nginx/CDN).
# Akun dianggap aktif kalau trafiknya bergerak dalam 60 detik terakhir.
# Output: "email|1|traffic". Tidak bisa menghitung jumlah device.
xray_active_by_traffic() {
  local dir="/run/vpn-script" snap cur new now json
  snap="$dir/xray-traffic.snap"
  mkdir -p "$dir" 2>/dev/null || return 0
  json=$(xray_stat_query "user>>>") || return 0
  [[ -z "$json" ]] && return 0
  now=$(date +%s)
  cur=$(mktemp) ; new=$(mktemp)
  echo "$json" | jq -r '.stat[]? | select(.name | test("^user>>>.+>>>traffic>>>(uplink|downlink)$"))
    | [(.name | split(">>>")[1]), ((.value // 0) | tonumber)] | join("|")' 2>/dev/null \
    | awk -F'|' '{t[$1]+=$2} END{for(u in t) print u"|"t[u]}' > "$cur"
  [[ -f "$snap" ]] || : > "$snap"
  awk -F'|' -v now="$now" -v snapf="$snap" 'FILENAME==snapf{pt[$1]=$2; pl[$1]=$3; next}
    {u=$1; t=$2; lc=0
     if (u in pt) { if (t!=pt[u]) lc=now; else lc=pl[u] }
     print u"|"t"|"lc}' "$snap" "$cur" > "$new"
  cat "$new" > "$snap"
  awk -F'|' -v now="$now" '$3>0 && (now-$3)<=60 {print $1"|1|traffic"}' "$new"
  rm -f "$cur" "$new"
}

# Versi mesin-baca untuk panel web: bash tools.sh online-json
online_json() {
  local ssh_j xr_j ov_j user d o n pr real virt
  local ssh_list lim; ssh_list=$(list_ssh)
  ssh_j=$(ssh_online | while IFS='|' read -r user d o; do
            lim=$(echo "$ssh_list" | awk -F'|' -v u="$user" '$1==u {print $5; exit}')
            [[ "$lim" =~ ^[0-9]+$ ]] || lim="${SESSION_LIMIT_DEFAULT:-2}"
            jq -cn --arg u "$user" --argjson d "${d:-0}" --argjson o "${o:-0}" --argjson l "$lim" \
              '{user:$u,dropbear:$d,openssh:$o,devices:($d+$o),limit:$l}'
          done | jq -s '.')
  declare -A PROTO
  while IFS='|' read -r user _; do [[ -n "$user" ]] && PROTO[$user]="${PROTO[$user]:+${PROTO[$user]}/}vmess";  done < <(list_vmess)
  while IFS='|' read -r user _; do [[ -n "$user" ]] && PROTO[$user]="${PROTO[$user]:+${PROTO[$user]}/}vless";  done < <(list_vless)
  while IFS='|' read -r user _; do [[ -n "$user" ]] && PROTO[$user]="${PROTO[$user]:+${PROTO[$user]}/}trojan"; done < <(list_trojan)
  while IFS='|' read -r user _; do [[ -n "$user" ]] && PROTO[$user]="${PROTO[$user]:+${PROTO[$user]}/}ss";     done < <(list_ss)
  xr_j=$(xray_online | while IFS='|' read -r user n src ips; do
           jq -cn --arg u "$user" --arg p "${PROTO[$user]:-?}" --argjson n "${n:-0}" --arg s "${src:-stat}" --arg ips "${ips:-}" \
             '{user:$u,proto:$p,devices:$n,source:$s,ips:($ips|split(",")|map(select(length>0)))}'
         done | jq -s '.')
  ov_j='[]'
  if [[ -f "$SCRIPT_DIR/menu/openvpn.sh" ]]; then
    ov_j=$(bash "$SCRIPT_DIR/menu/openvpn.sh" online 2>/dev/null | while IFS='|' read -r pr user real virt _; do
             [[ -z "$user" ]] && continue
             jq -cn --arg p "$pr" --arg u "$user" --arg r "${real%:*}" --arg v "$virt" '{proto:$p,user:$u,ip:$r,vpn_ip:$v}'
           done | jq -s '.')
  fi
  local ut; ut=$(dropbear_untracked_count); [[ "$ut" =~ ^[0-9]+$ ]] || ut=0
  jq -n --argjson ssh "${ssh_j:-[]}" --argjson xray "${xr_j:-[]}" --argjson ovpn "${ov_j:-[]}" --argjson ut "$ut" \
    '{ok:true, ssh:$ssh, ssh_untracked:$ut, xray:$xray, openvpn:$ovpn,
      total:(([$ssh[]|(.dropbear+.openssh)]|add//0) + ([$xray[]|.devices]|add//0) + ($ovpn|length))}'
}

show_online() {
  local line user d o n total=0 label
  pm_top
  pm_center "${PM_B}DAFTAR USER ONLINE${PM_N}"
  pm_section "SSH (Dropbear / OpenSSH)"
  pm_line "$(printf " ${PM_D}%-19s %-9s %-9s %s${PM_N}" "USER" "DROPBEAR" "OPENSSH" "LIMIT")"
  local ssh_rows; ssh_rows=$(ssh_online)
  if [[ -z "$ssh_rows" ]]; then
    pm_line " ${PM_D}(tidak ada sesi SSH aktif)${PM_N}"
  else
    while IFS='|' read -r user d o; do
      local limit
      limit=$(list_ssh | awk -F'|' -v u="$user" '$1==u {print $5}')
      limit="${limit:-${SESSION_LIMIT_DEFAULT:-2}}"
      pm_line "$(printf " ${PM_G}%-19s${PM_N} ${PM_O}%-9s %-9s %s${PM_N}" "$user" "$d" "$o" "$limit")"
      total=$(( total + d + o ))
    done <<< "$ssh_rows"
  fi
  local ut; ut=$(dropbear_untracked_count)
  if [[ "$ut" =~ ^[0-9]+$ ]] && (( ut > 0 )); then
    pm_line " ${PM_D}+ ${ut} sesi Dropbear tanpa nama (belum login / dimulai sebelum log aktif)${PM_N}"
  fi

  pm_section "Xray (VMess / VLess / Trojan / SS)"
  pm_line "$(printf " ${PM_D}%-19s %-11s %s${PM_N}" "USER" "PROTOKOL" "DEVICE ONLINE")"
  declare -A PROTO
  while IFS='|' read -r user _; do [[ -n "$user" ]] && PROTO[$user]="${PROTO[$user]:+${PROTO[$user]}/}VMess";  done < <(list_vmess)
  while IFS='|' read -r user _; do [[ -n "$user" ]] && PROTO[$user]="${PROTO[$user]:+${PROTO[$user]}/}VLess";  done < <(list_vless)
  while IFS='|' read -r user _; do [[ -n "$user" ]] && PROTO[$user]="${PROTO[$user]:+${PROTO[$user]}/}Trojan"; done < <(list_trojan)
  while IFS='|' read -r user _; do [[ -n "$user" ]] && PROTO[$user]="${PROTO[$user]:+${PROTO[$user]}/}SS";     done < <(list_ss)
  local xr_rows; xr_rows=$(xray_online)
  if [[ -z "$xr_rows" ]]; then
    pm_line " ${PM_D}(tidak ada akun Xray online / Stats API belum aktif)${PM_N}"
  else
    while IFS='|' read -r user n src ips; do
      if [[ "$src" == "traffic" ]]; then label="aktif (trafik bergerak)"
      else label="$n device${ips:+  ($ips)}"; [[ "$src" == "log" ]] && label+="  ~perkiraan"; fi
      pm_line "$(printf " ${PM_G}%-19s${PM_N} ${PM_O}%-11s${PM_N} ${PM_G}%s${PM_N}" "$user" "${PROTO[$user]:-?}" "$label")"
      total=$(( total + n ))
    done <<< "$xr_rows"
  fi

  local OVPN="$SCRIPT_DIR/menu/openvpn.sh"
  if [[ -f "$OVPN" ]] && { systemctl is-active --quiet openvpn-server@vpn-script-tcp 2>/dev/null || systemctl is-active --quiet openvpn-server@vpn-script-udp 2>/dev/null; }; then
    pm_section "OpenVPN (TCP / UDP)"
    pm_line "$(printf " ${PM_D}%-19s %-6s %s${PM_N}" "USER" "PROTO" "IP CLIENT")"
    local ov_rows; ov_rows=$(bash "$OVPN" online 2>/dev/null)
    if [[ -z "$ov_rows" ]]; then
      pm_line " ${PM_D}(tidak ada user OpenVPN online)${PM_N}"
    else
      local pr real
      while IFS='|' read -r pr user real _; do
        [[ -z "$user" ]] && continue
        pm_line "$(printf " ${PM_G}%-19s${PM_N} ${PM_O}%-6s${PM_N} ${PM_G}%s${PM_N}" "$user" "$pr" "${real%:*}")"
        total=$(( total + 1 ))
      done <<< "$ov_rows"
    fi
  fi
  pm_mid
  pm_kv "Total online" "${total} sesi/device"
  pm_bot
}

kick_ssh() {
  local user="$1" d o
  [[ -n "$user" ]] || { echo -e "  ${RED}[GAGAL]${NC} Username kosong."; return 1; }
  # Pengaman: hanya akun yang terdaftar di database script (jangan pernah root/akun sistem).
  if ! list_ssh | cut -d'|' -f1 | grep -qxF "$user"; then
    echo -e "  ${RED}[GAGAL]${NC} '$user' bukan akun SSH terdaftar di script ini."
    return 1
  fi
  local ds pids p ut
  ds=$(dropbear_sessions)
  pids=$(dropbear_user_pids "$user" "$ds")
  d=$(sed '/^$/d' <<< "$pids" | wc -l)
  o=$(pgrep -u "$user" -x sshd 2>/dev/null | wc -l)
  if (( d + o == 0 )); then
    if [[ -f "$SCRIPT_DIR/menu/openvpn.sh" ]] && bash "$SCRIPT_DIR/menu/openvpn.sh" kick "$user" >/dev/null 2>&1; then
      echo -e "  ${GREEN}[OK]${NC} Sesi OpenVPN $user diputus (client bisa auto-reconnect)."
      return 0
    fi
    echo -e "  ${YELLOW}[i]${NC} $user tidak punya sesi aktif."
    ut=$(dropbear_untracked_count "$ds")
    (( ut > 0 )) && echo -e "  ${DIM}Ada $ut sesi Dropbear tanpa nama (dimulai sebelum log login aktif); tidak bisa dipastikan milik siapa.${NC}"
    return 0
  fi
  confirm "Putuskan $d sesi Dropbear + $o sesi OpenSSH milik $user?" || { echo -e "  ${YELLOW}Dibatalkan${NC}"; return 1; }
  for p in $pids; do
    # pastikan PID itu masih proses dropbear sebelum dibunuh
    [[ "$(cat /proc/$p/comm 2>/dev/null)" == dropbear ]] && kill -9 "$p" 2>/dev/null
  done
  pkill -9 -u "$user" -x sshd 2>/dev/null
  echo -e "  ${GREEN}[OK]${NC} Sesi $user diputus (user perlu reconnect)."
  echo -e "  ${DIM}Supaya tidak bisa konek lagi, hapus/ubah akunnya di menu SSH.${NC}"
}

kick_all_xray() {
  echo -e "  ${YELLOW}Perhatian:${NC} Xray tidak punya cara memutus SATU user tanpa restart."
  echo -e "  Ini memutus SEMUA koneksi Xray sebentar (client tersambung ulang otomatis)."
  confirm "Restart Xray sekarang?" || { echo -e "  ${YELLOW}Dibatalkan${NC}"; return 1; }
  systemctl restart xray 2>/dev/null; sleep 1
  systemctl is-active --quiet xray && echo -e "  ${GREEN}[OK]${NC} Xray di-restart." || echo -e "  ${RED}[GAGAL]${NC} Xray tidak jalan, cek: journalctl -u xray -n 20"
}

online_menu() {
  clear
  pm_top
  pm_center "${PM_B}USER ONLINE${PM_N}"
  pm_bot
  show_online
  pm_top
  pm_row2 1 "Putuskan user" 2 "Restart Xray"
  pm_row2 r "Refresh" 0 "Kembali"
  pm_bot
  echo -ne "  ${PM_G}${PM_B}[?] Pilih${PM_N} : "
  read -r c
  case "$c" in
    1) echo -ne "  ${WHITE}Username SSH${NC}: "; read -r u; echo ""; kick_ssh "$u"; pause ;;
    2) echo ""; kick_all_xray; pause ;;
    0) return ;;
  esac
  online_menu
}

# ────────────────────────────────────────────────────────
#  2. SPEEDTEST (tanpa instal apa pun, lewat Cloudflare)
# ────────────────────────────────────────────────────────
mbps() { awk -v b="$1" 'BEGIN { printf "%.1f", b * 8 / 1000000 }'; }

# ── Speedtest by Ookla (CLI resmi); kalau gagal dipasang, pakai uji Cloudflare di bawah ──
OOKLA_VER="${OOKLA_VER:-1.2.0}"
OOKLA_BIN="${OOKLA_BIN:-/usr/local/bin/speedtest}"

ookla_ok() { [[ -x "$OOKLA_BIN" ]] && "$OOKLA_BIN" --version 2>/dev/null | grep -qi ookla; }

ookla_install() {
  ookla_ok && return 0
  local arch tmp
  case "$(uname -m)" in
    x86_64|amd64)  arch="x86_64" ;;
    aarch64|arm64) arch="aarch64" ;;
    armv7l|armhf)  arch="armhf" ;;
    i386|i686)     arch="i386" ;;
    *) return 1 ;;
  esac
  echo -e "  ${CYAN}[*]${NC} Memasang Speedtest by Ookla (sekali saja)..."
  tmp=$(mktemp -d)
  if curl -fsSL --max-time 90 "https://install.speedtest.net/app/cli/ookla-speedtest-${OOKLA_VER}-linux-${arch}.tgz" -o "$tmp/st.tgz" 2>/dev/null \
     && tar -xzf "$tmp/st.tgz" -C "$tmp" speedtest 2>/dev/null && [[ -s "$tmp/speedtest" ]]; then
    install -m 755 "$tmp/speedtest" "$OOKLA_BIN"
  fi
  rm -rf "$tmp"
  ookla_ok && return 0
  # Cadangan: repo apt resmi Ookla (packagecloud)
  if command -v apt-get >/dev/null 2>&1; then
    curl -fsSL --max-time 60 https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh 2>/dev/null | bash >/dev/null 2>&1
    apt_install speedtest
    local b; b=$(command -v speedtest 2>/dev/null)
    [[ -n "$b" && "$b" != "$OOKLA_BIN" ]] && OOKLA_BIN="$b"
  fi
  ookla_ok
}

ookla_run() {
  echo -e "  ${CYAN}[*]${NC} Speedtest by Ookla (server terdekat, hasil tampil langsung)..."
  echo ""
  timeout --foreground 180 "$OOKLA_BIN" --accept-license --accept-gdpr
}

speedtest_run() {
  command -v curl >/dev/null 2>&1 || { echo -e "  ${RED}[GAGAL]${NC} curl belum terpasang."; return 1; }
  if ookla_install && ookla_run; then return 0; fi
  echo -e "  ${YELLOW}[i]${NC} Speedtest Ookla tidak bisa dipakai, beralih ke uji Cloudflare."
  echo ""
  echo -e "  ${CYAN}[*]${NC} Uji kecepatan VPS ke Cloudflare (server terdekat)..."
  echo ""

  local i t sum=0 n=0 ping_ms="gagal"
  for i in 1 2 3; do
    t=$(curl -s -o /dev/null --max-time 8 -w '%{time_connect}' "$SPEED_PING_URL" 2>/dev/null)
    if [[ -n "$t" ]] && awk -v t="$t" 'BEGIN{exit !(t>0)}'; then sum=$(awk -v s="$sum" -v t="$t" 'BEGIN{print s+t}'); n=$((n+1)); fi
  done
  (( n > 0 )) && ping_ms=$(awk -v s="$sum" -v n="$n" 'BEGIN { printf "%.0f ms", s / n * 1000 }')
  pm_top
  pm_center "${PM_B}HASIL SPEEDTEST${PM_N}"
  pm_mid
  pm_kv "Latensi" "${ping_ms}"

  local dl
  dl=$(curl -s -o /dev/null --max-time 40 -w '%{speed_download}' "$SPEED_DOWN_URL" 2>/dev/null)
  if [[ -n "$dl" ]] && awk -v d="$dl" 'BEGIN{exit !(d>0)}'; then
    pm_kv "Download" "$(mbps "$dl") Mbps"
  else
    pm_kv "Download" "gagal" "$PM_R"
  fi

  local ul
  ul=$(head -c 10000000 /dev/zero | curl -s -o /dev/null --max-time 40 -X POST -H 'Content-Type: application/octet-stream' \
        --data-binary @- -w '%{speed_upload}' "$SPEED_UP_URL" 2>/dev/null)
  if [[ -n "$ul" ]] && awk -v d="$ul" 'BEGIN{exit !(d>0)}'; then
    pm_kv "Upload" "$(mbps "$ul") Mbps"
  else
    pm_kv "Upload" "gagal" "$PM_R"
  fi
  pm_mid
  pm_line " ${PM_D}Ini kecepatan VPS ke internet (bukan ke HP Anda). Hasil bisa bervariasi tiap uji; ulangi beberapa kali untuk gambaran akurat.${PM_N}"
  pm_bot
}

# ────────────────────────────────────────────────────────
#  3. TRAFFIC BULANAN (vnstat)
# ────────────────────────────────────────────────────────
vnstat_install() {
  echo -e "  ${CYAN}[*]${NC} Memasang vnstat..."
  if ! command -v vnstat >/dev/null 2>&1; then
    apt-get update -qq >/dev/null 2>&1
    apt_install vnstat || { echo -e "  ${RED}[GAGAL]${NC} apt gagal memasang vnstat."; return 1; }
  fi
  local iface; iface=$(default_iface)
  [[ -z "$iface" ]] && { echo -e "  ${RED}[GAGAL]${NC} Interface jaringan utama tidak terdeteksi."; return 1; }
  systemctl enable vnstat >/dev/null 2>&1
  systemctl restart vnstat 2>/dev/null
  # vnstat 2.x: --add, vnstat 1.x: -u -i
  vnstat -i "$iface" >/dev/null 2>&1 || vnstat --add -i "$iface" >/dev/null 2>&1 || vnstat -u -i "$iface" >/dev/null 2>&1
  systemctl restart vnstat 2>/dev/null
  echo -e "  ${GREEN}[OK]${NC} vnstat aktif untuk interface ${WHITE}$iface${NC}."
  echo -e "  ${DIM}Data mulai dihitung dari sekarang; angka bulanan terisi seiring waktu.${NC}"
}

vnstat_month_line() {
  local iface="$1" o
  vnstat --version 2>/dev/null | grep -q 'vnStat 2' || return 0
  o=$(vnstat -i "$iface" --oneline 2>/dev/null)
  [[ "$o" == 1\;* ]] || return 0
  IFS=';' read -ra f <<< "$o"
  echo -e "  Bulan ini (${f[7]:-?}) : download ${WHITE}${f[8]:-?}${NC} · upload ${WHITE}${f[9]:-?}${NC} · total ${GREEN}${BOLD}${f[10]:-?}${NC}"
}

vnstat_show() {
  command -v vnstat >/dev/null 2>&1 || { echo -e "  ${YELLOW}[i]${NC} vnstat belum terpasang. Pasang dulu (menu Traffic Bulanan -> Pasang)."; return 1; }
  local iface; iface=$(default_iface)
  case "${1:-s}" in
    d) vnstat -d -i "$iface" ;;
    m) vnstat -m -i "$iface" ;;
    l) echo -e "  ${DIM}Tekan Ctrl+C untuk berhenti.${NC}"; vnstat -l -i "$iface" ;;
    *) vnstat_month_line "$iface"; echo ""; vnstat -i "$iface" ;;
  esac
}

vnstat_menu() {
  clear
  pm_top
  pm_center "${WHITE}${BOLD}TRAFFIC BULANAN (vnstat)${NC}"
  pm_mid
  if command -v vnstat >/dev/null 2>&1; then pm_kv "vnstat" "${GREEN}terpasang${NC}"; else pm_kv "vnstat" "${DIM}belum terpasang${NC}"; fi
  pm_kv "Interface" "$(default_iface)"
  pm_mid
  pm_2col "$(pm_num 01 'Pasang / Aktifkan' "$GREEN")" "$(pm_num 02 'Ringkasan')"
  pm_2col "$(pm_num 03 'Harian')"                      "$(pm_num 04 'Bulanan')"
  pm_2col "$(pm_num 05 'Live (Ctrl+C stop)')"          ""
  pm_mid
  pm_line "$(pm_num 00 'Kembali' "$DIM")"
  pm_bot
  echo ""
  echo -ne "  ${PM_G}${PM_B}[?] Pilih [0-5]${PM_N} : "
  read -r c
  case "$c" in
    1) echo ""; vnstat_install; pause ;;
    2) echo ""; vnstat_show s; pause ;;
    3) echo ""; vnstat_show d; pause ;;
    4) echo ""; vnstat_show m; pause ;;
    5) echo ""; vnstat_show l; pause ;;
    0) return ;;
  esac
  vnstat_menu
}

# ────────────────────────────────────────────────────────
#  4. SWAP
# ────────────────────────────────────────────────────────
swap_status() {
  pm_top
  pm_center "${PM_B}MEMORI${PM_N}"
  pm_mid
  local _l
  while IFS= read -r _l; do pm_line " ${PM_G}${_l}${PM_N}"; done < <(free -h | awk '{printf "%-8s %-7s %-7s %-7s\n",$1,$2,$3,$4}')
  pm_mid
  if [[ -n "$(swapon --noheadings --show 2>/dev/null)" ]]; then
    while IFS= read -r _l; do pm_line " ${PM_G}${_l}${PM_N}"; done < <(swapon --show 2>/dev/null | awk '{printf "%-18s %-6s %-6s %s\n",$1,$3,$4,$5}')
  else
    pm_line " ${PM_D}Tidak ada swap aktif.${PM_N}"
  fi
  [[ -f "$SWAPFILE" ]] && pm_line " ${PM_D}Swap buatan menu ini: $SWAPFILE${PM_N}"
  pm_bot
}

swap_make_file() {  # swap_make_file <MB> <metode: fallocate|dd>
  rm -f "$SWAPFILE"
  if [[ "$2" == "fallocate" ]] && command -v fallocate >/dev/null 2>&1 && fallocate -l "${1}M" "$SWAPFILE" 2>/dev/null; then :
  else dd if=/dev/zero of="$SWAPFILE" bs=1M count="$1" status=none 2>/dev/null || return 1; fi
  chmod 600 "$SWAPFILE"
  mkswap -q "$SWAPFILE" >/dev/null 2>&1
}

swap_create() {
  local mb="${1:-1024}"
  [[ "$mb" =~ ^[0-9]+$ ]] && (( mb >= 128 && mb <= 32768 )) || { echo -e "  ${RED}[GAGAL]${NC} Ukuran harus angka 128-32768 (MB)."; return 1; }

  if [[ -f "$SWAPFILE" ]]; then
    echo -e "  ${YELLOW}[i]${NC} Swap buatan menu ini sudah ada ($SWAPFILE). Hapus dulu kalau mau ganti ukuran."
    return 1
  fi
  case "$(systemd-detect-virt -c 2>/dev/null)" in
    openvz|lxc|lxc-libvirt) echo -e "  ${RED}[GAGAL]${NC} VPS container (OpenVZ/LXC) umumnya tidak mengizinkan swap buatan sendiri."; return 1 ;;
  esac
  if [[ -n "$(swapon --noheadings --show 2>/dev/null)" ]]; then
    echo -e "  ${YELLOW}[!]${NC} Sudah ada swap aktif:"; swapon --show 2>/dev/null | sed 's/^/      /'
    confirm "Tetap tambah swap ${mb}MB?" || { echo -e "  ${YELLOW}Dibatalkan${NC}"; return 1; }
  fi

  local free_mb; free_mb=$(df -Pm "$(dirname "$SWAPFILE")" 2>/dev/null | awk 'NR==2 {print $4}')
  if [[ "$free_mb" =~ ^[0-9]+$ ]] && (( free_mb < mb + 512 )); then
    echo -e "  ${RED}[GAGAL]${NC} Disk kosong ${free_mb}MB, kurang untuk swap ${mb}MB (butuh sisa minimal 512MB)."
    return 1
  fi

  echo -e "  ${CYAN}[*]${NC} Membuat swap ${mb}MB..."
  swap_make_file "$mb" fallocate || { rm -f "$SWAPFILE"; echo -e "  ${RED}[GAGAL]${NC} Gagal membuat file swap."; return 1; }
  if ! swapon "$SWAPFILE" 2>/dev/null; then
    # beberapa filesystem menolak file hasil fallocate -> ulangi dengan dd
    swap_make_file "$mb" dd
    swapon "$SWAPFILE" 2>/dev/null || { rm -f "$SWAPFILE"; echo -e "  ${RED}[GAGAL]${NC} Kernel menolak swapon."; return 1; }
  fi

  grep -qE "^$SWAPFILE[[:space:]]" "$FSTAB" 2>/dev/null || echo "$SWAPFILE none swap sw 0 0" >> "$FSTAB"
  mkdir -p "$SYSCTL_DIR"
  printf '# Dibuat oleh menu Monitor & Tools (CHANELOG VPN SCRIPT)\nvm.swappiness=10\n' > "$SWAP_SYSCTL"
  sysctl -w vm.swappiness=10 >/dev/null 2>&1
  echo -e "  ${GREEN}[OK]${NC} Swap ${mb}MB aktif & permanen (swappiness 10: swap dipakai hanya saat RAM mepet)."
}

swap_remove() {
  if [[ ! -f "$SWAPFILE" ]]; then
    echo -e "  ${YELLOW}[i]${NC} Tidak ada swap buatan menu ini ($SWAPFILE). Swap lain tidak disentuh."
    return 0
  fi
  confirm "Hapus swap $SWAPFILE?" || { echo -e "  ${YELLOW}Dibatalkan${NC}"; return 1; }
  swapoff "$SWAPFILE" 2>/dev/null
  sed -i "\|^$SWAPFILE[[:space:]]|d" "$FSTAB" 2>/dev/null
  rm -f "$SWAPFILE" "$SWAP_SYSCTL"
  echo -e "  ${GREEN}[OK]${NC} Swap dihapus."
}

swap_menu() {
  clear
  pm_top
  pm_center "${PM_B}SWAP${PM_N}"
  pm_bot
  swap_status
  pm_top
  pm_row2 01 "Buat 512MB" 02 "Buat 1GB"
  pm_row2 03 "Buat 2GB" 04 "Ukuran lain"
  pm_row2 05 "Hapus swap" 00 "Kembali"
  pm_bot
  echo -ne "  ${PM_G}${PM_B}[?] Pilih [0-5]${PM_N} : "
  read -r c
  case "$c" in
    1) echo ""; swap_create 512;  pause ;;
    2) echo ""; swap_create 1024; pause ;;
    3) echo ""; swap_create 2048; pause ;;
    4) echo -ne "  ${WHITE}Ukuran (MB)${NC}: "; read -r mb; echo ""; swap_create "$mb"; pause ;;
    5) echo ""; swap_remove; pause ;;
    0) return ;;
  esac
  swap_menu
}

# ────────────────────────────────────────────────────────
#  5. TUNING KERNEL (aman, bisa ON/OFF)
# ────────────────────────────────────────────────────────
# "kunci|nilai|mode"  mode: raise = hanya dinaikkan (jangan turunkan nilai yang sudah lebih besar), set = paksa
TUNE_LIST=(
  "fs.file-max|1000000|raise"
  "net.core.somaxconn|4096|raise"
  "net.core.netdev_max_backlog|16384|raise"
  "net.ipv4.tcp_max_syn_backlog|8192|raise"
  "net.ipv4.tcp_fastopen|3|set"
  "net.ipv4.tcp_slow_start_after_idle|0|set"
  "net.ipv4.tcp_tw_reuse|1|set"
  "net.ipv4.ip_local_port_range|10240 65535|set"
  "net.ipv4.tcp_keepalive_time|300|set"
  "net.ipv4.tcp_keepalive_intvl|30|set"
  "net.ipv4.tcp_keepalive_probes|5|set"
)

norm() { tr -s '[:space:]' ' ' <<< "$1" | sed 's/^ //; s/ $//'; }
tune_is_on() { [[ -f "$TUNE_CONF" ]]; }

tune_on() {
  if tune_is_on; then echo -e "  ${YELLOW}[i]${NC} Tuning sudah aktif. Matikan dulu (OFF) kalau mau menerapkan ulang."; return 0; fi
  local item key val mode cur applied=0 total=0
  mkdir -p "$SYSCTL_DIR"
  : > "$TUNE_PREV"
  { echo "# Dibuat oleh menu Monitor & Tools (CHANELOG VPN SCRIPT). Matikan lewat menu Tuning OFF."; } > "$TUNE_CONF"

  for item in "${TUNE_LIST[@]}"; do
    IFS='|' read -r key val mode <<< "$item"
    [[ -e "/proc/sys/${key//.//}" ]] || continue            # kernel/container tidak punya kunci ini
    cur=$(norm "$(sysctl_get "$key")")
    if [[ "$mode" == "raise" && "$cur" =~ ^[0-9]+$ ]] && (( cur >= val )); then continue; fi
    echo "${key}=${cur}" >> "$TUNE_PREV"
    echo "${key} = ${val}" >> "$TUNE_CONF"
    total=$((total+1))
    sysctl -w "${key}=${val}" >/dev/null 2>&1
    [[ "$(norm "$(sysctl_get "$key")")" == "$(norm "$val")" ]] && applied=$((applied+1))
  done

  if (( total == 0 )); then
    rm -f "$TUNE_CONF" "$TUNE_PREV"
    echo -e "  ${YELLOW}[i]${NC} Tidak ada yang perlu diubah (nilai sudah memadai / kernel tidak mengizinkan)."
    return 0
  fi
  echo -e "  ${GREEN}[OK]${NC} Tuning aktif: ${applied}/${total} parameter berhasil diterapkan (permanen setelah reboot)."
  (( applied < total )) && echo -e "  ${DIM}Sisanya ditolak kernel/container, tidak berbahaya.${NC}"
  echo -e "  ${DIM}Termasuk keepalive TCP lebih cepat: sesi 'hantu' (client sudah putus) lebih cepat${NC}"
  echo -e "  ${DIM}terbuang, jadi tidak ikut menghabiskan jatah maxlogin.${NC}"
}

tune_off() {
  if ! tune_is_on; then echo -e "  ${YELLOW}[i]${NC} Tuning memang sedang nonaktif."; return 0; fi
  local line key val n=0
  if [[ -f "$TUNE_PREV" ]]; then
    while IFS= read -r line; do
      [[ -z "$line" ]] && continue
      key="${line%%=*}"; val="${line#*=}"
      sysctl -w "${key}=${val}" >/dev/null 2>&1 && n=$((n+1))
    done < "$TUNE_PREV"
  fi
  rm -f "$TUNE_CONF" "$TUNE_PREV"
  echo -e "  ${GREEN}[OK]${NC} Tuning dimatikan, ${n} parameter dikembalikan ke nilai sebelumnya."
}

tune_status() {
  pm_top
  pm_center "${PM_B}TUNING KERNEL${PM_N}"
  pm_mid
  if tune_is_on; then pm_kv "Tuning kernel" "AKTIF" "$PM_G"; else pm_kv "Tuning kernel" "NONAKTIF" "$PM_R"; fi
  pm_mid
  local item key val mode
  for item in "${TUNE_LIST[@]}"; do
    IFS='|' read -r key val mode <<< "$item"
    [[ -e "/proc/sys/${key//.//}" ]] || continue
    pm_line "$(printf " ${PM_G}%-34s${PM_N} ${PM_O}%s${PM_N}" "$key" "$(norm "$(sysctl_get "$key")")")"
  done
  pm_bot
}

# ────────────────────────────────────────────────────────
#  6. ROTASI LOG
# ────────────────────────────────────────────────────────
logrotate_apply() {
  echo -e "  ${CYAN}[*]${NC} Memasang rotasi log..."
  if ! command -v logrotate >/dev/null 2>&1; then
    apt-get update -qq >/dev/null 2>&1
    apt_install logrotate || { echo -e "  ${RED}[GAGAL]${NC} apt gagal memasang logrotate."; return 1; }
  fi
  mkdir -p "$(dirname "$LOGROTATE_CONF")"
  cat > "$LOGROTATE_CONF" <<'EOF'
# Dibuat oleh CHANELOG VPN SCRIPT: log daemon limiter & Xray dirotasi supaya disk tidak penuh.
/var/log/vpn-*.log /var/log/xray/*.log {
    su root root
    weekly
    rotate 4
    maxsize 20M
    missingok
    notifempty
    compress
    delaycompress
    copytruncate
}
EOF
  if ! logrotate -d "$LOGROTATE_CONF" >/dev/null 2>&1; then
    rm -f "$LOGROTATE_CONF"
    echo -e "  ${RED}[GAGAL]${NC} Konfigurasi logrotate tidak valid, dibatalkan."
    return 1
  fi
  echo -e "  ${GREEN}[OK]${NC} Log /var/log/vpn-*.log & /var/log/xray/*.log dirotasi mingguan / saat > 20MB (simpan 4)."

  mkdir -p "$(dirname "$JOURNALD_CONF")" 2>/dev/null
  if printf '# Dibuat oleh CHANELOG VPN SCRIPT\n[Journal]\nSystemMaxUse=200M\n' > "$JOURNALD_CONF" 2>/dev/null; then
    systemctl restart systemd-journald 2>/dev/null
    echo -e "  ${GREEN}[OK]${NC} Journal systemd dibatasi maksimal 200MB."
  fi
}

logrotate_status() {
  pm_top
  pm_center "${PM_B}ROTASI LOG${PM_N}"
  pm_mid
  if [[ -f "$LOGROTATE_CONF" ]]; then pm_kv "Rotasi log" "terpasang" "$PM_G"; else pm_kv "Rotasi log" "belum terpasang" "$PM_R"; fi
  [[ -f "$JOURNALD_CONF" ]] && pm_kv "Batas journal" "200MB" "$PM_G" || pm_kv "Batas journal" "bawaan sistem" "$PM_D"
  pm_section "Ukuran log saat ini"
  local f found=0
  for f in /var/log/vpn-*.log /var/log/xray/*.log; do
    [[ -f "$f" ]] || continue
    found=1; pm_line "$(printf " ${PM_G}%-38s${PM_N} ${PM_O}%s${PM_N}" "$f" "$(du -h "$f" | cut -f1)")"
  done
  (( found )) || pm_line " ${PM_D}(belum ada file log)${PM_N}"
  command -v journalctl >/dev/null 2>&1 && pm_kv "Journal" "$(journalctl --disk-usage 2>/dev/null | sed 's/Archived and active journals take up //; s/ in the file system.//; s/\.$//')"
  pm_bot
}

# ────────────────────────────────────────────────────────
#  MENU UTAMA TOOLS
# ────────────────────────────────────────────────────────
run_action() { echo ""; "$@"; pause; }

tools_menu() {
  local tune_b="${DIM}nonaktif${NC}" swap_b="${DIM}tidak ada${NC}" lr_b="${DIM}belum${NC}" vn_b="${DIM}belum${NC}"
  tune_is_on && tune_b="${GREEN}aktif${NC}"
  [[ -n "$(swapon --noheadings --show 2>/dev/null)" ]] && swap_b="${GREEN}aktif${NC}"
  [[ -f "$LOGROTATE_CONF" ]] && lr_b="${GREEN}terpasang${NC}"
  command -v vnstat >/dev/null 2>&1 && vn_b="${GREEN}terpasang${NC}"

  clear
  pm_top
  pm_center "${WHITE}${BOLD}MONITOR & TOOLS${NC}"
  pm_mid
  pm_2col "$(pm_kv_short 'Swap' "$swap_b")"  "$(pm_kv_short 'Tuning' "$tune_b")"
  pm_2col "$(pm_kv_short 'vnstat' "$vn_b")"  "$(pm_kv_short 'Rotasi log' "$lr_b")"
  pm_mid
  pm_2col "$(pm_num 01 'User Online & Kick')"  "$(pm_num 02 'Speedtest (Ookla)')"
  pm_2col "$(pm_num 03 'Traffic Bulanan')"     "$(pm_num 04 'Swap')"
  pm_2col "$(pm_num 05 'Tuning Kernel ON')"    "$(pm_num 06 'Tuning Kernel OFF')"
  pm_2col "$(pm_num 07 'Pasang Rotasi Log')"   "$(pm_num 08 'Status Log & Tuning')"
  pm_mid
  pm_line "$(pm_num 00 'Kembali ke Menu Utama' "$DIM")"
  pm_bot
  echo ""
  echo -ne "${PM_G}${PM_B}[?] Pilih menu [0-8]${PM_N} : "
  read -r choice

  case "$choice" in
    1) online_menu ;;
    2) run_action speedtest_run ;;
    3) vnstat_menu ;;
    4) swap_menu ;;
    5) run_action tune_on ;;
    6) run_action tune_off ;;
    7) run_action logrotate_apply ;;
    8) echo ""; tune_status; echo ""; logrotate_status; pause ;;
    0) bash "$SCRIPT_DIR/menu.sh"; return ;;
    *) echo -e "  ${RED}[!] Pilihan tidak valid${NC}"; sleep 1 ;;
  esac
  tools_menu
}

pm_kv_short() { echo -e "${YELLOW}$1${NC}: $2"; }

# ─── Entry point ───────────────────────────────────────────
if [[ -n "$1" ]]; then
  CLI=1
  for a in "$@"; do [[ "$a" == "-y" ]] && ASSUME_YES=1; done
  case "$1" in
    online)           show_online ;;
    online-json)      online_json ;;
    kick-ssh)         kick_ssh "$2" ;;
    speedtest)        speedtest_run ;;
    vnstat-install)   vnstat_install ;;
    vnstat-show)      vnstat_show "$2" ;;
    swap-status)      swap_status ;;
    swap-on)          swap_create "${2:-1024}" ;;
    swap-off)         swap_remove ;;
    tune-on)          tune_on ;;
    tune-off)         tune_off ;;
    tune-status)      tune_status ;;
    logrotate)        logrotate_apply ;;
    logrotate-status) logrotate_status ;;
    *) echo "Pemakaian: bash $0 [online|online-json|kick-ssh USER|speedtest|vnstat-install|vnstat-show [s|d|m]|swap-status|swap-on [MB]|swap-off|tune-on|tune-off|tune-status|logrotate|logrotate-status] [-y]"; exit 1 ;;
  esac
  exit $?
fi

tools_menu

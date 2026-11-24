#!/bin/bash
# RetroTerm sysmon data for macOS - prints one JSON object.
# CPU (1 s sample), memory, uptime, and every mounted volume: the internal
# disk plus anything under /Volumes (USB / external / network), so drives
# appear when plugged in and vanish when ejected.
export LC_ALL=C

cpu=$(top -l 2 -n 0 -s 1 2>/dev/null | awk '/CPU usage/ {idle=$7} END {gsub("%","",idle); if (idle=="") idle=100; printf "%.1f", 100-idle}')

pagesize=$(sysctl -n hw.pagesize)
memtotal=$(sysctl -n hw.memsize)
memused=$(vm_stat | awk -v ps="$pagesize" '
  /Pages active/                 {gsub("\\.","",$3); a=$3}
  /Pages wired down/             {gsub("\\.","",$4); w=$4}
  /Pages occupied by compressor/ {gsub("\\.","",$5); c=$5}
  END {printf "%.0f", (a+w+c)*ps}')

boot=$(sysctl -n kern.boottime | awk -F'[ ,]+' '{print $4}')
uptime=$(( $(date +%s) - boot ))

# filesystem type per mount point (to tag network shares)
mounts=$(mount)

printf '{"cpu":%s,"memUsed":%s,"memTotal":%s,"uptime":%s,"drives":[' "${cpu:-0}" "${memused:-0}" "${memtotal:-0}" "$uptime"
first=1
while read -r fs blocks used avail cap mnt; do
  case "$mnt" in
    /System/Volumes/Data) ;;                       # internal disk (user data volume)
    /Volumes/*) ;;                                 # external / USB / network / disk images
    *) continue ;;
  esac
  case "$mnt" in
    /Volumes/Recovery|/Volumes/Preboot|/Volumes/VM|/Volumes/Update|*/.timemachine/*|*com.apple.TimeMachine*) continue ;;
  esac
  [ "${blocks:-0}" -gt 0 ] 2>/dev/null || continue
  tag=""
  if [ "$mnt" != "/System/Volumes/Data" ]; then
    fstype=$(printf '%s\n' "$mounts" | awk -v m="$mnt" 'index($0, " on " m " (") {s=$0; sub(/.* \(/, "", s); sub(/[,)].*/, "", s); print s; exit}')
    case "$fstype" in
      smbfs|afpfs|nfs|webdav|ftp) tag="NET" ;;
      *) tag="EXT" ;;
    esac
  fi
  name=$(basename "$mnt" | tr -d '"\\' | tr '[:lower:]' '[:upper:]')
  [ $first -eq 1 ] || printf ','
  first=0
  printf '{"name":"%s","mount":"%s","free":%s,"total":%s,"tag":"%s"}' \
    "$name" "$(printf '%s' "$mnt" | sed 's/["\\]/\\&/g')" "$((avail * 1024))" "$((blocks * 1024))" "$tag"
done < <(df -k -P 2>/dev/null | tail -n +2)
printf ']}\n'

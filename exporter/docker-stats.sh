#!/bin/sh
# Collects per-container CPU and memory from the Docker CLI and writes them as
# a Prometheus textfile. node-exporter picks the file up with its textfile
# collector; cAdvisor cannot be used here because this Docker install keeps
# images in the containerd snapshotter, which cAdvisor cannot map to container
# names.
set -u

OUT="${OUT:-/textfile/docker_stats.prom}"
INTERVAL="${INTERVAL:-15}"
TMP="$OUT.tmp"

# "14.08MiB" -> bytes
to_bytes() {
  awk -v v="$1" 'BEGIN {
    unit["B"]=1; unit["KiB"]=1024; unit["MiB"]=1048576
    unit["GiB"]=1073741824; unit["TiB"]=1099511627776
    suffix=v; gsub(/[0-9.]/, "", suffix); if (suffix == "") suffix="B"
    printf "%.0f", (v+0) * unit[suffix]
  }'
}

while true; do
  : > "$TMP"

  docker stats --no-stream --format '{{.Name}}|{{.CPUPerc}}|{{.MemUsage}}' 2>/dev/null |
  while IFS='|' read -r name cpu mem; do
    [ -n "$name" ] || continue
    used=${mem%% / *}
    limit=${mem##* / }
    printf 'container_cpu_percent{name="%s"} %s\n' "$name" "${cpu%\%}" >> "$TMP"
    printf 'container_memory_used_bytes{name="%s"} %s\n' "$name" "$(to_bytes "$used")" >> "$TMP"
    printf 'container_memory_limit_bytes{name="%s"} %s\n' "$name" "$(to_bytes "$limit")" >> "$TMP"
    printf 'container_up{name="%s"} 1\n' "$name" >> "$TMP"
  done

  docker ps -q 2>/dev/null |
  while read -r id; do
    info=$(docker inspect -f '{{.Name}}|{{.RestartCount}}|{{.State.Status}}' "$id" 2>/dev/null) || continue
    name=${info%%|*}
    rest=${info#*|}
    restarts=${rest%%|*}
    state=${rest#*|}
    name=${name#/}
    printf 'container_restart_count{name="%s"} %s\n' "$name" "$restarts" >> "$TMP"
    printf 'container_started{name="%s",state="%s"} 1\n' "$name" "$state" >> "$TMP"
  done

  mv "$TMP" "$OUT"
  sleep "$INTERVAL"
done
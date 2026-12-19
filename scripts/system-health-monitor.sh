#!/usr/bin/env bash

set -u

CPU_THRESHOLD=${CPU_THRESHOLD:-80}
MEMORY_THRESHOLD=${MEMORY_THRESHOLD:-80}
DISK_THRESHOLD=${DISK_THRESHOLD:-80}
PROCESS_THRESHOLD=${PROCESS_THRESHOLD:-300}
SAMPLE_INTERVAL=${SAMPLE_INTERVAL:-1}
ALERT_LOG=${ALERT_LOG:-}

usage() {
    echo "Usage: CPU_THRESHOLD=80 MEMORY_THRESHOLD=80 DISK_THRESHOLD=80 PROCESS_THRESHOLD=300 SAMPLE_INTERVAL=1 ALERT_LOG=/path/to/log $0" >&2
}

valid_number() {
    awk -v value="$1" 'BEGIN { exit !(value ~ /^[0-9]+([.][0-9]+)?$/) }'
}

valid_percent_threshold() {
    valid_number "$1" && awk -v value="$1" 'BEGIN { exit !(value >= 0 && value <= 100) }'
}

for threshold in "$CPU_THRESHOLD" "$MEMORY_THRESHOLD" "$DISK_THRESHOLD"; do
    if ! valid_percent_threshold "$threshold"; then
        echo "CPU, memory, and disk thresholds must be numbers between 0 and 100." >&2
        usage
        exit 2
    fi
done

if ! [[ "$PROCESS_THRESHOLD" =~ ^[0-9]+$ ]] || ! [[ "$SAMPLE_INTERVAL" =~ ^[1-9][0-9]*$ ]]; then
    echo "Process threshold must be a non-negative integer and sample interval a positive integer." >&2
    usage
    exit 2
fi

cpu_sample() {
    awk '/^cpu / {
        total = 0
        for (i = 2; i <= NF; i++) total += $i
        print total, $5 + $6
        exit
    }' /proc/stat
}

read -r total_before idle_before < <(cpu_sample)
sleep "$SAMPLE_INTERVAL"
read -r total_after idle_after < <(cpu_sample)

cpu_usage=$(awk -v before="$total_before" -v after="$total_after" \
    -v idle_before="$idle_before" -v idle_after="$idle_after" \
    'BEGIN {
        total_delta = after - before
        idle_delta = idle_after - idle_before
        if (total_delta <= 0) print "0.0"
        else printf "%.1f", 100 * (total_delta - idle_delta) / total_delta
    }')
memory_usage=$(awk '
    /^MemTotal:/ { total = $2 }
    /^MemAvailable:/ { available = $2 }
    END {
        if (!total) exit 1
        printf "%.1f", 100 * (total - available) / total
    }' /proc/meminfo) || {
        echo "Unable to read memory usage from /proc/meminfo." >&2
        exit 1
    }
disk_usage=$(df -P / | awk 'NR == 2 { sub(/%$/, "", $5); print $5 }')
process_count=$(ps -e --no-headers | wc -l | tr -d ' ')

if ! [[ "$disk_usage" =~ ^[0-9]+$ ]] || ! [[ "$process_count" =~ ^[0-9]+$ ]]; then
    echo "Unable to read disk usage or process count." >&2
    exit 1
fi

printf 'CPU: %s%% | Memory: %s%% | Disk (/): %s%% | Processes: %s\n' \
    "$cpu_usage" "$memory_usage" "$disk_usage" "$process_count"

has_alert=0
report_alert() {
    local message="ALERT: $1"
    if [[ -n "$ALERT_LOG" ]]; then
        if ! printf '%s\n' "$message" | tee -a "$ALERT_LOG" >&2; then
            echo "Unable to write alert to $ALERT_LOG." >&2
            exit 1
        fi
    else
        printf '%s\n' "$message" >&2
    fi
    has_alert=1
}

if awk -v value="$cpu_usage" -v limit="$CPU_THRESHOLD" 'BEGIN { exit !(value > limit) }'; then
    report_alert "CPU usage ${cpu_usage}% exceeds ${CPU_THRESHOLD}%."
fi
if awk -v value="$memory_usage" -v limit="$MEMORY_THRESHOLD" 'BEGIN { exit !(value > limit) }'; then
    report_alert "Memory usage ${memory_usage}% exceeds ${MEMORY_THRESHOLD}%."
fi
if awk -v value="$disk_usage" -v limit="$DISK_THRESHOLD" 'BEGIN { exit !(value > limit) }'; then
    report_alert "Disk usage ${disk_usage}% exceeds ${DISK_THRESHOLD}%."
fi
if awk -v value="$process_count" -v limit="$PROCESS_THRESHOLD" 'BEGIN { exit !(value > limit) }'; then
    report_alert "Running process count ${process_count} exceeds ${PROCESS_THRESHOLD}."
fi

exit "$has_alert"

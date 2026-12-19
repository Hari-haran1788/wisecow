#!/usr/bin/env bash

set -u

if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "Usage: $0 <http-or-https-url> [timeout-seconds]" >&2
    exit 2
fi

url=$1
timeout=${2:-10}

if ! [[ "$url" =~ ^https?:// ]]; then
    echo "URL must use http:// or https://." >&2
    exit 2
fi

if ! [[ "$timeout" =~ ^[1-9][0-9]*$ ]]; then
    echo "Timeout must be a positive integer number of seconds." >&2
    exit 2
fi

if ! command -v curl >/dev/null 2>&1; then
    echo "curl is required but was not found." >&2
    exit 2
fi

http_status=$(curl --location --max-time "$timeout" --silent --show-error \
    --output /dev/null --write-out '%{http_code}' "$url")
curl_status=$?

if (( curl_status == 0 )) && [[ "$http_status" =~ ^2[0-9][0-9]$ ]]; then
    printf 'UP: %s returned HTTP %s.\n' "$url" "$http_status"
    exit 0
fi

if [[ ! "$http_status" =~ ^[0-9]{3}$ ]]; then
    http_status=000
fi
printf 'DOWN: %s did not return a successful HTTP status (HTTP %s).\n' "$url" "$http_status" >&2
exit 1

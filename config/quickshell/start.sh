#!/bin/sh
# Start the shell in the background, or the config given with -p, once.
# Its allocator, jemalloc, would keep ~150 MB more: an arena per thread, each in
# huge pages it hardly fills, and pages freed by a thread which then sleeps.
# It runs as `quickshell`, not `qs`: CachyOS's ananicy rules renice `qs` to 10
# like a background service, and every key press would wait behind real work.
export MALLOC_CONF=thp:never,narenas:2,dirty_decay_ms:1000
exec quickshell -n -d "$@"

#!/bin/zsh
# Peak memory (sum of RSS, MB) of an app's whole process tree during its
# self-test, sampled every 0.5s. WebKit helpers are launchd children, so they
# are found as WebKit processes that did not exist before launch.
exe="$1"
before=$(pgrep -f 'com.apple.WebKit' | sort)
tmp=$(mktemp -d)
FLOWER_SMOKE_TEST=1 FLOWER_SMOKE_RESULT=$tmp/r.json FLOWER_ARCHIVE_DIR=$tmp/a "$exe" >/dev/null 2>&1 &
pid=$!
peak=0; procs=0
for i in {1..40}; do
  kill -0 $pid 2>/dev/null || break
  kids=$(pgrep -P $pid; for c in $(pgrep -P $pid); do pgrep -P $c; done)
  webkit=$(comm -13 <(echo "$before") <(pgrep -f 'com.apple.WebKit' | sort))
  all=$(echo "$pid $kids $webkit" | tr ' ' '\n' | grep -v '^$' | sort -u)
  mb=$(ps -o rss= -p $(echo $all | tr '\n' ',' | sed 's/,$//') 2>/dev/null | awk '{s+=$1} END {printf "%d", s/1024}')
  n=$(echo "$all" | wc -l | tr -d ' ')
  (( mb > peak )) && { peak=$mb; procs=$n; }
  sleep 0.5
done
wait $pid 2>/dev/null
echo "peak ${peak} MB across ${procs} processes; result: $(head -c 120 $tmp/r.json 2>/dev/null)"
rm -rf $tmp

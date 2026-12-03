#!/bin/sh
# Start the local tracker with a throwaway key, sync the reports twice, and check the second pass files nothing new.
set -e; cd "$(dirname "$0")/.."; PY=${PY:-python3}; PORT=${PORT:-5193}
export TRACKER_KEY="local-$(head -c8 /dev/urandom | od -An -tx1 | tr -d ' \n')" TRACKER_URL="http://127.0.0.1:$PORT/graphql"
$PY mock_linear.py $PORT >/tmp/mock_linear.log 2>&1 & S=$!; trap 'kill $S' EXIT
for i in $(seq 30); do curl -s -o /dev/null "http://127.0.0.1:$PORT/graphql" -X POST -H 'Content-Type: application/json' -d '{}' && break; sleep 0.3; done
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{"query":"{ teams { nodes { id } } }"}' "$TRACKER_URL")
echo "no key -> $code"; [ "$code" = 401 ]
echo "--- first sync"; $PY triage_sync.py reports.json | tee /tmp/sync1.json
echo "--- second sync (same reports)"; $PY triage_sync.py reports.json | tee /tmp/sync2.json
$PY - <<'PY'
import json; a, b = json.load(open("/tmp/sync1.json")), json.load(open("/tmp/sync2.json"))
created = [x for x in a if x["result"].startswith("created")]
assert len(created) == 5, a
assert sum(x["result"].startswith("duplicate") for x in a) == 1      # whitespace-only repeat in the same batch
assert not any(x["result"].startswith("created") for x in b)          # rerun files nothing new
assert sum(x["result"].startswith("held") for x in a) == 1
print("LINEAR SYNC OK: created", len(created), "dup 1 held 1; rerun created 0")
PY

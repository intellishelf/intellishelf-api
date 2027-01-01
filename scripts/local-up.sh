#!/usr/bin/env bash
# Start the local database and blob storage (MongoDB + Azurite) and wait until both are ready.
# Works on a developer machine and in a cloud VM. Safe to run again.
# Stop with: docker compose stop mongodb azurite
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

docker_log="${TMPDIR:-/tmp}/dockerd.log"

fail() {
  echo "local-up: $*" >&2
  exit 1
}

start_dockerd() {
  # Only a bare Linux VM running as root gets its own daemon. Elsewhere Docker belongs to the user.
  if [[ "$(uname -s)" != Linux || "$(id -u)" != 0 ]] || ! command -v dockerd >/dev/null; then
    fail "Docker isn't running. Start it and run this script again."
  fi

  if ! pgrep -x dockerd >/dev/null; then
    # A restarted VM can keep these files from the previous daemon, and dockerd won't start over them.
    rm -f /var/run/docker.pid /var/run/docker.sock
    echo "Starting dockerd (log: $docker_log)"
    nohup dockerd >"$docker_log" 2>&1 </dev/null &
  fi

  for _ in $(seq 1 30); do
    docker info >/dev/null 2>&1 && return
    sleep 1
  done
  tail -n 20 "$docker_log" >&2 || true
  fail "dockerd didn't become ready in 30 seconds."
}

command -v docker >/dev/null || fail "Docker isn't installed."
docker info >/dev/null 2>&1 || start_dockerd

# --wait blocks until MongoDB's built-in health check passes, not just until its port opens.
if ! docker compose up -d --wait --wait-timeout 120 mongodb azurite; then
  docker compose ps -a mongodb azurite >&2
  docker compose logs --tail 20 mongodb azurite >&2
  fail "MongoDB and Azurite didn't start."
fi

# Azurite has no health check. Any HTTP answer, even an error status, means that it is serving.
for _ in $(seq 1 30); do
  if curl -s -o /dev/null --noproxy localhost http://localhost:10000/; then
    echo "Ready: MongoDB on localhost:27017, Azurite blobs on localhost:10000"
    exit 0
  fi
  sleep 1
done
fail "Azurite didn't answer on localhost:10000."

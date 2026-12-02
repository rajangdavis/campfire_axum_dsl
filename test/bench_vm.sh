# shellcheck shell=bash
# GCP VM helper for the Linux head-to-head benchmark (bench-linux.sh), mirroring test/parity_vm.sh so you never
# need to copy-paste commands into tmux. Run from your Mac shell where gcloud is authenticated.
#
# Source this from your shell:  source test/bench_vm.sh
#
#   bvm-up              create the VM (c3-standard-22, SMT off, 11 physical cores, fits 24-vCPU per-family quota)
#   bvm-sync            pack local axum_dsl, campfire_axum_dsl, r2r-core and r2r-laws, upload & prep ~/bench
#   bvm-run [APPS]      start bench-linux.sh in background tmux (default APPS=rust,axum-dsl; CPUS=3-6 CLIENT_CPUS=7-10)
#   bvm-status          show VM state and tail of ~/bench.log
#   bvm-logs            follow ~/bench.log on the VM
#   bvm-wait            block until the tmux bench session finishes
#   bvm-fetch           pack & copy results back into $CAMPFIRE_PROJECTS/results/ and print both summary tables
#   bvm-delete          delete the VM immediately (stops compute & disk billing)
#   bvm-all [APPS]      full hands-off run: up -> sync -> run -> wait -> fetch -> delete
#
# Set BENCH_PROJECT (or GCP_PROJECT) to your Google Cloud project ID.
# Override CAMPFIRE_PROJECTS, BENCH_VM, BENCH_ZONE, BENCH_MACHINE, BENCH_CPUS or BENCH_CLIENT_CPUS if they differ.

_bvm_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
CAMPFIRE_PROJECTS="${CAMPFIRE_PROJECTS:-$(cd "$_bvm_dir/../.." && pwd)}"
BENCH_VM="${BENCH_VM:-campfire-bench}"
BENCH_PROJECT="${BENCH_PROJECT:-${GCP_PROJECT:-}}"
BENCH_ZONE="${BENCH_ZONE:-us-central1-a}"
BENCH_MACHINE="${BENCH_MACHINE:-c3-standard-22}"
BENCH_CPUS="${BENCH_CPUS:-3-6}"
BENCH_CLIENT_CPUS="${BENCH_CLIENT_CPUS:-7-10}"

_bvm_gc() {
  local project="${BENCH_PROJECT:-${GCP_PROJECT:?set BENCH_PROJECT or GCP_PROJECT}}"
  gcloud --project "$project" "$@"
}
_bvm_ssh() { _bvm_gc compute ssh "$BENCH_VM" --zone "$BENCH_ZONE" --command "$1"; }
_bvm_state() { _bvm_gc compute instances describe "$BENCH_VM" --zone "$BENCH_ZONE" --format='value(status)' 2>/dev/null || echo MISSING; }

bvm-up() {
  case "$(_bvm_state)" in
    MISSING)
      _bvm_gc compute instances create "$BENCH_VM" --zone "$BENCH_ZONE" \
        --machine-type "$BENCH_MACHINE" --threads-per-core=1 \
        --image-family ubuntu-2404-lts-amd64 --image-project ubuntu-os-cloud \
        --boot-disk-size 60GB --boot-disk-type pd-balanced >/dev/null || return 1
      echo "bvm: created $BENCH_VM ($BENCH_MACHINE, SMT off)"
      ;;
    TERMINATED | STOPPED | SUSPENDED)
      _bvm_gc compute instances start "$BENCH_VM" --zone "$BENCH_ZONE" >/dev/null || return 1
      echo "bvm: started $BENCH_VM"
      ;;
    *) echo "bvm: $BENCH_VM is $(_bvm_state)" ;;
  esac
  local i
  for i in $(seq 1 30); do _bvm_ssh true >/dev/null 2>&1 && break; sleep 5; done
  _bvm_ssh true >/dev/null 2>&1 || { echo "bvm: $BENCH_VM does not answer ssh"; return 1; }
  echo "bvm: $BENCH_VM is reachable"
}

bvm-sync() {
  local tarball
  tarball=$(mktemp "${TMPDIR:-/tmp}/campfire-bench-sync.XXXXXX.tgz")
  COPYFILE_DISABLE=1 tar -C "$CAMPFIRE_PROJECTS" \
    --exclude='*/target' --exclude='*/build' --exclude='*.gem' \
    --exclude='campfire_axum_dsl/test/parity-seed' \
    --exclude='campfire_axum_dsl/test/parity-out' \
    -czf "$tarball" axum_dsl campfire_axum_dsl r2r-core r2r-laws && \
    _bvm_gc compute scp "$tarball" "$BENCH_VM:~/campfire-local.tgz" --zone "$BENCH_ZONE" >/dev/null
  local rc=$?
  rm -f "$tarball"
  [ $rc = 0 ] || return $rc
  _bvm_ssh 'set -e
    mkdir -p ~/bench
    rm -rf ~/bench/axum_dsl ~/bench/campfire_axum_dsl ~/bench/r2r-core ~/bench/r2r-laws
    tar -xzf ~/campfire-local.tgz -C ~/bench
    mkdir -p ~/bench/axum_dsl/.git ~/bench/r2r-core/.git ~/bench/r2r-laws/.git
    (cd ~/bench/campfire_axum_dsl && rm -rf .git && git init -q && git config user.email local@bench && git config user.name local && git add -A && git commit -qm local)' && \
    echo "bvm: synced local tree to $BENCH_VM:~/bench"
}

bvm-run() {
  local apps="${1:-rust,axum-dsl}"
  _bvm_ssh 'tmux has-session -t bench 2>/dev/null' && { echo "bvm: benchmark already running; see bvm-status"; return 1; }
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    'set -euo pipefail' \
    "export APPS='${apps}' CPUS='${BENCH_CPUS}' CLIENT_CPUS='${BENCH_CLIENT_CPUS}'" \
    'sh ~/bench/campfire_axum_dsl/bench-linux.sh 2>&1 | tee ~/bench.log' | \
    _bvm_ssh 'cat > ~/run-bench.sh && chmod +x ~/run-bench.sh && (command -v tmux >/dev/null || (sudo apt-get update -qq && sudo apt-get install -yq tmux)) && tmux new -d -s bench "bash ~/run-bench.sh"' && \
    echo "bvm: started (APPS=$apps, CPUS=$BENCH_CPUS, CLIENT_CPUS=$BENCH_CLIENT_CPUS); follow with bvm-status or bvm-logs"
}

bvm-status() {
  local state
  state=$(_bvm_state)
  echo "bvm: $BENCH_VM is $state"
  [ "$state" = RUNNING ] || return 0
  _bvm_ssh 'if tmux has-session -t bench 2>/dev/null; then echo "running:"; tail -n 10 ~/bench.log 2>/dev/null
    else echo "idle; tail of ~/bench.log:"; tail -n 10 ~/bench.log 2>/dev/null; fi'
}

bvm-logs() {
  _bvm_ssh 'tail -n 200 -f ~/bench.log'
}

bvm-wait() {
  while _bvm_ssh 'tmux has-session -t bench 2>/dev/null'; do sleep 10; done
  echo "bvm: tmux bench session finished"
}

bvm-fetch() {
  local tarball="$CAMPFIRE_PROJECTS/campfire-bench-results.tar.gz"
  _bvm_ssh 'cp -f ~/bench.log ~/bench/once-campfire-verification/tmp/bench/results/bench.log 2>/dev/null || true; tar -czf ~/bench/results.tar.gz -C ~/bench/once-campfire-verification/tmp/bench results' && \
    _bvm_gc compute scp "$BENCH_VM:bench/results.tar.gz" "$tarball" --zone "$BENCH_ZONE" >/dev/null && \
    tar -xzf "$tarball" -C "$CAMPFIRE_PROJECTS" && \
    echo "bvm: fetched into $CAMPFIRE_PROJECTS/results/" && \
    ruby -rjson -e '
      Dir.glob(File.join(ARGV[0], "results/*/{summary,mixed-summary}.json")).sort.each do |f|
        d = JSON.parse(File.read(f))
        puts "\n=== #{File.basename(File.dirname(f))}/#{File.basename(f)} ==="
        puts JSON.pretty_generate(d["results"] || d["mixed_results"])
      end
    ' "$CAMPFIRE_PROJECTS"
}

bvm-delete() {
  _bvm_gc compute instances delete "$BENCH_VM" --zone "$BENCH_ZONE" --quiet >/dev/null && \
    echo "bvm: deleted $BENCH_VM"
}

bvm-all() {
  bvm-up && bvm-sync && bvm-run "${1:-rust,axum-dsl}" && bvm-wait && bvm-fetch && bvm-delete
}

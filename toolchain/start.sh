#!/bin/bash
# Creates the build container. Rattle's checkout and build live on a volume, and this project is mounted beside it.
set -euo pipefail

commit=3237c1496bb7566637d2bacf51c67d8c984d4e56
project=$(cd "$(dirname "$0")/.." && pwd)
rattle=${RATTLE_REPO:-$project/../rattle}
memory=${RATTLE_MEMORY:-12g}
cpus=${RATTLE_CPUS:-0-11}

docker build --platform linux/amd64 -t rattle-toolchain "$project/toolchain"
docker volume create rattle-work > /dev/null
docker run -d --init --name rattle-build --platform linux/amd64 \
    --memory "$memory" --memory-swap "${RATTLE_MEMORY_SWAP:-$memory}" --cpuset-cpus "$cpus" \
    -p 127.0.0.1:${RATTLE_PORT:-8089}:8080 \
    -v rattle-work:/work -v "$project:/work/rattle-web" -v "$(cd "$rattle" && pwd):/mnt/rattle:ro" \
    rattle-toolchain sleep infinity
docker exec rattle-build bash -c "
    set -e
    [ -d /work/rattle/.git ] || git clone --quiet --no-checkout /mnt/rattle /work/rattle
    cd /work/rattle && git checkout --quiet --detach $commit && git rev-parse HEAD && git status --short | head"

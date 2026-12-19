# Rattle targets x86-64-v3 Linux only. On Apple silicon this image runs under Rosetta.
FROM --platform=linux/amd64 ubuntu:24.04

RUN apt-get update && apt-get install -y --no-install-recommends \
        bash ca-certificates coreutils curl diffutils file findutils gawk gcc git grep \
        libc6-dev make patch procps python3 sed time unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/*

ARG BAZELISK_SHA256=37c6c243a5a0d2cb6a16a74012c108c47ae9eb5c0455251881e66e7f393a4ce1
RUN curl -fsSL -o /usr/local/bin/bazel https://github.com/bazelbuild/bazelisk/releases/download/v1.31.0/bazelisk-linux-amd64 \
    && echo "$BAZELISK_SHA256  /usr/local/bin/bazel" | sha256sum --check \
    && chmod +x /usr/local/bin/bazel

ENV RUSTUP_HOME=/opt/rustup PATH=/opt/cargo/bin:$PATH LC_ALL=C.UTF-8
RUN cd /tmp && base=https://static.rust-lang.org/rustup/archive/1.28.2/x86_64-unknown-linux-gnu \
    && curl -fsSLO $base/rustup-init && curl -fsSLO $base/rustup-init.sha256 \
    && sha256sum --check rustup-init.sha256 && chmod +x rustup-init \
    && CARGO_HOME=/opt/cargo ./rustup-init -y --no-modify-path --profile minimal \
        --default-toolchain nightly-2026-08-15 --component clippy,rustfmt --target x86_64-unknown-linux-musl \
    && rm rustup-init rustup-init.sha256

# Caches live on the /work volume, so they outlast the container.
ENV CARGO_HOME=/work/.cargo BAZELISK_HOME=/work/.bazelisk
RUN printf '%s\n' 'startup --output_user_root=/work/.bazel' 'build --disk_cache=/work/.disk_cache' > /etc/bazel.bazelrc \
    && git config --system --add safe.directory '*'

WORKDIR /work/rattle-web

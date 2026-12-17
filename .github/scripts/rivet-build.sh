#!/usr/bin/env bash
# Disposable Debian/amd64 guest. Same compiler and target pair as the Dockerfile.
set -euo pipefail
[[ $LISTACULOUS_VERSION =~ ^[0-9]{4}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}$ ]]
repo=$PWD
mkdir -p "$RUNNER_TEMP/tools" "$repo/native"
cd "$RUNNER_TEMP/tools"
get() {
  curl -fsSL --proto '=https' --retry 2 --max-time 150 "$1" -o "$2"
  echo "$3  $2" | sha256sum -c -
}
get https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu/rustup-init rustup-init b1c8cb14e30889e7e2999e6b69e62d9e9b9ffc0f4df8180564d306d9680e6c55
get https://github.com/rust-cross/cargo-zigbuild/releases/download/v0.24.0/cargo-zigbuild-x86_64-unknown-linux-musl.tar.xz compiler.tar.xz 52be2cb85ad3875682564a29bac1832b2ab3db68b1c504765c92d5249cc9b96f
get https://files.pythonhosted.org/packages/3e/ed/7b79023aa27ceb5d461ecf761181e7c33c57bbc1a6256a39535d1c7083d2/ziglang-0.16.0-py3-none-manylinux_2_12_x86_64.manylinux2010_x86_64.musllinux_1_1_x86_64.whl zig.zip 9fcda73f62b851dd72a54b710ad40a209896db14cfb13649e62191243556342b
tar xJf compiler.tar.xz --strip-components=1
unzip -q zig.zip
chmod +x rustup-init cargo-zigbuild ziglang/zig
export PATH="$PWD:$PWD/ziglang:$HOME/.cargo/bin:$PATH"
./rustup-init -y --profile minimal --default-toolchain none --no-modify-path
cd "$repo"
export CARGO_BUILD_JOBS=3 CARGO_HTTP_MULTIPLEXING=false CARGO_INCREMENTAL=0
ulimit -n "$(ulimit -Hn)"
rustup show active-toolchain
cargo fetch --locked
for arch in amd64 arm64; do
  case "$arch" in amd64) target=x86_64-unknown-linux-musl ;; arm64) target=aarch64-unknown-linux-musl ;; esac
  CARGO_NET_OFFLINE=true cargo zigbuild --locked --release --target "$target"
  cp "target/$target/release/listaculous" "native/$arch"
done
cd native
sha256sum amd64 arm64 > SHA256SUMS
sha256sum SHA256SUMS | cut -d' ' -f1 | sed 's/^/digest=/' >> "$GITHUB_OUTPUT"

set -eu
cd "$(dirname "$0")"
mkdir -p .build/lib
rustc --edition 2021 --test Rust/engine.rs -o .build/core_tests
.build/core_tests
rustc --edition 2021 --crate-type staticlib -C panic=abort -C opt-level=3 Rust/engine.rs -o .build/lib/libStudyCore.a

# Laravel Rust, built and run the way the deployment guide describes:
# `cargo build --release`, then the binary next to public/, resources/views/ and storage/.
FROM rust:1.100-bookworm AS build
WORKDIR /src
COPY rust-app/Cargo.toml rust-app/Cargo.lock rust-app/build.rs ./
COPY rust-app/src src
COPY rust-app/database database
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/src/target \
    cargo build --release --locked && cp target/release/bench-rust /bench-rust

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /bench-rust ./bench-rust
COPY rust-app/resources/views resources/views
COPY rust-app/public public
COPY rust-app/storage storage
EXPOSE 8000
CMD ["./bench-rust"]

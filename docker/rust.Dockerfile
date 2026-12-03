# Laravel Rust, built and run the way the deployment guide describes:
# `cargo build --release`, then the binary next to public/, resources/views/ and storage/.
FROM rust:1.100-bookworm AS build
WORKDIR /src
COPY apps/rust/Cargo.toml apps/rust/Cargo.lock apps/rust/build.rs ./
COPY apps/rust/src src
COPY apps/rust/database database
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/src/target \
    cargo build --release --locked && cp target/release/bench-rust /bench-rust

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /bench-rust ./bench-rust
COPY apps/rust/resources/views resources/views
COPY apps/rust/public public
COPY apps/rust/storage storage
EXPOSE 8000
CMD ["./bench-rust"]

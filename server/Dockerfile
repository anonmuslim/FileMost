FROM rust:1-bookworm AS builder
WORKDIR /app
COPY Cargo.toml ./
COPY src ./src
RUN cargo build --release

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=builder /app/target/release/filemost-server /usr/local/bin/filemost-server
RUN mkdir -p /data/files
# Railway mounts its persistent volume as root; keep write access on /data.
# Do not set BIND here: Railway injects PORT and the server binds 0.0.0.0:$PORT.
ENV DATABASE_PATH=/data/filemost.sqlite
ENV STORAGE_PATH=/data/files
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/filemost-server"]

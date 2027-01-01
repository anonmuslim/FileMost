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
# Platforms inject PORT; the server falls back to BIND then 0.0.0.0:$PORT.
ENV DATABASE_PATH=/data/filemost.sqlite
ENV STORAGE_PATH=/data/files
VOLUME ["/data"]
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/filemost-server"]

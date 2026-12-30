FROM rust:1-bookworm AS builder
WORKDIR /app
COPY Cargo.toml ./
COPY src ./src
RUN cargo build --release

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 10001 --create-home filemost
WORKDIR /app
COPY --from=builder /app/target/release/filemost-server /usr/local/bin/filemost-server
RUN mkdir -p /data/files && chown -R filemost:filemost /data
USER filemost
ENV BIND=0.0.0.0:8080
ENV DATABASE_PATH=/data/filemost.sqlite
ENV STORAGE_PATH=/data/files
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/filemost-server"]

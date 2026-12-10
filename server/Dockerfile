# Server Takar untuk produksi. Build: docker build -t takar-server ./server
FROM rust:1-bookworm AS build
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY src ./src
COPY migrations ./migrations
COPY admin_web ./admin_web
COPY web ./web
RUN cargo build --release --locked --bin takar_server

FROM debian:bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 --no-create-home takar
COPY --from=build /src/target/release/takar_server /usr/local/bin/takar_server
USER takar
ENV TAKAR_ALAMAT=0.0.0.0:8080 \
    TAKAR_PROXY=1 \
    RUST_LOG=info,sqlx=warn
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/takar_server"]

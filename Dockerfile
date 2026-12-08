FROM rust:1.83.0 AS builder

# Set the working directory inside the container
WORKDIR /usr/src/medpack

# copy over your manifests
COPY ./rust-toolchain.toml ./

# for installing toolchain
RUN rustup show

# Cache dependencies. First, copy the Cargo.toml and Cargo.lock
COPY Cargo.toml Cargo.lock ./

# Create a dummy main.rs to ensure `cargo build` can succeed for dependencies
RUN mkdir -p src && echo "fn main() {}" > src/main.rs

# Fetch dependencies without building the actual project (this will be cached)

RUN cargo fetch
RUN cargo build --release

# Copy the rest of the source code and build
COPY . .

ARG GIT_COMMIT_TIMESTAMP
ENV GIT_COMMIT_TIMESTAMP=${GIT_COMMIT_TIMESTAMP}

ARG GIT_SHA
ENV GIT_SHA=${GIT_SHA}

RUN touch src/main.rs && cargo build --release

FROM debian:bookworm-slim

ARG TARGETARCH

RUN \
  --mount=type=cache,target=/var/cache/apt,id=apt-$TARGETARCH \
  apt-get update && apt-get install --no-install-recommends -y ca-certificates wget curl unzip \
  && apt-get install --no-install-recommends -y poppler-utils img2pdf ocrmypdf tesseract-ocr-eng tesseract-ocr-rus \
  && apt-get install --no-install-recommends -y weasyprint fonts-dejavu-core \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/* \
  && CPDF_ARCH=$([ "$TARGETARCH" = "arm64" ] && echo "Linux-ARM-64bit" || echo "Linux-Intel-64bit") \
  && wget https://github.com/coherentgraphics/cpdf-binaries/raw/master/${CPDF_ARCH}/cpdf \
  && chmod +x cpdf \
  && mv cpdf /usr/local/bin/ \
  && DENO_ARCH=$([ "$TARGETARCH" = "arm64" ] && echo "aarch64-unknown-linux-gnu" || echo "x86_64-unknown-linux-gnu") \
  && curl -fsSL -o deno.zip https://github.com/denoland/deno/releases/download/v2.9.7/deno-${DENO_ARCH}.zip \
  && unzip -q deno.zip -d /usr/local/bin \
  && rm deno.zip \
  && chmod +x /usr/local/bin/deno

# Copy the compiled binary from the build stage
COPY --from=builder /usr/src/medpack/target/release/medpack /usr/local/bin/medpack

RUN mkdir -p /tmp/deno && chmod 0777 /tmp/deno

ENV DENO_DIR=/tmp/deno

ENTRYPOINT [ "/usr/local/bin/medpack" ]

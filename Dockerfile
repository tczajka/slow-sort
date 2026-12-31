FROM debian:trixie-slim AS clang
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl \
    && curl -fsSL https://apt.llvm.org/llvm-snapshot.gpg.key -o /etc/apt/keyrings/llvm.asc \
    && echo 'deb [signed-by=/etc/apt/keyrings/llvm.asc] https://apt.llvm.org/trixie/ llvm-toolchain-trixie-23 main' > /etc/apt/sources.list.d/llvm.list \
    && apt-get update && apt-get install -y --no-install-recommends clang-23 libc++-23-dev libc++abi-23-dev \
    && rm -rf /var/lib/apt/lists/*
COPY src/sort.cpp .
RUN clang++-23 -stdlib=libc++ -O2 -Wall -Wextra -static -o /sort-libc++ sort.cpp

FROM gcc:16 AS gcc
COPY src/sort.cpp .
RUN g++ -O2 -Wall -Wextra -static -o /sort-libstdc++ sort.cpp

FROM rust:1.100.1-slim-trixie AS rust
COPY src/sort.rs .
RUN rustc -O -C target-feature=+crt-static -o /sort-rust sort.rs

FROM scratch AS sort-libcxx
COPY --from=clang /sort-libc++ /

FROM scratch AS sort-libstdcxx
COPY --from=gcc /sort-libstdc++ /

FROM scratch AS sort-rust
COPY --from=rust /sort-rust /

FROM eclipse-temurin:25-jdk-jammy AS java
RUN jlink --add-modules java.base --strip-debug --no-header-files --no-man-pages --output /out/java-runtime
COPY src/Sort.java .
RUN javac -d /out/java-runtime/classes Sort.java && \
    printf '%s\n' '#!/bin/sh' 'runtime="$(dirname "$0")/java-runtime"' \
    'exec "$runtime/bin/java" -cp "$runtime/classes" Sort' > /out/sort-java && \
    chmod +x /out/sort-java

FROM scratch AS sort-java
COPY --from=java /out/ /

FROM ghcr.io/graalvm/native-image-community:25-muslib AS graalvm
WORKDIR /build
COPY src/Sort.java .
RUN javac Sort.java && native-image --no-fallback --static --libc=musl -march=compatibility -cp . Sort sort-java-native

FROM scratch AS sort-java-native
COPY --from=graalvm /build/sort-java-native /

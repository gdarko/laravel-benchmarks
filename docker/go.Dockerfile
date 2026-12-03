# Laravel Go, built and run the way the deployment guide describes: `go build -o app .`,
# then the binary next to public/ and storage/. Views are embedded in the binary.
FROM golang:1.27-bookworm AS build
WORKDIR /src
COPY go-app/go.mod go-app/go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod go mod download
COPY go-app .
RUN --mount=type=cache,target=/go/pkg/mod --mount=type=cache,target=/root/.cache/go-build \
    go build -o /bench-go .

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /bench-go ./bench-go
COPY go-app/public public
COPY go-app/storage storage
EXPOSE 8000
CMD ["./bench-go"]

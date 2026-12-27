FROM golang:1.27.5-alpine AS builder
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download && go mod verify
COPY . .
ARG VERSION=dev
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w -X main.version=${VERSION}" -o /parcelguard .

RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /load ./cmd/load

FROM scratch
COPY --from=builder /load /load
COPY --from=builder /parcelguard /parcelguard
USER 65532:65532
ENV LISTEN=:8080
EXPOSE 8080
ENTRYPOINT ["/parcelguard"]

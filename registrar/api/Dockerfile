FROM docker.io/library/golang:1.22-alpine AS builder
WORKDIR /app
COPY go.mod ./
RUN go mod download
COPY main.go ./
RUN CGO_ENABLED=0 go build -o /app/main main.go

FROM docker.io/library/alpine:latest
RUN apk --no-cache add ca-certificates
WORKDIR /root/
COPY --from=builder /app/main .
EXPOSE 9090
CMD ["./main"]
LABEL org.opencontainers.image.source="https://github.com/gt-ayush/Shadow_Web"

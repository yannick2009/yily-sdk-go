alias l := lint
alias t := test
alias c := check
alias b := build
alias fn := format-nix

default:
    just --list

# format the Go and Nix code
fmt:
    go fmt ./...
    nixfmt ./*.nix

# fail on unformatted Go files, then run golangci-lint
lint:
    @unformatted="$(gofmt -l .)"; \
    if [ -n "$unformatted" ]; then \
        echo "The following files are not gofmt-formatted (run 'just fmt'):"; \
        echo "$unformatted"; \
        exit 1; \
    fi
    golangci-lint run ./...

# run the test suite with coverage and a per-function summary
test:
    mkdir -p coverage
    go test -race -count=1 -shuffle=on ./... -coverprofile=coverage/coverage.out -covermode=atomic
    @if [ -f coverage/coverage.out ]; then \
        go tool cover -func=coverage/coverage.out; \
        go tool cover -html=coverage/coverage.out -o coverage/coverage.html; \
    fi

# check formatting and lint, then run the tests
check: lint test

# build every package
build:
    go build ./...

# format the Nix code
format-nix:
    nixfmt ./*.nix

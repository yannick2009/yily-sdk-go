# Yily Go SDK

Official lightweight Go SDK for retrieving configuration variables from [Yily](https://github.com/yannick2009/yily).

## Requirements

- **Go**: 1.25 or later.
- **Yily Server**: Requires a Yily instance that supports the batch variable values endpoint (`POST /api/v1/environments/:environmentID/variables/values`), including the optional per-variable `version` field.

## Installation

```bash
go get github.com/yannick2009/yily-sdk-go
```

## Quickstart

The examples below are independent: in a real application you normally use the one that fits your need, not all of them.

```go
package main

import (
	"context"
	"log"
	"os"
	"time"

	"github.com/yannick2009/yily-sdk-go"
)

type AppConfig struct {
	DBHost  string        `yily:"DB_HOST"`
	DBPort  int           `yily:"DB_PORT"`
	Debug   bool          `yily:"DEBUG"`
	Timeout time.Duration `yily:"TIMEOUT"`
}

func main() {
	ctx := context.Background()

	client, err := yily.NewClient(yily.Config{
		BaseURL:       "http://localhost:16529",
		EnvironmentID: "ENVxxxxxxxxxxxx",
		Token:         os.Getenv("YILY_TOKEN"),
	})
	if err != nil {
		log.Fatalf("failed to initialize Yily client: %v", err)
	}

	// 1. Load configuration into a struct
	var cfg AppConfig
	if err := client.Load(ctx, &cfg); err != nil {
		log.Fatalf("failed to load configuration: %v", err)
	}

	log.Println("Yily configuration loaded")

	// 2. Retrieve all active variables as a map without knowing names in advance
	allVars, err := client.GetAll(ctx)
	if err != nil {
		log.Fatalf("failed to get all variables: %v", err)
	}
	_ = allVars // map[string]string

	// 3. Retrieve an individual variable by name
	apiKey, err := client.Get(ctx, "API_KEY")
	if err != nil {
		log.Fatalf("failed to get API_KEY: %v", err)
	}
	if apiKey == "" {
		log.Fatal("API_KEY is empty")
	}
	_ = apiKey // Use the value in the application; do not log secrets.

	// 4. Retrieve a specific version of an individual variable
	legacyKey, err := client.GetVersion(ctx, "API_KEY", 1)
	if err != nil {
		log.Fatalf("failed to get API_KEY version 1: %v", err)
	}
	_ = legacyKey // Use the value in the application; do not log secrets.
}
```

`EnvironmentID` is the environment's `ENV…` identifier, shown in the Yily web interface and CLI. Replace the placeholder with the identifier of the environment you want to read; the SDK treats it as an opaque string.

Use a read-scoped PAT for applications that only need to load configuration. PATs are created and managed through Yily's web interface. `Load` makes one batch request for the requested values (active by default, or the versions selected in tags). `Get` and `GetVersion` make one batch request with a single variable. `GetAll` makes one request to list the environment's variables and a second batch request to fetch their active values.

Use HTTPS for deployed applications. The HTTP URL in the example is intended for local development only.

## Configuration

`yily.NewClient(config)` accepts:

| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `BaseURL` | `string` | yes | Root URL of the Yily instance. Must be an absolute HTTP or HTTPS URL without credentials, query string, or fragment. |
| `EnvironmentID` | `string` | yes | Environment identifier (`ENV…`) to read from. |
| `Token` | `string` | yes | Read-scoped PAT prefixed with `yily_`. |
| `HTTPClient` | `*http.Client` | no | Custom HTTP client, for example for a proxy, mutual TLS, a custom certificate authority, or tests. Defaults to a new `http.Client` configured with `Timeout`. |
| `Timeout` | `time.Duration` | no | Per-request timeout. Defaults to 5 seconds when zero or negative. |

### Timeout precedence

`Timeout` is applied by the SDK to every request through the request context, including when `HTTPClient` is set. The deadline covers the whole exchange, including reading the response body. A request is canceled at the earliest applicable deadline:

1. the caller's context deadline;
2. `Config.Timeout` (5 seconds by default);
3. `HTTPClient.Timeout`, when set to a shorter value.

A longer `HTTPClient.Timeout` does not extend `Config.Timeout`; raise `Config.Timeout` instead. Because the deadline is carried by the context, a custom client must honor `req.Context()` for the timeout and caller cancellation to take effect.

### Custom HTTP client

`HTTPClient` is caller-supplied code. It receives the PAT in the request headers and the retrieved values in the responses, so it must be trusted like the application itself. When supplying a custom client:

- honor `req.Context()` so `Timeout` and caller cancellation take effect;
- do not log, cache, or persist the PAT or retrieved values;
- do not disable TLS verification.

The SDK still validates `BaseURL` and sets the `Authorization` header itself. `HTTPClient` is never required: omit it to use the default client.

## Supported Struct Field Types

The loader automatically converts Yily variables into the following Go types:
- `string`
- `int`
- `int64`
- `time.Duration` (parsed via `time.ParseDuration`, e.g., `"5s"`, `"250ms"`, `"1h30m"`)
- `float64`
- `bool`

Fields tagged with `yily:"-"` or without any `yily` tag are ignored.

## Struct Tags

Tag an exported field with the Yily variable name:

```go
type AppConfig struct {
    DBHost string `yily:"DB_HOST"`
    APIKey string `yily:"API_KEY,version=2"` // specific version
}
```

Without `version`, `Load` retrieves the active version. `version` must be a positive integer; unknown or repeated options return `yily.ErrInvalidTag`. A variable cannot be tagged with different versions in the same struct (`yily.ErrConflictingVariableVersion`); active and versioned fields can otherwise be mixed freely.

For a single read, use `GetVersion` instead of a tag:

```go
legacyKey, err := client.GetVersion(ctx, "API_KEY", 1)
```

## Secret Refreshing

Applications can refresh secrets during runtime by recalling `Load` or `GetAll`:

- **Updating a struct**: Call `client.Load(ctx, &cfg)` again to retrieve the values again. If retrieval or conversion fails for any field, the struct remains completely unchanged.
- **Fetching all variables**: Call `client.GetAll(ctx)` to obtain a fresh `map[string]string` containing all active environment variables. Note that because `GetAll` issues two sequential requests (listing variables, then reading their values), it is not an atomic snapshot if variables are modified or removed concurrently.

> **Note on `Watch`**: A real-time secret observation mechanism (`Watch`) for push updates or automated rotation without polling is being evaluated for future releases once the operational requirement is confirmed.

## Error Handling

The SDK exposes sentinel errors that can be inspected with standard `errors.Is`:
- `yily.ErrInvalidBaseURL`: the instance URL is malformed or uses a scheme other than HTTP or HTTPS.
- `yily.ErrMissingBaseURL`: no base URL was configured.
- `yily.ErrInvalidToken`: the configured token does not have the Yily PAT prefix.
- `yily.ErrMissingToken`: no token was configured.
- `yily.ErrMissingEnvironmentID`: no environment ID was configured.
- `yily.ErrVariableNotFound`: a requested variable does not exist.
- `yily.ErrUnauthorized`: invalid or expired token (HTTP 401).
- `yily.ErrNotFound`: environment or resource not found (HTTP 404).
- `yily.ErrUnsupportedType`: struct field has an unsupported Go type.
- `yily.ErrInvalidTarget`: `Load` was called with an invalid target (must be a non-nil pointer to a struct).
- `yily.ErrInvalidValue`: a value could not be converted to the requested Go type. The error does not include the value.
- `yily.ErrInvalidVariableName`: `Get` was called with an empty variable name after normalization.
- `yily.ErrInvalidVersion`: `GetVersion` was called with a zero or negative version.
- `yily.ErrInvalidTag`: a struct tag is malformed or contains an unsupported option.
- `yily.ErrConflictingVariableVersion`: the same variable is tagged with different versions in one struct.

## Development

Development uses the Nix flake and [just](https://github.com/casey/just):

```bash
nix develop          # shell with Go, golangci-lint, just and nixfmt
just lint            # check formatting and run golangci-lint
just test            # run the tests with coverage
just build           # build every package
just fmt             # format the Go and Nix code
```

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

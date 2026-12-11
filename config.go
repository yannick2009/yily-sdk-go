package yily

import (
	"net/http"
	"net/url"
	"strings"
	"time"
)

// Defaults applied by NewClient and normalizeBaseURL.
const (
	defaultTimeout   = 5 * time.Second // Default per-request timeout.
	defaultAPIPrefix = "/api/v1"       // Base path of the Yily API.
)

// Config holds the options used by NewClient.
//
// Timeout bounds every request made by the Client. Each request runs with a
// context deadline of Timeout (5 seconds when zero or negative), including
// when HTTPClient is set, so a longer timeout configured on HTTPClient does
// not extend it. A request is canceled at the earliest applicable deadline:
// the caller's context deadline, Timeout, or a shorter HTTPClient.Timeout.
// The deadline covers the whole exchange, including reading the response
// body.
//
// HTTPClient is optional and is used as-is when set, for example to configure
// a proxy, mutual TLS, a custom certificate authority, or observability. A
// custom client must honor req.Context() so Timeout and caller cancellation
// take effect, and it must not log, cache, or persist the PAT or retrieved
// values.
type Config struct {
	BaseURL       string        // Root URL of the Yily instance.
	EnvironmentID string        // Environment ID (ENV…) to read variables from.
	Token         string        // Read-scoped PAT prefixed with "yily_".
	HTTPClient    *http.Client  // Optional HTTP client; defaults to a new client with Timeout.
	Timeout       time.Duration // Per-request timeout; defaults to 5 seconds.
}

// validate checks that all required fields are set and that BaseURL is a safe
// absolute HTTP or HTTPS URL. It is called by NewClient.
func (c *Config) validate() error {
	baseURL := strings.TrimSpace(c.BaseURL)
	if baseURL == "" {
		return ErrMissingBaseURL
	}
	parsedURL, err := url.Parse(baseURL)
	if err != nil {
		return ErrInvalidBaseURL
	}
	if !parsedURL.IsAbs() || parsedURL.Host == "" || parsedURL.User != nil ||
		(!strings.EqualFold(parsedURL.Scheme, "http") && !strings.EqualFold(parsedURL.Scheme, "https")) ||
		parsedURL.RawQuery != "" || parsedURL.ForceQuery || parsedURL.Fragment != "" {
		return ErrInvalidBaseURL
	}

	token := strings.TrimSpace(c.Token)
	if token == "" {
		return ErrMissingToken
	}
	if !strings.HasPrefix(token, "yily_") || len(token) == len("yily_") {
		return ErrInvalidToken
	}

	if strings.TrimSpace(c.EnvironmentID) == "" {
		return ErrMissingEnvironmentID
	}

	return nil
}

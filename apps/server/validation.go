package main

import (
	"fmt"
	"net/http"
	"strconv"
)

// httpError is a validation failure carrying the HTTP status a handler
// should return. It lets the pure parsing helpers below be tested without
// a native library or a bulb.
type httpError struct {
	status  int
	message string
}

func (e *httpError) Error() string { return e.message }

func badRequest(format string, args ...any) *httpError {
	return &httpError{status: http.StatusBadRequest, message: fmt.Sprintf(format, args...)}
}

const defaultDevice = "lighta"

// deviceName returns the ?name= query parameter, defaulting to lighta.
func deviceName(r *http.Request) string {
	if name := r.URL.Query().Get("name"); name != "" {
		return name
	}
	return defaultDevice
}

// parseIntParam extracts a required integer query parameter. When
// bounded is true the value must lie in [min, max].
func parseIntParam(r *http.Request, name string, min, max int, bounded bool) (int, *httpError) {
	q := r.URL.Query()
	if !q.Has(name) {
		return 0, badRequest("%s is required", name)
	}
	raw := q.Get(name)
	v, err := strconv.Atoi(raw)
	if err != nil {
		if bounded {
			return 0, badRequest("%s must be an integer between %d and %d", name, min, max)
		}
		return 0, badRequest("%s must be an integer", name)
	}
	if bounded && (v < min || v > max) {
		return 0, badRequest("%s must be an integer between %d and %d", name, min, max)
	}
	return v, nil
}

// parseBrightness parses ?v= (0-100). Missing, non-integer, or
// out-of-range values are a 400, never a silent 0.
func parseBrightness(r *http.Request) (int, *httpError) {
	return parseIntParam(r, "v", 0, 100, true)
}

// parseHSV parses ?h= (0-360), ?s= (0-100), and ?v= (0-100).
func parseHSV(r *http.Request) (int, int, int, *httpError) {
	h, err := parseIntParam(r, "h", 0, 360, true)
	if err != nil {
		return 0, 0, 0, err
	}
	s, err := parseIntParam(r, "s", 0, 100, true)
	if err != nil {
		return 0, 0, 0, err
	}
	v, err := parseIntParam(r, "v", 0, 100, true)
	if err != nil {
		return 0, 0, 0, err
	}
	return h, s, v, nil
}

// parseTemp parses ?t=. No numeric range is enforced: the acceptable
// colour-temperature range is still open decision Q1 in the overhaul
// plan, so only presence and integerness are validated here.
func parseTemp(r *http.Request) (int, *httpError) {
	return parseIntParam(r, "t", 0, 0, false)
}

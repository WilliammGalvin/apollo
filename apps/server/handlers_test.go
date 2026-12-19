package main

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

func req(target string) *http.Request {
	return httptest.NewRequest(http.MethodGet, target, nil)
}

func TestBrightnessValidation(t *testing.T) {
	if _, err := parseBrightness(req("/api/brightness?v=101")); err == nil {
		t.Fatal("expected error for v=101")
	} else if err.status != http.StatusBadRequest {
		t.Fatalf("expected 400 for v=101, got %d", err.status)
	}
	if _, err := parseBrightness(req("/api/brightness")); err == nil {
		t.Fatal("expected error for missing v")
	}
	if _, err := parseBrightness(req("/api/brightness?v=-1")); err == nil {
		t.Fatal("expected error for v=-1")
	}
	if _, err := parseBrightness(req("/api/brightness?v=abc")); err == nil {
		t.Fatal("expected error for v=abc")
	}
	if _, err := parseBrightness(req("/api/brightness?v=10.5")); err == nil {
		t.Fatal("expected error for v=10.5")
	}
	for _, tc := range []struct {
		target string
		want   int
	}{
		{"/api/brightness?v=0", 0},
		{"/api/brightness?v=50", 50},
		{"/api/brightness?v=100", 100},
	} {
		got, err := parseBrightness(req(tc.target))
		if err != nil {
			t.Fatalf("%s: unexpected error: %v", tc.target, err)
		}
		if got != tc.want {
			t.Fatalf("%s: got %d, want %d", tc.target, got, tc.want)
		}
	}
}

func TestHSVValidation(t *testing.T) {
	bad := []string{
		"/api/hsv?h=361&s=50&v=50",
		"/api/hsv?h=-1&s=50&v=50",
		"/api/hsv?h=120&s=101&v=50",
		"/api/hsv?h=120&s=50&v=-1",
		"/api/hsv?h=120&s=50", // missing v
		"/api/hsv?s=50&v=50",  // missing h
		"/api/hsv?h=120&v=50", // missing s
		"/api/hsv?h=abc&s=50&v=50",
		"/api/hsv?h=120&s=50&v=10.5",
	}
	for _, target := range bad {
		if _, _, _, err := parseHSV(req(target)); err == nil {
			t.Fatalf("expected error for %s", target)
		} else if err.status != http.StatusBadRequest {
			t.Fatalf("%s: expected 400, got %d", target, err.status)
		}
	}

	h, s, v, err := parseHSV(req("/api/hsv?h=360&s=0&v=100"))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if h != 360 || s != 0 || v != 100 {
		t.Fatalf("got (%d,%d,%d), want (360,0,100)", h, s, v)
	}
}

func TestTempValidation(t *testing.T) {
	// Q1 (temperature range) is still an open decision, so only
	// presence and integerness are pinned here.
	if _, err := parseTemp(req("/api/temp")); err == nil {
		t.Fatal("expected error for missing t")
	}
	if _, err := parseTemp(req("/api/temp?t=abc")); err == nil {
		t.Fatal("expected error for t=abc")
	}
	if _, err := parseTemp(req("/api/temp?t=27.5")); err == nil {
		t.Fatal("expected error for t=27.5")
	}
	got, err := parseTemp(req("/api/temp?t=2700"))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if got != 2700 {
		t.Fatalf("got %d, want 2700", got)
	}
}

func TestDeviceNameDefault(t *testing.T) {
	if got := deviceName(req("/api/on")); got != "lighta" {
		t.Fatalf("got %q, want lighta", got)
	}
	if got := deviceName(req("/api/on?name=lightb")); got != "lightb" {
		t.Fatalf("got %q, want lightb", got)
	}
}

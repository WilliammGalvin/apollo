package main

/*
#include <stdlib.h>
#cgo CFLAGS: -I../lib/core/include -I../lib/connectors/kasa/include -I../lib/connectors/debug/include
#cgo LDFLAGS: -L../build -L../build/lib/core -L../build/lib/connectors/kasa -L../build/lib/connectors/debug -lapollo -lapollo_core -lapollo_kasa -lapollo_debug
#include "apollo/light.h"
#include "apollo/registry.h"
*/
import "C"

import (
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strconv"
	"unsafe"
)

type Bulb struct {
	light C.apollo_light_t
	name  string
}

var bulbs = map[string]*Bulb{}

func initBulb(name, host string, port int, connector string) error {
	cConn := C.CString(connector)
	defer C.free(unsafe.Pointer(cConn))

	conn := C.apollo_create_connector(cConn)
	if conn == nil {
		return fmt.Errorf("unknown connector: %s", connector)
	}

	b := &Bulb{name: name}
	cHost := C.CString(host)
	defer C.free(unsafe.Pointer(cHost))

	status := C.apollo_light_init(&b.light, cHost, C.int(port), conn)
	if status != 0 {
		return fmt.Errorf("failed to init %s: %d", name, status)
	}

	bulbs[name] = b
	return nil
}

func jsonResponse(w http.ResponseWriter, status int, data any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(data)
}

func main() {
	if err := initBulb("lighta", "10.88.111.62", 9999, "kasa"); err != nil {
		log.Fatal(err)
	}
	log.Println("Bulb initialized")

	http.HandleFunc("/api/on", func(w http.ResponseWriter, r *http.Request) {
		name := r.URL.Query().Get("name")
		if name == "" {
			name = "lighta"
		}
		b, ok := bulbs[name]
		if !ok {
			jsonResponse(w, 404, map[string]string{"error": "unknown device"})
			return
		}
		C.apollo_light_on(&b.light)
		jsonResponse(w, 200, map[string]string{"status": "on"})
	})

	http.HandleFunc("/api/off", func(w http.ResponseWriter, r *http.Request) {
		name := r.URL.Query().Get("name")
		if name == "" {
			name = "lighta"
		}
		b, ok := bulbs[name]
		if !ok {
			jsonResponse(w, 404, map[string]string{"error": "unknown device"})
			return
		}
		C.apollo_light_off(&b.light)
		jsonResponse(w, 200, map[string]string{"status": "off"})
	})

	http.HandleFunc("/api/brightness", func(w http.ResponseWriter, r *http.Request) {
		name := r.URL.Query().Get("name")
		if name == "" {
			name = "lighta"
		}
		b, ok := bulbs[name]
		if !ok {
			jsonResponse(w, 404, map[string]string{"error": "unknown device"})
			return
		}
		v, _ := strconv.Atoi(r.URL.Query().Get("v"))
		C.apollo_light_brightness(&b.light, C.int(v))
		jsonResponse(w, 200, map[string]string{"status": fmt.Sprintf("brightness %d", v)})
	})

	http.HandleFunc("/api/hsv", func(w http.ResponseWriter, r *http.Request) {
		name := r.URL.Query().Get("name")
		if name == "" {
			name = "lighta"
		}
		b, ok := bulbs[name]
		if !ok {
			jsonResponse(w, 404, map[string]string{"error": "unknown device"})
			return
		}
		h, _ := strconv.Atoi(r.URL.Query().Get("h"))
		s, _ := strconv.Atoi(r.URL.Query().Get("s"))
		v, _ := strconv.Atoi(r.URL.Query().Get("v"))
		C.apollo_light_hsv(&b.light, C.int(h), C.int(s), C.int(v))
		jsonResponse(w, 200, map[string]string{"status": fmt.Sprintf("hsv %d %d %d", h, s, v)})
	})

	http.HandleFunc("/api/temp", func(w http.ResponseWriter, r *http.Request) {
		name := r.URL.Query().Get("name")
		if name == "" {
			name = "lighta"
		}
		b, ok := bulbs[name]
		if !ok {
			jsonResponse(w, 404, map[string]string{"error": "unknown device"})
			return
		}
		t, _ := strconv.Atoi(r.URL.Query().Get("t"))
		C.apollo_light_color_temp(&b.light, C.int(t))
		jsonResponse(w, 200, map[string]string{"status": fmt.Sprintf("temp %d", t)})
	})

	log.Println("Apollo API running on :8080")
	log.Fatal(http.ListenAndServe(":8080", nil))
}

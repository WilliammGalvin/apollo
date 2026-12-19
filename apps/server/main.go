package main

/*
#include <stdlib.h>
#cgo CFLAGS: -I../../lib/core/include -I../../lib/drivers/kasa/include -I../../lib/drivers/debug/include
#cgo LDFLAGS: -L../../build -L../../build/lib/core -L../../build/lib/drivers/kasa -L../../build/lib/drivers/debug -Wl,-rpath,../../build -Wl,-rpath,../../build/lib/core -Wl,-rpath,../../build/lib/drivers/kasa -Wl,-rpath,../../build/lib/drivers/debug -lapollo -lapollo_core -lapollo_kasa -lapollo_debug
#include "apollo/light.h"
#include "apollo/registry.h"
*/
import "C"

import (
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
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

func jsonError(w http.ResponseWriter, status int, message string) {
	jsonResponse(w, status, map[string]string{"error": message})
}

// lookupBulb resolves the ?name= device (default lighta). Unknown
// devices keep the historic 404 {"error":"unknown device"} response.
func lookupBulb(w http.ResponseWriter, r *http.Request) (*Bulb, bool) {
	b, ok := bulbs[deviceName(r)]
	if !ok {
		jsonError(w, http.StatusNotFound, "unknown device")
		return nil, false
	}
	return b, true
}

// reportStatus maps a non-zero native status to 502. It returns false
// when the command failed and the handler must stop.
func reportStatus(w http.ResponseWriter, status C.apollo_status_t) bool {
	if int(status) != 0 {
		jsonError(w, http.StatusBadGateway, "device command failed")
		return false
	}
	return true
}

func onHandler(w http.ResponseWriter, r *http.Request) {
	b, ok := lookupBulb(w, r)
	if !ok {
		return
	}
	if !reportStatus(w, C.apollo_light_on(&b.light)) {
		return
	}
	jsonResponse(w, http.StatusOK, map[string]string{"status": "on"})
}

func offHandler(w http.ResponseWriter, r *http.Request) {
	b, ok := lookupBulb(w, r)
	if !ok {
		return
	}
	if !reportStatus(w, C.apollo_light_off(&b.light)) {
		return
	}
	jsonResponse(w, http.StatusOK, map[string]string{"status": "off"})
}

func brightnessHandler(w http.ResponseWriter, r *http.Request) {
	b, ok := lookupBulb(w, r)
	if !ok {
		return
	}
	v, herr := parseBrightness(r)
	if herr != nil {
		jsonError(w, herr.status, herr.message)
		return
	}
	if !reportStatus(w, C.apollo_light_brightness(&b.light, C.int(v))) {
		return
	}
	jsonResponse(w, http.StatusOK, map[string]string{"status": fmt.Sprintf("brightness %d", v)})
}

func hsvHandler(w http.ResponseWriter, r *http.Request) {
	b, ok := lookupBulb(w, r)
	if !ok {
		return
	}
	h, s, v, herr := parseHSV(r)
	if herr != nil {
		jsonError(w, herr.status, herr.message)
		return
	}
	if !reportStatus(w, C.apollo_light_hsv(&b.light, C.int(h), C.int(s), C.int(v))) {
		return
	}
	jsonResponse(w, http.StatusOK, map[string]string{"status": fmt.Sprintf("hsv %d %d %d", h, s, v)})
}

func tempHandler(w http.ResponseWriter, r *http.Request) {
	b, ok := lookupBulb(w, r)
	if !ok {
		return
	}
	t, herr := parseTemp(r)
	if herr != nil {
		jsonError(w, herr.status, herr.message)
		return
	}
	if !reportStatus(w, C.apollo_light_color_temp(&b.light, C.int(t))) {
		return
	}
	jsonResponse(w, http.StatusOK, map[string]string{"status": fmt.Sprintf("temp %d", t)})
}

func main() {
	// Default stays the Kasa driver against the real lighta host/port.
	// APOLLO_SERVER_DRIVER may name another registered driver (e.g.
	// "debug") for hardware-free local testing; it changes nothing else.
	driver := os.Getenv("APOLLO_SERVER_DRIVER")
	if driver == "" {
		driver = "kasa"
	}
	if err := initBulb("lighta", "10.88.111.62", 9999, driver); err != nil {
		log.Fatal(err)
	}
	log.Println("Bulb initialized")

	http.HandleFunc("/api/on", onHandler)
	http.HandleFunc("/api/off", offHandler)
	http.HandleFunc("/api/brightness", brightnessHandler)
	http.HandleFunc("/api/hsv", hsvHandler)
	http.HandleFunc("/api/temp", tempHandler)

	log.Println("Apollo API running on :8080")
	log.Fatal(http.ListenAndServe(":8080", nil))
}

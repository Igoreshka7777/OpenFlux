package proxy

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestLabTicketBoundaries(t *testing.T) {
	now := time.Now().Unix()
	for _, tt := range []struct {
		name   string
		status int
		body   any
		ok     bool
	}{
		{"valid", 200, map[string]any{"created": now, "expires": now + 120, "turn": TURNCreds{Username: "test", Password: "test", Addresses: []string{"127.0.0.1:19302"}}}, true},
		{"unauthorized", 401, map[string]any{"private": "do-not-log"}, false},
		{"quota", 429, map[string]any{}, false},
		{"expired", 200, map[string]any{"created": now - 120, "expires": now}, false},
		{"malformed", 200, "bad", false},
		{"missing", 200, map[string]any{"created": now, "expires": now + 120}, false},
		{"oversized", 200, strings.Repeat("x", 17000), false},
	} {
		t.Run(tt.name, func(t *testing.T) {
			srv := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.Method != "POST" || r.Header.Get("Authorization") != "Bearer test-only" {
					t.Error("missing authenticated POST")
				}
				w.WriteHeader(tt.status)
				json.NewEncoder(w).Encode(tt.body)
			}))
			defer srv.Close()
			got, _, err := fetchLabTicket(context.Background(), srv.Client(), srv.URL, "test-only", now)
			if (err == nil) != tt.ok || (got != nil) != tt.ok {
				t.Fatalf("success mismatch: %v", err)
			}
			if err != nil && strings.Contains(err.Error(), "do-not-log") {
				t.Fatal("response body leaked")
			}
		})
	}
}

func TestLabMissingKeyDoesNotFallBackToAnonymous(t *testing.T) {
	SetServerLab("")
	t.Cleanup(func() {
		serverLab.Lock()
		serverLab.enabled = false
		serverLab.token = ""
		serverLab.cached = nil
		serverLab.Unlock()
	})
	creds, err := GetVKCreds("unused", nil, "", "", 0, 0, "", "")
	if creds != nil || err == nil || !strings.Contains(err.Error(), "Lab subscription") {
		t.Fatal("Lab must fail closed before network")
	}
}

func TestLabLateReleasePreservesNewSession(t *testing.T) {
	SetServerLabIdentity("test-password-long-enough", "device", "new-session")
	t.Cleanup(func() {
		serverLab.Lock()
		serverLab.enabled = false
		serverLab.token = ""
		serverLab.device = ""
		serverLab.session = ""
		serverLab.cached = nil
		serverLab.Unlock()
	})
	ReleaseServerLab("old-session")
	serverLab.Lock()
	defer serverLab.Unlock()
	if serverLab.session != "new-session" {
		t.Fatal("late release removed new session")
	}
}

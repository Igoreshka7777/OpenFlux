package proxy

import (
	"strings"
	"testing"
)

func TestVKAccountRequiredNoAnonymousFallback(t *testing.T) {
	SetVKCookieAuth(false, "", nil)
	got, err := GetVKCreds("unused", nil, "", "", 0, 0, "", "")
	if got != nil || err == nil || !strings.Contains(err.Error(), "VK_ACCOUNT_REQUIRED") {
		t.Fatal("unauthenticated startup must fail before network")
	}
}

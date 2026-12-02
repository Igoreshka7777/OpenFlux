package proxy

import (
 "strings"
 "testing"
)

func TestAccountOnlyRejectsAnonymousMode(t *testing.T) {
 SetVKCookieAuth(false, "", nil)
 t.Cleanup(func(){SetVKCookieAuth(false, "", nil)})
 creds, err := GetVKCreds("unused", nil, "", "", 0, 0, "", "")
 if creds != nil || err == nil || !strings.Contains(err.Error(), "VK_ACCOUNT_REQUIRED") {
  t.Fatalf("anonymous mode must fail before network access: creds=%v error=%v", creds != nil, err)
 }
}

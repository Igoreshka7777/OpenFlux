package proxy

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

const labEndpoint = "https://open-flux.ru/_openflux-ios-lab/credentials"

var serverLab struct {
	sync.Mutex
	enabled bool
	token   string
	cached  *TURNCreds
	expires int64
}

// Explicit private test mode. The VK session stays on the owner's server.
// A domain-separated key authorizes only the allowlisted test subscription.
func SetServerLab(password string) {
	serverLab.Lock()
	defer serverLab.Unlock()
	sum := sha256.Sum256([]byte("openflux-ios-lab-v1:" + password))
	token := hex.EncodeToString(sum[:])
	if len(password) < 16 {
		token = ""
	}
	if token != serverLab.token {
		serverLab.cached = nil
		serverLab.expires = 0
	}
	serverLab.enabled = true
	serverLab.token = token
}

func serverLabCredentials() (*TURNCreds, error, bool) {
	serverLab.Lock()
	defer serverLab.Unlock()
	if !serverLab.enabled {
		return nil, nil, false
	}
	if serverLab.token == "" {
		return nil, errors.New("Lab subscription key missing"), true
	}
	if serverLab.cached != nil && serverLab.expires > time.Now().Unix()+30 {
		copy := *serverLab.cached
		copy.Addresses = append([]string(nil), copy.Addresses...)
		return &copy, nil, true
	}
	ctx, cancel := context.WithTimeout(context.Background(), 55*time.Second)
	defer cancel()
	client := &http.Client{Timeout: 55 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	creds, expires, err := fetchLabTicket(ctx, client, labEndpoint, serverLab.token, time.Now().Unix())
	if err != nil {
		return nil, err, true
	}
	serverLab.cached = creds
	serverLab.expires = expires
	copy := *creds
	copy.Addresses = append([]string(nil), creds.Addresses...)
	return &copy, nil, true
}

func fetchLabTicket(ctx context.Context, client *http.Client, endpoint, token string, now int64) (*TURNCreds, int64, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, nil)
	if err != nil {
		return nil, 0, errors.New("Lab request invalid")
	}
	req.Header.Set("Authorization", "Bearer "+token)
	res, err := client.Do(req)
	if err != nil {
		return nil, 0, errors.New("Lab server unavailable")
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		return nil, 0, fmt.Errorf("Lab server HTTP %d", res.StatusCode)
	}
	data, err := io.ReadAll(io.LimitReader(res.Body, 16385))
	if err != nil || len(data) > 16384 {
		return nil, 0, errors.New("Lab response invalid")
	}
	var ticket struct {
		Created int64     `json:"created"`
		Expires int64     `json:"expires"`
		Turn    TURNCreds `json:"turn"`
	}
	if json.Unmarshal(data, &ticket) != nil || ticket.Created > now+30 || ticket.Expires <= now+30 || ticket.Expires > ticket.Created+300 || ticket.Turn.Username == "" || ticket.Turn.Password == "" || len(ticket.Turn.Addresses) == 0 {
		return nil, 0, errors.New("Lab credentials expired or incomplete")
	}
	for _, addr := range ticket.Turn.Addresses {
		host, port, e := net.SplitHostPort(addr)
		if e != nil || host == "" || port == "" || strings.ContainsAny(addr, "\r\n/") {
			return nil, 0, errors.New("Lab relay invalid")
		}
	}
	ticket.Turn.Address = ticket.Turn.Addresses[0]
	return &ticket.Turn, ticket.Expires, nil
}

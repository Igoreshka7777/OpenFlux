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

const labEndpoint = "https://open-flux.ru/_openflux-ios-recovery/credentials"

var serverLabFetch sync.Mutex

var serverLab struct {
	sync.Mutex
	enabled    bool
	token      string
	device     string
	session    string
	cached     *TURNCreds
	expires    int64
	leaseUntil time.Time
}

// Explicit private test mode. The VK session stays on the owner's server.
// A domain-separated key authorizes only the allowlisted test subscription.
func SetServerLab(password string) { SetServerLabIdentity(password, "", "") }

func SetServerLabIdentity(password, device, session string) {
	serverLab.Lock()
	defer serverLab.Unlock()
	sum := sha256.Sum256([]byte("openflux-ios-lab-v1:" + password))
	token := hex.EncodeToString(sum[:])
	if len(password) < 16 {
		token = ""
	}
	if token != serverLab.token || device != serverLab.device || session != serverLab.session {
		serverLab.cached = nil
		serverLab.expires = 0
	}
	serverLab.enabled = true
	serverLab.token = token
	serverLab.device = device
	serverLab.session = session
	serverLab.leaseUntil = time.Now().Add(90 * time.Second)
}

func serverLabCredentials() (*TURNCreds, error, bool) {
	// Serialise fetches, but never hold the state lock over network I/O:
	// a UI-thread configuration change must not wait for a 55-second request.
	serverLabFetch.Lock()
	defer serverLabFetch.Unlock()
	serverLab.Lock()
	if !serverLab.enabled {
		serverLab.Unlock()
		return nil, nil, false
	}
	if serverLab.token == "" {
		serverLab.Unlock()
		return nil, errors.New("Lab subscription key missing"), true
	}
	if serverLab.cached != nil && serverLab.expires > time.Now().Unix()+30 {
		copy := *serverLab.cached
		copy.Addresses = append([]string(nil), copy.Addresses...)
		serverLab.Unlock()
		return &copy, nil, true
	}
	token, device, session := serverLab.token, serverLab.device, serverLab.session
	serverLab.Unlock()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	client := &http.Client{Timeout: 20 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	creds, expires, err := fetchLabTicketIdentity(ctx, client, labEndpoint, token, device, session, time.Now().Unix())
	if err != nil {
		return nil, err, true
	}
	serverLab.Lock()
	defer serverLab.Unlock()
	if token != serverLab.token || session != serverLab.session || expires <= time.Now().Unix()+30 {
		return nil, errors.New("Lab session changed or expired during request"), true
	}
	serverLab.cached = creds
	serverLab.expires = expires
	copy := *creds
	copy.Addresses = append([]string(nil), creds.Addresses...)
	return &copy, nil, true
}

func fetchLabTicket(ctx context.Context, client *http.Client, endpoint, token string, now int64) (*TURNCreds, int64, error) {
	return fetchLabTicketIdentity(ctx, client, endpoint, token, "", "", now)
}

func fetchLabTicketIdentity(ctx context.Context, client *http.Client, endpoint, token, device, session string, now int64) (*TURNCreds, int64, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, nil)
	if err != nil {
		return nil, 0, errors.New("Lab request invalid")
	}
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("X-OpenFlux-Device", device)
	req.Header.Set("X-OpenFlux-Session", session)
	res, err := client.Do(req)
	if err != nil {
		return nil, 0, errors.New("Сервер не отвечает: проверяем DNS и сеть, затем повторяем")
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		if res.StatusCode == 409 {
			return nil, 0, errors.New("В звонке уже 10 устройств. Ожидаем свободное место.")
		}
		return nil, 0, fmt.Errorf("Сервер подключения временно недоступен (HTTP %d)", res.StatusCode)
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

// Release only the captured generation, after the old backend stopped. A late
// release cannot evict a new session on the same phone.
func ReleaseServerLab(expectedSession string) {
	serverLab.Lock()
	if expectedSession == "" || expectedSession != serverLab.session {
		serverLab.Unlock()
		return
	}
	token, device, session := serverLab.token, serverLab.device, serverLab.session
	serverLab.cached = nil
	serverLab.expires = 0
	serverLab.session = ""
	serverLab.Unlock()
	if device == "" || session == "" {
		return
	}
	go func() {
		for i := 0; i < 3; i++ {
			ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
			req, _ := http.NewRequestWithContext(ctx, http.MethodPost, strings.TrimSuffix(labEndpoint, "credentials")+"release", nil)
			req.Header.Set("Authorization", "Bearer "+token)
			req.Header.Set("X-OpenFlux-Device", device)
			req.Header.Set("X-OpenFlux-Session", session)
			client := &http.Client{Timeout: 3 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
			res, err := client.Do(req)
			ok := err == nil && res.StatusCode == 204
			if res != nil {
				res.Body.Close()
			}
			cancel()
			if ok {
				return
			}
			time.Sleep(time.Second)
		}
	}()
}

func ServerLabLeaseValid() bool {
	serverLab.Lock()
	defer serverLab.Unlock()
	return serverLab.session != "" && time.Now().Before(serverLab.leaseUntil)
}
func StartServerLabLeaseWatch() {
	serverLab.Lock()
	token, device, session := serverLab.token, serverLab.device, serverLab.session
	serverLab.Unlock()
	if session == "" || device == "" {
		return
	}
	go func() {
		for {
			serverLab.Lock()
			current := serverLab.session == session
			serverLab.Unlock()
			if !current {
				return
			}
			ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
			req, _ := http.NewRequestWithContext(ctx, http.MethodPost, strings.TrimSuffix(labEndpoint, "credentials")+"heartbeat", nil)
			req.Header.Set("Authorization", "Bearer "+token)
			req.Header.Set("X-OpenFlux-Device", device)
			req.Header.Set("X-OpenFlux-Session", session)
			client := &http.Client{Timeout: 6 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
			res, err := client.Do(req)
			ok := err == nil && res.StatusCode == 204
			if res != nil {
				res.Body.Close()
			}
			cancel()
			if ok {
				serverLab.Lock()
				if serverLab.session == session {
					serverLab.leaseUntil = time.Now().Add(90 * time.Second)
				}
				serverLab.Unlock()
			}
			time.Sleep(20 * time.Second)
		}
	}()
}

func AcquireServerLabLease() bool {
	_, err, enabled := serverLabCredentials()
	return enabled && err == nil
}

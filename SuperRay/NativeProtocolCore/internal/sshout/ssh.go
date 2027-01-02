package sshout

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"strconv"
	"strings"
	"sync"
	"time"

	"golang.org/x/crypto/ssh"
	"superray/nativecore/internal/common"
)

type Config struct {
	Type                 string          `json:"type"`
	Tag                  string          `json:"tag"`
	Server               string          `json:"server"`
	ServerPort           int             `json:"server_port"`
	User                 string          `json:"user"`
	Password             string          `json:"password"`
	PrivateKeyRaw        json.RawMessage `json:"private_key"`
	PrivateKeyPassphrase string          `json:"private_key_passphrase"`
	HostKey              []string        `json:"host_key"`
	HostKeyAlgorithms    []string        `json:"host_key_algorithms"`
	ClientVersion        string          `json:"client_version"`
}

type Outbound struct {
	cfg          Config
	privateKey   string
	signer       ssh.Signer
	hostKeys     []ssh.PublicKey
	hostKeyAlgos []string
	mu           sync.Mutex
	client       *ssh.Client
	clientStopCh chan struct{}
	closed       bool
}

func New(cfg Config) (*Outbound, error) {
	cfg.Server = strings.TrimSpace(cfg.Server)
	if cfg.Server == "" {
		return nil, errors.New("ssh: server address is empty")
	}
	if cfg.ServerPort <= 0 || cfg.ServerPort > 65535 {
		cfg.ServerPort = 22
	}
	cfg.User = strings.TrimSpace(cfg.User)
	if cfg.User == "" {
		cfg.User = "root"
	}

	var keyPEM string
	if len(cfg.PrivateKeyRaw) > 0 && string(cfg.PrivateKeyRaw) != "null" {
		var single string
		if err := json.Unmarshal(cfg.PrivateKeyRaw, &single); err == nil {
			keyPEM = strings.TrimSpace(single)
		} else {
			var lines []string
			if err2 := json.Unmarshal(cfg.PrivateKeyRaw, &lines); err2 == nil {
				keyPEM = strings.TrimSpace(strings.Join(lines, "\n"))
			}
		}
	}

	var parsedSigner ssh.Signer
	if keyPEM != "" {
		var err error
		parsedSigner, err = parseSSHPrivateKey(keyPEM, cfg.PrivateKeyPassphrase)
		if err != nil {
			return nil, fmt.Errorf("ssh: invalid private key: %w", err)
		}
	}

	var parsedHostKeys []ssh.PublicKey
	var inferredAlgos []string
	seenAlgo := make(map[string]bool)
	for idx, rawHK := range cfg.HostKey {
		cleanHK := strings.TrimSpace(rawHK)
		if cleanHK == "" {
			continue
		}
		pub, _, _, _, err := ssh.ParseAuthorizedKey([]byte(cleanHK))
		if err != nil {
			return nil, fmt.Errorf("ssh: invalid host_key[%d]: %w", idx, err)
		}
		parsedHostKeys = append(parsedHostKeys, pub)
		if t := pub.Type(); !seenAlgo[t] {
			seenAlgo[t] = true
			inferredAlgos = append(inferredAlgos, t)
		}
	}

	var algos []string
	for _, a := range cfg.HostKeyAlgorithms {
		if cleanA := strings.TrimSpace(a); cleanA != "" {
			algos = append(algos, cleanA)
		}
	}
	if len(algos) == 0 && len(inferredAlgos) > 0 {
		algos = inferredAlgos
	}

	return &Outbound{
		cfg:          cfg,
		privateKey:   keyPEM,
		signer:       parsedSigner,
		hostKeys:     parsedHostKeys,
		hostKeyAlgos: algos,
	}, nil
}

func parseSSHPrivateKey(pemText, passphrase string) (ssh.Signer, error) {
	raw := []byte(pemText)
	if passphrase != "" {
		return ssh.ParsePrivateKeyWithPassphrase(raw, []byte(passphrase))
	}
	return ssh.ParsePrivateKey(raw)
}

func (o *Outbound) Tag() string {
	return o.cfg.Tag
}

func (o *Outbound) buildClientConfig() (*ssh.ClientConfig, error) {
	var authMethods []ssh.AuthMethod
	if o.signer != nil {
		authMethods = append(authMethods, ssh.PublicKeys(o.signer))
	} else if o.privateKey != "" {
		signer, err := parseSSHPrivateKey(o.privateKey, o.cfg.PrivateKeyPassphrase)
		if err != nil {
			return nil, err
		}
		authMethods = append(authMethods, ssh.PublicKeys(signer))
	}
	if o.cfg.Password != "" {
		pw := o.cfg.Password
		authMethods = append(authMethods,
			ssh.Password(pw),
			ssh.KeyboardInteractive(func(_, _ string, questions []string, _ []bool) ([]string, error) {
				ans := make([]string, len(questions))
				for i := range questions {
					ans[i] = pw
				}
				return ans, nil
			}),
		)
	}
	if len(authMethods) == 0 {
		// Still allow none/empty password attempt if user configured passwordless SSH
		authMethods = append(authMethods, ssh.Password(""))
	}

	ver := strings.TrimSpace(o.cfg.ClientVersion)
	if ver != "" && !strings.HasPrefix(ver, "SSH-2.0-") {
		ver = "SSH-2.0-" + ver
	}

	hostKeyCb := ssh.InsecureIgnoreHostKey()
	if len(o.hostKeys) > 0 {
		allowed := o.hostKeys
		hostKeyCb = func(hostname string, _ net.Addr, key ssh.PublicKey) error {
			gotBytes := key.Marshal()
			for _, exp := range allowed {
				if bytes.Equal(gotBytes, exp.Marshal()) {
					return nil
				}
			}
			return fmt.Errorf("ssh: server %s host key (%s) does not match pinned host_key", hostname, key.Type())
		}
	}

	return &ssh.ClientConfig{
		User:              o.cfg.User,
		Auth:              authMethods,
		HostKeyCallback:   hostKeyCb,
		HostKeyAlgorithms: o.hostKeyAlgos,
		ClientVersion:     ver,
		Timeout:           12 * time.Second,
	}, nil
}

func (o *Outbound) getOrDialClient(ctx context.Context) (*ssh.Client, error) {
	o.mu.Lock()
	if o.closed {
		o.mu.Unlock()
		return nil, errors.New("ssh outbound closed")
	}
	existing := o.client
	o.mu.Unlock()

	if existing != nil {
		return existing, nil
	}

	sshCfg, err := o.buildClientConfig()
	if err != nil {
		return nil, err
	}

	addr := net.JoinHostPort(o.cfg.Server, strconv.Itoa(o.cfg.ServerPort))
	var d net.Dialer
	rawConn, err := d.DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, err
	}

	if dl, ok := ctx.Deadline(); ok {
		_ = rawConn.SetDeadline(dl)
	} else {
		_ = rawConn.SetDeadline(time.Now().Add(12 * time.Second))
	}

	c, chans, reqs, err := ssh.NewClientConn(rawConn, addr, sshCfg)
	_ = rawConn.SetDeadline(time.Time{})
	if err != nil {
		_ = rawConn.Close()
		return nil, err
	}
	newClient := ssh.NewClient(c, chans, reqs)

	o.mu.Lock()
	if o.closed {
		o.mu.Unlock()
		_ = newClient.Close()
		return nil, errors.New("ssh outbound closed")
	}
	if o.client != nil {
		// Another goroutine won the race
		winner := o.client
		o.mu.Unlock()
		_ = newClient.Close()
		return winner, nil
	}
	stopCh := make(chan struct{})
	o.client = newClient
	o.clientStopCh = stopCh
	o.mu.Unlock()

	// Background keepalive & teardown monitor with bounded 8s request timeout and clean cancellation
	go func(cl *ssh.Client, done <-chan struct{}) {
		ticker := time.NewTicker(25 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-done:
				return
			case <-ticker.C:
				errCh := make(chan error, 1)
				go func() {
					_, _, rErr := cl.SendRequest("keepalive@openssh.com", true, nil)
					errCh <- rErr
				}()
				select {
				case <-done:
					return
				case err := <-errCh:
					if err != nil {
						o.invalidateClient(cl)
						return
					}
				case <-time.After(8 * time.Second):
					o.invalidateClient(cl)
					return
				}
			}
		}
	}(newClient, stopCh)

	return newClient, nil
}

func (o *Outbound) invalidateClient(target *ssh.Client) {
	var stopCh chan struct{}
	o.mu.Lock()
	if o.client == target {
		o.client = nil
		stopCh = o.clientStopCh
		o.clientStopCh = nil
	}
	o.mu.Unlock()
	if stopCh != nil {
		close(stopCh)
	}
	if target != nil {
		_ = target.Close()
	}
}

func (o *Outbound) DialTCP(ctx context.Context, dst common.TargetAddr) (net.Conn, error) {
	cl, err := o.getOrDialClient(ctx)
	if err != nil {
		return nil, err
	}
	conn, err := cl.DialContext(ctx, "tcp", dst.String())
	if err != nil {
		// If underlying SSH transport broke (EOF), reconnect once transparently
		if strings.Contains(err.Error(), "EOF") || strings.Contains(err.Error(), "closed") {
			o.invalidateClient(cl)
			cl2, err2 := o.getOrDialClient(ctx)
			if err2 != nil {
				return nil, err2
			}
			return cl2.DialContext(ctx, "tcp", dst.String())
		}
		return nil, err
	}
	return conn, nil
}

func (o *Outbound) DialUDP(_ context.Context) (common.UDPSession, error) {
	return nil, common.ErrUDPNotSupported
}

func (o *Outbound) Close() error {
	o.mu.Lock()
	o.closed = true
	cl := o.client
	stopCh := o.clientStopCh
	o.client = nil
	o.clientStopCh = nil
	o.mu.Unlock()
	if stopCh != nil {
		close(stopCh)
	}
	if cl != nil {
		return cl.Close()
	}
	return nil
}

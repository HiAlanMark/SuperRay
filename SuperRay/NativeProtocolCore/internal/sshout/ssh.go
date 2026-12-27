package sshout

import (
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
	ClientVersion        string          `json:"client_version"`
}

type Outbound struct {
	cfg        Config
	privateKey string
	mu         sync.Mutex
	client     *ssh.Client
	closed     bool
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

	if keyPEM != "" {
		if _, err := parseSSHPrivateKey(keyPEM, cfg.PrivateKeyPassphrase); err != nil {
			return nil, fmt.Errorf("ssh: invalid private key: %w", err)
		}
	}

	return &Outbound{
		cfg:        cfg,
		privateKey: keyPEM,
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
	if o.privateKey != "" {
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

	return &ssh.ClientConfig{
		User:            o.cfg.User,
		Auth:            authMethods,
		HostKeyCallback: ssh.InsecureIgnoreHostKey(),
		ClientVersion:   ver,
		Timeout:         12 * time.Second,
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
	o.client = newClient
	o.mu.Unlock()

	// Background keepalive & teardown monitor
	go func(cl *ssh.Client) {
		ticker := time.NewTicker(25 * time.Second)
		defer ticker.Stop()
		for range ticker.C {
			_, _, err := cl.SendRequest("keepalive@openssh.com", true, nil)
			if err != nil {
				o.invalidateClient(cl)
				return
			}
		}
	}(newClient)

	return newClient, nil
}

func (o *Outbound) invalidateClient(target *ssh.Client) {
	o.mu.Lock()
	if o.client == target {
		o.client = nil
	}
	o.mu.Unlock()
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
	o.client = nil
	o.mu.Unlock()
	if cl != nil {
		return cl.Close()
	}
	return nil
}

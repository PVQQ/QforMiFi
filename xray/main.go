// QforMiFi's Linux-only client. Accept a single endpoint and no arbitrary
// Xray JSON, listener addresses, transports, plugins, or remote rule sets.
package main

import (
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net"
	"net/netip"
	"os"
	"os/signal"
	"regexp"
	"runtime"
	"runtime/debug"
	"syscall"

	"github.com/xtls/xray-core/transport/internet/reality"
	"github.com/xtls/xray-core/transport/internet/tls"
)

type config struct {
	Server, UUID, SNI, PublicKey, ShortID, Fingerprint string
	Port                                               uint32
	Probe, IPv6                                        bool
	LAN, DNS, ACL, GFW                                 string
}

var idPattern = regexp.MustCompile("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")
var hostPattern = regexp.MustCompile("^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$")

func (c config) validate() (*reality.Config, error) {
	if _, err := netip.ParseAddr(c.Server); err != nil && !hostPattern.MatchString(c.Server) {
		return nil, errors.New("invalid server")
	}
	if c.Port < 1 || c.Port > 65535 || !idPattern.MatchString(c.UUID) {
		return nil, errors.New("invalid port or UUID")
	}
	switch c.Fingerprint {
	case "chrome", "firefox", "safari", "random":
	default:
		return nil, errors.New("unsupported REALITY fingerprint")
	}
	if !hostPattern.MatchString(c.SNI) || len(c.SNI) > 253 || tls.GetFingerprint(c.Fingerprint) == nil {
		return nil, errors.New("invalid SNI or fingerprint")
	}
	pub, err := base64.RawURLEncoding.Strict().DecodeString(c.PublicKey)
	if err != nil || len(pub) != 32 {
		return nil, errors.New("invalid REALITY public key")
	}
	sid, err := hex.DecodeString(c.ShortID)
	if err != nil || len(sid) > 8 {
		return nil, errors.New("invalid REALITY short ID")
	}
	if !c.Probe {
		lan, err := netip.ParseAddr(c.LAN)
		if err != nil || !lan.Is4() || net.ParseIP(c.DNS) == nil || c.ACL == "" {
			return nil, errors.New("invalid LAN, DNS or ACL")
		}
	}
	id := make([]byte, 8)
	copy(id, sid)
	return &reality.Config{
		Fingerprint: c.Fingerprint, ServerName: c.SNI, PublicKey: pub, ShortId: id,
		SpiderX: "/", SpiderY: make([]int64, 10),
	}, nil
}

func run(path string, test bool) error {
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer f.Close()
	var c config
	dec := json.NewDecoder(f)
	dec.DisallowUnknownFields()
	if dec.Decode(&c) != nil || dec.Decode(new(any)) != io.EOF {
		return errors.New("invalid client configuration")
	}
	security, err := c.validate()
	if err != nil {
		return err
	}
	var e engine
	if !c.Probe {
		if e.rules, err = newRoutes(c.ACL, c.GFW); err != nil {
			return err
		}
	}
	if err = e.configure(c, security); err != nil {
		return errors.New("cannot configure Xray")
	}
	defer e.server.Close()
	if test {
		return nil
	}
	if err = e.server.Start(); err != nil {
		return fmt.Errorf("start listeners: %w", err)
	}
	if !c.Probe {
		closeDNS, err := e.rules.serveDNS("127.0.0.1:60054", net.JoinHostPort(c.LAN, "53"), net.JoinHostPort(c.DNS, "53"), e.exchange)
		if err != nil {
			return err
		}
		defer closeDNS()
	}
	stop := make(chan os.Signal, 1)
	signal.Notify(stop, os.Interrupt, syscall.SIGTERM)
	<-stop
	return nil
}

func main() {
	runtime.GOMAXPROCS(1)
	debug.SetMemoryLimit(24 << 20)
	version := flag.Bool("version", false, "show version")
	test := flag.Bool("test", false, "validate without binding listeners")
	path := flag.String("c", "", "path to private configuration")
	flag.Parse()
	if *version {
		fmt.Println("QforMiFi Xray v26.12.22 (RAW VLESS REALITY Vision)")
		return
	}
	if err := run(*path, *test); err != nil {
		fmt.Fprintln(os.Stderr, "xray:", err)
		os.Exit(1)
	}
}

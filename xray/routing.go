package main

import (
	"bufio"
	"context"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"net/netip"
	"os"
	"strings"
	"sync"
	"time"

	"golang.org/x/net/dns/dnsmessage"
)

const (
	maxDNSSize = 4096
	maxLearned = 4096
	// dnsmasq caps the TTL sent to clients at 60 seconds. Keep the decision
	// slightly longer so clients can still use a recently cached response.
	routeLife = 2 * time.Minute
)

type ruleList struct {
	names map[string]bool
	nets  []netip.Prefix
}

type learnedRoute struct {
	proxy bool
	until time.Time
}

type routes struct {
	defaultProxy  bool
	gfw           *gfwIndex
	direct, proxy ruleList
	mu            sync.RWMutex
	learned       map[netip.Addr]learnedRoute
}

// Validate in place, without splitting each name into newly allocated labels.
func validDomain(name []byte) bool {
	if len(name) == 0 || len(name) > 253 {
		return false
	}
	start := 0
	for i, c := range name {
		if c == '.' {
			if i == start || name[i-1] == '-' {
				return false
			}
			start = i + 1
			continue
		}
		if i-start >= 63 || (i == start && c == '-') || !(c >= 'a' && c <= 'z' || c >= '0' && c <= '9' || c == '-' || c == '_') {
			return false
		}
	}
	return start < len(name) && name[len(name)-1] != '-'
}

func (l *ruleList) add(line string) bool {
	if name, ok := strings.CutPrefix(line, "||"); ok {
		if !validDomain([]byte(name)) {
			return false
		}
		l.names[name] = true
		return true
	}
	p, err := netip.ParsePrefix(line)
	if err != nil {
		ip, err := netip.ParseAddr(line)
		if err != nil || ip.Zone() != "" {
			return false
		}
		p = netip.PrefixFrom(ip, ip.BitLen())
	}
	if p.Addr().Is4In6() && p.Bits() >= 96 {
		p = netip.PrefixFrom(p.Addr().Unmap(), p.Bits()-96)
	}
	l.nets = append(l.nets, p.Masked())
	return true
}

// The supervisor emits a default, a bypass section and a proxy section in
// that order. Never silently accept partial ACLs or unsupported syntax.
func newRoutes(acl, gfw string) (*routes, error) {
	f, err := os.Open(acl)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	bad := errors.New("invalid routing list")
	s := bufio.NewScanner(f)
	if !s.Scan() || s.Text() != "[proxy_all]" && s.Text() != "[bypass_all]" {
		return nil, bad
	}
	r := &routes{
		defaultProxy: s.Text() == "[proxy_all]",
		direct:       ruleList{names: make(map[string]bool)},
		proxy:        ruleList{names: make(map[string]bool)},
		learned:      make(map[netip.Addr]learnedRoute),
	}
	if !s.Scan() || s.Text() != "[bypass_list]" {
		return nil, bad
	}
	list := &r.direct
	for s.Scan() {
		if list == &r.direct && s.Text() == "[proxy_list]" {
			list = &r.proxy
		} else if !list.add(s.Text()) {
			return nil, bad
		}
	}
	if err := s.Err(); err != nil {
		return nil, err
	}
	if list != &r.proxy {
		return nil, bad
	}
	if gfw != "" {
		if r.defaultProxy || len(r.proxy.names) != 0 || len(r.proxy.nets) != 0 {
			return nil, bad
		}
		r.gfw, err = loadGFW(gfw)
		if err != nil {
			return nil, err
		}
	}
	return r, nil
}

func (r *routes) domainProxy(name string) bool {
	name = strings.TrimSuffix(strings.ToLower(name), ".")
	if r.gfw != nil {
		return r.gfw.match(name, r.direct.names)
	}
	// Match whole labels. A proxy rule wins even if a more specific name
	// also appears in the direct list.
	proxy := r.defaultProxy
	for name != "" {
		if r.proxy.names[name] {
			return true
		}
		if r.direct.names[name] {
			proxy = false
		}
		_, name, _ = strings.Cut(name, ".")
	}
	return proxy
}

func (r *routes) useProxy(ip netip.Addr) bool {
	ip = ip.Unmap()
	// Preserve the original ACL priority for explicit IP ranges.
	for _, p := range r.direct.nets {
		if p.Contains(ip) {
			return false
		}
	}
	for _, p := range r.proxy.nets {
		if p.Contains(ip) {
			return true
		}
	}
	r.mu.RLock()
	entry, ok := r.learned[ip]
	r.mu.RUnlock()
	if ok && time.Now().Before(entry.until) {
		return entry.proxy
	}
	return r.defaultProxy
}

// Only learn addresses owned by the question or its CNAME chain. Ignore
// unrelated answers, glue, negative responses and partial replies.
func (r *routes) learn(msg *dnsmessage.Message, proxy bool) bool {
	q := msg.Questions[0]
	if msg.Truncated || msg.RCode != dnsmessage.RCodeSuccess ||
		q.Type != dnsmessage.TypeA && q.Type != dnsmessage.TypeAAAA {
		return true
	}
	// No need to remember direct answers in bypass mode. A new direct
	// response must never displace an unexpired proxy decision.
	if !r.defaultProxy && !proxy {
		return true
	}
	aliases := make(map[string]string)
	for _, a := range msg.Answers {
		if c, ok := a.Body.(*dnsmessage.CNAMEResource); ok && a.Header.Class == dnsmessage.ClassINET {
			aliases[strings.ToLower(a.Header.Name.String())] = strings.ToLower(c.CNAME.String())
		}
	}
	name := strings.ToLower(q.Name.String())
	for n := 0; aliases[name] != ""; n++ {
		if n >= len(aliases) {
			return false
		}
		name = aliases[name]
	}
	var ips []netip.Addr
	for _, a := range msg.Answers {
		if a.Header.Class != dnsmessage.ClassINET || a.Header.Type != q.Type ||
			!strings.EqualFold(a.Header.Name.String(), name) {
			continue
		}
		switch b := a.Body.(type) {
		case *dnsmessage.AResource:
			ips = append(ips, netip.AddrFrom4(b.A))
		case *dnsmessage.AAAAResource:
			ips = append(ips, netip.AddrFrom16(b.AAAA).Unmap())
		}
	}
	if len(ips) == 0 {
		return true
	}
	now := time.Now()
	r.mu.Lock()
	defer r.mu.Unlock()
	if len(r.learned)+len(ips) > maxLearned {
		for ip, entry := range r.learned {
			if !now.Before(entry.until) {
				delete(r.learned, ip)
			}
		}
	}
	for _, ip := range ips {
		old, ok := r.learned[ip]
		if ok && old.proxy && !proxy && now.Before(old.until) {
			continue
		}
		if !ok && len(r.learned) >= maxLearned {
			// Never give the client an address that could bypass the
			// proxy because its routing decision could not be stored.
			return false
		}
		r.learned[ip] = learnedRoute{proxy, now.Add(routeLife)}
	}
	return true
}

type dnsExchange func(context.Context, bool, string, []byte, bool) ([]byte, error)

type dnsForwarder struct {
	routes         *routes
	direct, remote string
	exchange       dnsExchange
}

func (d dnsForwarder) reply(ctx context.Context, packet []byte) []byte {
	var req, res dnsmessage.Message
	if len(packet) > maxDNSSize || req.Unpack(packet) != nil || req.Response ||
		req.OpCode != 0 || len(req.Questions) != 1 || req.Questions[0].Class != dnsmessage.ClassINET {
		return nil
	}
	q := req.Questions[0]
	// As on the SS path, GFW mode never sends reverse lookups to the remote resolver.
	proxy := (d.routes.gfw == nil || q.Type != dnsmessage.TypePTR) && d.routes.domainProxy(q.Name.String())
	addr := d.direct
	if proxy {
		addr = d.remote
	}
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	// A truncated UDP reply may end mid-record. Validate the header and
	// complete question before retrying once on the same path over TCP.
	for _, tcp := range []bool{false, true} {
		raw, err := d.exchange(ctx, proxy, addr, packet, tcp)
		if err != nil || len(raw) > maxDNSSize {
			break
		}
		var parser dnsmessage.Parser
		h, err := parser.Start(raw)
		if err != nil || !h.Response || h.OpCode != req.OpCode || h.ID != req.ID {
			break
		}
		a, err := parser.Question()
		if err != nil || a.Type != q.Type || a.Class != q.Class ||
			!strings.EqualFold(a.Name.String(), q.Name.String()) || parser.SkipQuestion() != dnsmessage.ErrSectionDone {
			break
		}
		if h.Truncated {
			continue
		}
		if res.Unpack(raw) == nil && d.routes.learn(&res, proxy) {
			// Keep the wire representation, including EDNS and unknown records.
			return raw
		}
		break
	}
	// No second query to a different upstream, even on failure.
	fail := dnsmessage.Message{
		Header: dnsmessage.Header{
			ID: req.ID, Response: true, RCode: dnsmessage.RCodeServerFailure,
			RecursionDesired: req.RecursionDesired, RecursionAvailable: true,
		},
		Questions: req.Questions,
	}
	raw, _ := fail.Pack()
	return raw
}

func (d dnsForwarder) serveTCP(ctx context.Context, conn net.Conn) {
	defer conn.Close()
	stop := context.AfterFunc(ctx, func() { conn.Close() })
	defer stop()
	var size [2]byte
	for i := 0; i < 32; i++ {
		conn.SetDeadline(time.Now().Add(8 * time.Second))
		if _, err := io.ReadFull(conn, size[:]); err != nil {
			return
		}
		n := int(binary.BigEndian.Uint16(size[:]))
		if n < 12 || n > maxDNSSize {
			return
		}
		msg := make([]byte, n)
		if _, err := io.ReadFull(conn, msg); err != nil {
			return
		}
		answer := d.reply(ctx, msg)
		if len(answer) == 0 {
			return
		}
		binary.BigEndian.PutUint16(size[:], uint16(len(answer)))
		if _, err := conn.Write(append(size[:], answer...)); err != nil {
			return
		}
	}
}

// Listen behind dnsmasq. Use separate worker limits so TCP clients holding
// idle connections cannot starve UDP or create unbounded outbound sessions.
func (r *routes) serveDNS(listen, directDNS, remoteDNS string, exchange func(context.Context, bool, string, []byte, bool) ([]byte, error)) (func(), error) {
	udp, err := net.ListenPacket("udp", listen)
	if err != nil {
		return nil, err
	}
	tcp, err := net.Listen("tcp", udp.LocalAddr().String())
	if err != nil {
		udp.Close()
		return nil, err
	}
	ctx, cancel := context.WithCancel(context.Background())
	d := dnsForwarder{r, directDNS, remoteDNS, exchange}
	go func() {
		slots := make(chan struct{}, 24)
		var buf [maxDNSSize + 1]byte
		for {
			n, peer, err := udp.ReadFrom(buf[:])
			if err != nil {
				return
			}
			if n > maxDNSSize {
				continue
			}
			select {
			case slots <- struct{}{}:
				go func(packet []byte) {
					defer func() { <-slots }()
					if answer := d.reply(ctx, packet); len(answer) != 0 {
						udp.WriteTo(answer, peer)
					}
				}(append([]byte(nil), buf[:n]...))
			default:
			}
		}
	}()
	go func() {
		slots := make(chan struct{}, 8)
		for {
			conn, err := tcp.Accept()
			if err != nil {
				return
			}
			select {
			case slots <- struct{}{}:
				go func() {
					defer func() { <-slots }()
					d.serveTCP(ctx, conn)
				}()
			default:
				conn.Close()
			}
		}
	}()
	return func() {
		cancel()
		udp.Close()
		tcp.Close()
	}, nil
}

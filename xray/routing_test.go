package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"net/netip"
	"os"
	"path/filepath"
	"testing"
	"time"

	"golang.org/x/net/dns/dnsmessage"
)

func testACL(t *testing.T, text string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "rules.acl")
	if err := os.WriteFile(path, []byte(text), 0600); err != nil {
		t.Fatal(err)
	}
	return path
}

func testRoutes(t *testing.T, policy string) *routes {
	t.Helper()
	acl := "[" + policy + "]\n[bypass_list]\n||direct.test\n||one.proxy.test\n192.0.2.1\n" +
		"[proxy_list]\n||proxy.test\n||two.direct.test\n192.0.2.0/24\n2001:db8:1::/64\n"
	r, err := newRoutes(testACL(t, acl), "")
	if err != nil {
		t.Fatal(err)
	}
	return r
}

func TestACL(t *testing.T) {
	for _, text := range []string{
		"", "[bypass_all]\n[bypass_list]\n", "[unknown]\n[bypass_list]\n[proxy_list]\n",
		"[proxy_all]\n[proxy_list]\n[bypass_list]\n", "[proxy_all]\n[bypass_list]\n[proxy_list]\n[proxy_list]\n",
		"[proxy_all]\n[bypass_list]\n10.1.2.3/42\n[proxy_list]\n",
		"[proxy_all]\n[bypass_list]\n||example..com\n[proxy_list]\n",
		"[proxy_all]\n[bypass_list]\n[proxy_list]\n||bad/host\n",
	} {
		if _, err := newRoutes(testACL(t, text), ""); err == nil {
			t.Errorf("invalid list accepted: %q", text)
		}
	}
	for _, policy := range []string{"bypass_all", "proxy_all"} {
		r := testRoutes(t, policy)
		wantDefault := policy == "proxy_all"
		for name, want := range map[string]bool{
			"proxy.test": true, "One.PrOxY.test.": true, "two.direct.test": true,
			"a.direct.test": false, "notproxy.test": wantDefault, "test": wantDefault,
		} {
			if r.domainProxy(name) != want {
				t.Errorf("%s: %s expected proxy=%v", policy, name, want)
			}
		}
		for addr, want := range map[string]bool{
			"192.0.2.1": false, "::ffff:192.0.2.1": false, "192.0.2.2": true,
			"2001:db8:1::123": true, "2001:db8:2::123": wantDefault,
		} {
			if r.useProxy(netip.MustParseAddr(addr)) != want {
				t.Errorf("%s: %s expected proxy=%v", policy, addr, want)
			}
		}
	}
}

func routeQuery(name string, typ dnsmessage.Type) dnsmessage.Message {
	return dnsmessage.Message{
		Header: dnsmessage.Header{ID: 123, RecursionDesired: true},
		Questions: []dnsmessage.Question{{
			Name: dnsmessage.MustNewName(name), Type: typ, Class: dnsmessage.ClassINET,
		}},
	}
}

func routeRecord(name string, body dnsmessage.ResourceBody) dnsmessage.Resource {
	return dnsmessage.Resource{
		Header: dnsmessage.ResourceHeader{Name: dnsmessage.MustNewName(name), Class: dnsmessage.ClassINET, TTL: 300},
		Body:   body,
	}
}

func routePack(t *testing.T, m dnsmessage.Message) []byte {
	t.Helper()
	buf, err := m.Pack()
	if err != nil {
		t.Fatal(err)
	}
	return buf
}

func TestDNSRouting(t *testing.T) {
	r := testRoutes(t, "bypass_all")
	msg := routeQuery("www.proxy.test.", dnsmessage.TypeA)
	query := routePack(t, msg)
	msg.Response = true
	ip := netip.MustParseAddr("203.0.113.4")
	unrelated := netip.MustParseAddr("203.0.113.5")
	msg.Answers = []dnsmessage.Resource{
		routeRecord("CDN.test.", &dnsmessage.AResource{A: ip.As4()}),
		routeRecord("www.proxy.test.", &dnsmessage.CNAMEResource{CNAME: dnsmessage.MustNewName("cdn.test.")}),
		routeRecord("else.test.", &dnsmessage.AResource{A: unrelated.As4()}),
	}
	calls := 0
	d := dnsForwarder{r, "lan:53", "remote:53", func(_ context.Context, proxy bool, addr string, _ []byte, _ bool) ([]byte, error) {
		calls++
		if !proxy || addr != "remote:53" {
			t.Fatal("proxy DNS sent to the wrong resolver")
		}
		return routePack(t, msg), nil
	}}
	var got dnsmessage.Message
	if got.Unpack(d.reply(context.Background(), query)) != nil || got.RCode != dnsmessage.RCodeSuccess || calls != 1 {
		t.Fatal("proxy DNS failed")
	}
	if !r.useProxy(ip) || r.useProxy(unrelated) {
		t.Fatal("expected only the CNAME target to be learned")
	}
	r.learned[ip] = learnedRoute{true, time.Now().Add(-time.Second)}
	if r.useProxy(ip) {
		t.Fatal("expired proxy route retained")
	}
}

func TestDNSDirectAndSharedAddress(t *testing.T) {
	r := testRoutes(t, "proxy_all")
	ip := netip.MustParseAddr("2001:db8:2::23")
	lookup := func(name string, viaProxy bool) {
		t.Helper()
		m := routeQuery(name, dnsmessage.TypeAAAA)
		request := routePack(t, m)
		m.Response = true
		m.Answers = []dnsmessage.Resource{routeRecord(name, &dnsmessage.AAAAResource{AAAA: ip.As16()})}
		d := dnsForwarder{r, "lan:53", "remote:53", func(_ context.Context, proxy bool, addr string, _ []byte, _ bool) ([]byte, error) {
			if proxy != viaProxy || !proxy && addr != "lan:53" || proxy && addr != "remote:53" {
				t.Fatal("wrong resolver")
			}
			return routePack(t, m), nil
		}}
		var answer dnsmessage.Message
		if answer.Unpack(d.reply(context.Background(), request)) != nil || answer.RCode != dnsmessage.RCodeSuccess {
			t.Fatal("request failed")
		}
	}
	lookup("direct.test.", false)
	if r.useProxy(ip) {
		t.Fatal("failed to learn direct IPv6 address")
	}
	lookup("proxy.test.", true)
	lookup("direct.test.", false)
	if !r.useProxy(ip) {
		t.Fatal("direct response overrode an active proxy route")
	}
}

func TestDNSFailsClosed(t *testing.T) {
	r := testRoutes(t, "bypass_all")
	ip := netip.MustParseAddr("203.0.113.4")
	q := routeQuery("proxy.test.", dnsmessage.TypeA)
	request := routePack(t, q)
	for _, fault := range []string{"error", "id", "name", "type", "not-response", "overload"} {
		m := routeQuery("proxy.test.", dnsmessage.TypeA)
		m.Response = true
		m.Answers = []dnsmessage.Resource{routeRecord("proxy.test.", &dnsmessage.AResource{A: ip.As4()})}
		calls := 0
		d := dnsForwarder{r, "lan:53", "remote:53", func(_ context.Context, proxy bool, _ string, _ []byte, _ bool) ([]byte, error) {
			calls++
			if !proxy {
				t.Fatal("failed over to direct DNS")
			}
			switch fault {
			case "error":
				return nil, errors.New("unreachable")
			case "id":
				m.ID++
			case "name":
				m.Questions[0].Name = dnsmessage.MustNewName("wrong.test.")
			case "type":
				m.Questions[0].Type = dnsmessage.TypeAAAA
			case "not-response":
				m.Response = false
			case "overload":
				for i := 0; i < maxLearned; i++ {
					key := netip.AddrFrom4([4]byte{10, 1, byte(i >> 8), byte(i)})
					r.learned[key] = learnedRoute{true, time.Now().Add(routeLife)}
				}
			}
			return routePack(t, m), nil
		}}
		var got dnsmessage.Message
		if got.Unpack(d.reply(context.Background(), request)) != nil ||
			got.RCode != dnsmessage.RCodeServerFailure || calls != 1 || r.useProxy(ip) {
			t.Errorf("%s: wrong response or unexpected routing entry", fault)
		}
	}
}

func TestDNSLoopback(t *testing.T) {
	r := testRoutes(t, "bypass_all")
	socket, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	listen := socket.Addr().String()
	socket.Close()
	stop, err := r.serveDNS(listen, "lan:53", "remote:53", func(_ context.Context, _ bool, _ string, packet []byte, _ bool) ([]byte, error) {
		var m dnsmessage.Message
		if err := m.Unpack(packet); err != nil {
			return nil, err
		}
		m.Response = true
		return m.Pack()
	})
	if err != nil {
		t.Fatal(err)
	}
	defer stop()
	raw := routePack(t, routeQuery("direct.test.", dnsmessage.TypeA))
	for _, proto := range []string{"tcp", "udp"} {
		conn, err := net.DialTimeout(proto, listen, 2*time.Second)
		if err != nil {
			t.Fatal(err)
		}
		conn.SetDeadline(time.Now().Add(2 * time.Second))
		packet := raw
		if proto == "tcp" {
			packet = append(binary.BigEndian.AppendUint16(nil, uint16(len(raw))), raw...)
		}
		if _, err := conn.Write(packet); err != nil {
			t.Fatal(err)
		}
		res := make([]byte, len(packet))
		if _, err := io.ReadFull(conn, res); err != nil {
			t.Fatal(err)
		}
		conn.Close()
		if proto == "tcp" {
			if int(binary.BigEndian.Uint16(res)) != len(raw) {
				t.Fatal("wrong TCP frame length")
			}
			res = res[2:]
		}
		var response dnsmessage.Message
		if response.Unpack(res) != nil || !response.Response || response.ID != 123 {
			t.Fatal("invalid loopback response")
		}
	}
}

func TestDNSTruncatedRetry(t *testing.T) {
	for _, tc := range []struct {
		policy, name, resolver string
		proxy                  bool
	}{
		{"bypass_all", "proxy.test.", "remote:53", true},
		{"proxy_all", "direct.test.", "lan:53", false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := testRoutes(t, tc.policy)
			ip := netip.MustParseAddr("203.0.113.8")
			m := routeQuery(tc.name, dnsmessage.TypeA)
			req := routePack(t, m)
			m.Response = true
			m.Answers = []dnsmessage.Resource{routeRecord(tc.name, &dnsmessage.AResource{A: ip.As4()})}
			complete := routePack(t, m)
			m.Truncated = true
			partial := routePack(t, m)
			calls := 0
			d := dnsForwarder{r, "lan:53", "remote:53", func(_ context.Context, proxy bool, addr string, packet []byte, tcp bool) ([]byte, error) {
				calls++
				if calls > 2 || tcp != (calls == 2) || proxy != tc.proxy || addr != tc.resolver || !bytes.Equal(packet, req) {
					t.Fatal("retry changed resolver, route, transport order or query")
				}
				if !tcp {
					// A resolver may truncate in the middle of the answer.
					return partial[:len(partial)-1], nil
				}
				return complete, nil
			}}
			if !bytes.Equal(d.reply(context.Background(), req), complete) || calls != 2 || r.useProxy(ip) != tc.proxy {
				t.Fatal("did not learn the complete reply from the TCP retry")
			}
		})
	}
}

func TestDNSTruncatedFailsClosed(t *testing.T) {
	for _, fault := range []string{"udp-id", "udp-name", "udp-extra-question", "udp-incomplete-question", "tcp-id", "tcp-type", "tcp-error", "tcp-truncated"} {
		t.Run(fault, func(t *testing.T) {
			r := testRoutes(t, "bypass_all")
			ip := netip.MustParseAddr("203.0.113.9")
			req := routePack(t, routeQuery("proxy.test.", dnsmessage.TypeA))
			calls := 0
			d := dnsForwarder{r, "lan:53", "remote:53", func(_ context.Context, proxy bool, addr string, _ []byte, tcp bool) ([]byte, error) {
				calls++
				if calls > 2 || tcp != (calls == 2) || !proxy || addr != "remote:53" {
					t.Fatal("unexpected path or retry")
				}
				msg := routeQuery("proxy.test.", dnsmessage.TypeA)
				msg.Response = true
				msg.Truncated = !tcp
				msg.Answers = []dnsmessage.Resource{routeRecord("proxy.test.", &dnsmessage.AResource{A: ip.As4()})}
				if !tcp {
					switch fault {
					case "udp-id":
						msg.ID++
					case "udp-name":
						msg.Questions[0].Name = dnsmessage.MustNewName("wrong.test.")
					case "udp-extra-question":
						msg.Questions = append(msg.Questions, msg.Questions[0])
					case "udp-incomplete-question":
						return routePack(t, msg)[:len(req)-1], nil
					}
				} else {
					switch fault {
					case "tcp-id":
						msg.ID++
					case "tcp-type":
						msg.Questions[0].Type = dnsmessage.TypeAAAA
					case "tcp-error":
						return nil, errors.New("TCP connection failed")
					case "tcp-truncated":
						msg.Truncated = true
					}
				}
				return routePack(t, msg), nil
			}}
			wantCalls := 1
			if fault[:3] == "tcp" {
				wantCalls = 2
			}
			var got dnsmessage.Message
			if got.Unpack(d.reply(context.Background(), req)) != nil || got.RCode != dnsmessage.RCodeServerFailure ||
				calls != wantCalls || r.useProxy(ip) {
				t.Fatal("invalid response accepted or learned, or wrong retry count")
			}
		})
	}
}

package main

import (
	"context"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"runtime"
	"runtime/debug"
	"strings"
	"testing"
	"time"

	"golang.org/x/net/dns/dnsmessage"
)

const gfwACL = "[bypass_all]\n[bypass_list]\n||mobile.hotspot\n||hotspot.webui\n[proxy_list]\n"

func TestGFWList(t *testing.T) {
	acl := testACL(t, gfwACL)
	path := testACL(t, "a.test\nhotspot\nin-addr.arpa\ninternal\nip6.arpa\nlan\nlocal\nlocalhost\nproxy.example\nwebui\nz.test\n")
	r, err := newRoutes(acl, path)
	if err != nil {
		t.Fatal(err)
	}
	for name, want := range map[string]bool{
		"a.test": true, "z.test.": true, "UPPER.Proxy.EXAMPLE.": true,
		"sub.host.proxy.example": true, "notproxy.example": false, "proxy.example.test": false,
		"example": false, "unknown.net": false, ".": false,
		"mobile.hotspot": false, "ap.mobile.hotspot.": false, "hotspot.webui.": false, "ap.hotspot.webui": false,
		"1.0.0.127.in-addr.arpa": false, "c.f.ip6.arpa": false,
		"LocalHost.": false, "home.local": false, "admin.lan": false, "first.internal": false,
	} {
		if r.domainProxy(name) != want {
			t.Errorf("%s: expected proxy=%v", name, want)
		}
	}
	normal, err := newRoutes(acl, "")
	if err != nil || normal.gfw != nil || normal.domainProxy("a.test") {
		t.Fatal("unexpected GFW lookup outside GFW mode")
	}
	for _, incompatible := range []string{strings.Replace(gfwACL, "bypass_all", "proxy_all", 1), gfwACL + "||proxy.test\n", gfwACL + "192.0.2.1\n"} {
		if _, err := newRoutes(testACL(t, incompatible), path); err == nil {
			t.Fatal("accepted conflicting proxy rules")
		}
	}
}

func TestGFWRejectBrokenList(t *testing.T) {
	acl := testACL(t, gfwACL)
	var many strings.Builder
	for i := 0; i <= maxGFWNames; i++ {
		fmt.Fprintf(&many, "%05d.test\n", i)
	}
	for i, body := range []string{
		"", "one.test", "one.test\nmissing-lf", "a\n\n", "bad..name\n", ".bad\n", "bad.\n", "bad-.name\n", "-bad.name\n",
		"host\x00.test\n", "A.test\n", "a\r\n", "*.bad.test\n", "b.test\na.test\n", "a.test\na.test\n",
		strings.Repeat("a", 64) + ".test\n", strings.Repeat("name.", 51) + "x\n",
		many.String(), strings.Repeat("a", maxGFWBytes) + "\n",
	} {
		if _, err := newRoutes(acl, testACL(t, body)); err == nil {
			t.Errorf("accepted invalid list at index %d", i)
		}
	}
	if err := os.Symlink(testACL(t, "proxy.test\n"), acl+".link"); err != nil {
		t.Fatal(err)
	}
	if _, err := newRoutes(acl, acl+".link"); err == nil {
		t.Fatal("followed a GFW symlink")
	}
	if _, err := newRoutes(acl, acl+".missing"); err == nil {
		t.Fatal("accepted missing GFW list")
	}
}

func TestGFWDNS(t *testing.T) {
	r, err := newRoutes(testACL(t, gfwACL), testACL(t, "proxy.test\n"))
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		name, address string
		proxy         bool
	}{
		{"www.Proxy.Test.", "203.0.113.2", true},
		{"proxy.test.", "2001:db8::2", true},
		{"notproxy.test.", "203.0.113.3", false},
		{"other.test.", "2001:db8::3", false},
	} {
		ip := netip.MustParseAddr(tc.address)
		typ, body := dnsmessage.TypeAAAA, dnsmessage.ResourceBody(&dnsmessage.AAAAResource{AAAA: ip.As16()})
		if ip.Is4() {
			typ, body = dnsmessage.TypeA, &dnsmessage.AResource{A: ip.As4()}
		}
		q := routeQuery(tc.name, typ)
		request := routePack(t, q)
		q.Response = true
		q.Answers = []dnsmessage.Resource{routeRecord(tc.name, body)}
		d := dnsForwarder{r, "lan:53", "remote:53", func(_ context.Context, proxy bool, addr string, _ []byte, _ bool) ([]byte, error) {
			if proxy != tc.proxy || proxy && addr != "remote:53" || !proxy && addr != "lan:53" {
				t.Fatal("wrong resolver", tc.name, addr)
			}
			return routePack(t, q), nil
		}}
		var res dnsmessage.Message
		if res.Unpack(d.reply(context.Background(), request)) != nil || res.RCode != dnsmessage.RCodeSuccess || r.useProxy(ip) != tc.proxy {
			t.Error("wrong route", tc)
		}
	}
	reverse := routeQuery("proxy.test.", dnsmessage.TypePTR)
	local := dnsForwarder{r, "lan:53", "remote:53", func(_ context.Context, proxy bool, addr string, _ []byte, _ bool) ([]byte, error) {
		if proxy || addr != "lan:53" {
			t.Fatal("forwarded a PTR lookup")
		}
		reverse.Response = true
		return routePack(t, reverse), nil
	}}
	if local.reply(context.Background(), routePack(t, reverse)) == nil {
		t.Fatal("missing PTR answer")
	}
	calls := 0
	d := dnsForwarder{r, "lan:53", "remote:53", func(_ context.Context, proxy bool, addr string, _ []byte, _ bool) ([]byte, error) {
		calls++
		if !proxy || addr != "remote:53" {
			t.Fatal("GFW DNS fell back to LAN")
		}
		return nil, errors.New("upstream down")
	}}
	var res dnsmessage.Message
	q := routePack(t, routeQuery("proxy.test.", dnsmessage.TypeA))
	if res.Unpack(d.reply(context.Background(), q)) != nil || res.RCode != dnsmessage.RCodeServerFailure || calls != 1 {
		t.Fatal("missing SERVFAIL or unexpected retry")
	}
}

// GFW_TEST_LIST points to the decompressed suffix list. Count heap allocations
// separately from process RSS and the list on tmpfs.
func TestGFWMemory(t *testing.T) {
	path := os.Getenv("GFW_TEST_LIST")
	if path == "" {
		t.Skip("set GFW_TEST_LIST to a compiled domain list")
	}
	var before, after runtime.MemStats
	runtime.GC()
	runtime.ReadMemStats(&before)
	index, err := loadGFW(path)
	if err != nil {
		t.Fatal(err)
	}
	runtime.ReadMemStats(&after)
	n := len(index.starts) - 1
	t.Logf("%d domains, %d bytes of index data, %d bytes allocated during loading", n, len(index.data)+4*len(index.starts), after.TotalAlloc-before.TotalAlloc)
	if len(index.data)+4*len(index.starts) > 1<<20 {
		t.Fatal("index storage exceeds 1 MiB")
	}
	for i := 0; i < n; i++ {
		name := string(index.data[index.starts[i] : index.starts[i+1]-1])
		if !index.contains(name) {
			t.Fatalf("domain at offset %d not found", i)
		}
	}
	r := routes{gfw: index}
	if allocs := testing.AllocsPerRun(1000, func() { r.domainProxy("subdomain.example.test.") }); allocs != 0 {
		t.Errorf("lowercase lookup takes %.1f allocations", allocs)
	}
}

// tests/gfw-memory.py runs each sample in a fresh native process. Configure
// the same engine and routing defaults without binding the hotspot ports.
func TestGFWProcessMemory(t *testing.T) {
	if os.Getenv("GFW_RSS_SAMPLE") != "yes" {
		t.Skip("run via tests/gfw-memory.py")
	}
	defer runtime.GOMAXPROCS(runtime.GOMAXPROCS(1))
	defer debug.SetMemoryLimit(debug.SetMemoryLimit(24 << 20))
	c := config{
		Server: "192.0.2.1", Port: 443, SNI: "example.com", Fingerprint: "chrome",
		UUID: "00000000-0000-4000-8000-000000000001", ShortID: "1234",
		PublicKey: "AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA",
		LAN:       "192.168.1.1", DNS: "1.1.1.1", ACL: testACL(t, gfwACL), GFW: os.Getenv("GFW_TEST_LIST"),
	}
	security, err := c.validate()
	if err != nil {
		t.Fatal(err)
	}
	var e engine
	if e.rules, err = newRoutes(c.ACL, c.GFW); err != nil {
		t.Fatal(err)
	}
	if err = e.configure(c, security); err != nil {
		t.Fatal(err)
	}
	defer e.server.Close()
	for i := 0; i < 10000; i++ {
		if e.rules.domainProxy("spotify.com.") != (c.GFW != "") || e.rules.domainProxy("other.test.invalid.") {
			t.Fatal("classification failure")
		}
	}
	runtime.GC()
	time.Sleep(60 * time.Millisecond)
	out, err := os.ReadFile("/proc/self/smaps_rollup")
	if err != nil {
		t.Fatal(err)
	}
	for _, line := range strings.Split(string(out), "\n") {
		if strings.HasPrefix(line, "Rss:") || strings.HasPrefix(line, "Pss:") {
			fmt.Println(line)
		}
	}
	runtime.KeepAlive(e.rules)
}

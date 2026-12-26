package main

import (
	"strings"
	"testing"
)

func TestClientSettings(t *testing.T) {
	c := config{
		Server: "2001:db8::1", Port: 443, SNI: "example.com", Fingerprint: "chrome",
		UUID: "00000000-0000-4000-8000-000000000001", ShortID: "1234",
		PublicKey: "AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA",
		LAN:       "192.168.1.1", DNS: "2606:4700:4700::1111", ACL: "/run/qformifi/rules.acl",
	}
	for _, fp := range []string{"chrome", "firefox", "safari", "random"} {
		c.Fingerprint = fp
		r, err := c.validate()
		if err != nil || len(r.PublicKey) != 32 || len(r.ShortId) != 8 ||
			r.ShortId[0] != 0x12 || r.ShortId[1] != 0x34 || r.ShortId[2] != 0 {
			t.Fatalf("invalid settings for %s: %v", fp, err)
		}
	}
	for _, edit := range []func(*config){
		func(x *config) { x.Fingerprint = "ios" },
		func(x *config) { x.Port = 0 },
		func(x *config) { x.Port = 65536 },
		func(x *config) { x.ShortID = "123" },
		func(x *config) { x.ShortID = strings.Repeat("00", 9) },
		func(x *config) { x.PublicKey = "invalid" },
		func(x *config) { x.UUID = "broken" },
		func(x *config) { x.SNI = "" },
		func(x *config) { x.DNS = "localhost" },
		func(x *config) { x.LAN = "::1" },
		func(x *config) { x.ACL = "" },
	} {
		bad := c
		edit(&bad)
		if _, err := bad.validate(); err == nil {
			t.Fatal("accepted invalid client settings")
		}
	}
}

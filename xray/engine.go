// QforMiFi links only the Xray components needed for a RAW VLESS client.
// Construct the runtime explicitly so unrelated transports, the management
// server, and the general-purpose configuration parser aren't linked in.
package main

import (
	"context"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"net/netip"
	"time"

	"github.com/xtls/xray-core/app/dispatcher"
	"github.com/xtls/xray-core/app/dns/localdns"
	"github.com/xtls/xray-core/app/policy"
	"github.com/xtls/xray-core/app/proxyman"
	"github.com/xtls/xray-core/app/proxyman/inbound"
	"github.com/xtls/xray-core/app/proxyman/outbound"
	"github.com/xtls/xray-core/app/stats"
	"github.com/xtls/xray-core/common/buf"
	xnet "github.com/xtls/xray-core/common/net"
	"github.com/xtls/xray-core/common/net/cnc"
	"github.com/xtls/xray-core/common/protocol"
	"github.com/xtls/xray-core/common/serial"
	"github.com/xtls/xray-core/common/session"
	"github.com/xtls/xray-core/core/configpb"
	xruntime "github.com/xtls/xray-core/core/runtime"
	"github.com/xtls/xray-core/proxy"
	"github.com/xtls/xray-core/proxy/dokodemo"
	"github.com/xtls/xray-core/proxy/freedom"
	"github.com/xtls/xray-core/proxy/vless"
	vl "github.com/xtls/xray-core/proxy/vless/outbound"
	"github.com/xtls/xray-core/transport/internet"
	"github.com/xtls/xray-core/transport/internet/raw"
	"github.com/xtls/xray-core/transport/internet/reality"
	"google.golang.org/protobuf/proto"
)

type engine struct {
	dispatcher.DefaultDispatcher
	server *xruntime.Instance
	rules  *routes // nil only for the dedicated IPv6 probe
}

func force(ctx context.Context, proxy bool) context.Context {
	tag := "direct"
	if proxy {
		tag = "proxy"
	}
	return session.SetForcedOutboundTagToContext(ctx, tag)
}

func (e *engine) route(ctx context.Context, dst xnet.Destination) context.Context {
	if e.rules != nil && dst.Address.Family().IsIP() {
		if ip, ok := netip.AddrFromSlice(dst.Address.IP()); ok {
			return force(ctx, e.rules.useProxy(ip.Unmap()))
		}
	}
	return force(ctx, true)
}

func (e *engine) Dispatch(ctx context.Context, dst xnet.Destination) (*buf.Link, error) {
	return e.DefaultDispatcher.Dispatch(e.route(ctx, dst), dst)
}

func (e *engine) DispatchLink(ctx context.Context, dst xnet.Destination, link *buf.Link) error {
	return e.DefaultDispatcher.DispatchLink(e.route(ctx, dst), dst, link)
}

// Use an explicit route for each upstream. Do not apply the IP lists to the
// resolver address or fall back to the carrier if the remote lookup fails.
func (e *engine) exchange(ctx context.Context, viaProxy bool, addr string, msg []byte, tcp bool) ([]byte, error) {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	network := "udp"
	if tcp {
		network = "tcp"
	}
	var conn net.Conn
	if viaProxy {
		ap, err := netip.ParseAddrPort(addr)
		if err != nil {
			return nil, err
		}
		dst := xnet.UDPDestination(xnet.IPAddress(ap.Addr().AsSlice()), xnet.Port(ap.Port()))
		if tcp {
			dst.Network = xnet.Network_TCP
		}
		ctx = xruntime.ContextWithInstance(ctx, e.server)
		link, err := e.DefaultDispatcher.Dispatch(force(ctx, true), dst)
		if err != nil {
			return nil, err
		}
		reader := cnc.ConnectionOutputMultiUDP(link.Reader)
		if tcp {
			reader = cnc.ConnectionOutputMulti(link.Reader)
		}
		conn = cnc.NewConnection(cnc.ConnectionInputMulti(link.Writer), reader)
	} else {
		c, err := (&net.Dialer{}).DialContext(ctx, network, addr)
		if err != nil {
			return nil, err
		}
		conn = c
	}
	// The Xray pipe adapter has no socket deadlines. Close it on cancellation.
	stop := context.AfterFunc(ctx, func() { conn.Close() })
	defer func() {
		if stop() {
			conn.Close()
		}
	}()
	if tcp {
		msg = append(binary.BigEndian.AppendUint16(nil, uint16(len(msg))), msg...)
	}
	if n, err := conn.Write(msg); err != nil {
		return nil, err
	} else if n != len(msg) {
		return nil, io.ErrShortWrite
	}
	if tcp {
		var size [2]byte
		if _, err := io.ReadFull(conn, size[:]); err != nil {
			return nil, err
		}
		n := binary.BigEndian.Uint16(size[:])
		if n < 12 || n > maxDNSSize {
			return nil, errors.New("invalid DNS response size")
		}
		answer := make([]byte, n)
		_, err := io.ReadFull(conn, answer)
		return answer, err
	}
	answer := make([]byte, maxDNSSize+1)
	n, err := conn.Read(answer)
	return answer[:n], err
}

func (e *engine) addOutbound(tag string, stream *internet.StreamConfig, create outbound.CreateProxy) error {
	s := e.server
	cfg := &configpb.OutboundHandlerConfig{Tag: tag, SenderSettings: serial.ToTypedMessage(&proxyman.SenderConfig{StreamSettings: stream})}
	h, err := outbound.NewHandler(s.Ctx, cfg, s.Policy, s.Stats, create)
	if err != nil {
		return err
	}
	return s.Outbound.AddHandler(s.Ctx, h)
}

func (e *engine) listen(ip string, probe bool) error {
	s := e.server
	port := uint32(60080)
	sock := &internet.SocketConfig{Tproxy: internet.SocketConfig_TProxy}
	door := &dokodemo.Config{AllowedNetworks: []xnet.Network{xnet.Network_TCP, xnet.Network_UDP}, FollowRedirect: !probe}
	if probe {
		port = 60055
		sock = nil
		door.RewriteAddress = xnet.NewIPOrDomain(xnet.ParseAddress("2606:4700:4700::1111"))
		door.RewritePort = 53
	}
	receiver := &proxyman.ReceiverConfig{
		Listen:                     xnet.NewIPOrDomain(xnet.ParseAddress(ip)),
		PortList:                   &xnet.PortList{Range: []*xnet.PortRange{{From: port, To: port}}},
		ReceiveOriginalDestination: !probe,
		StreamSettings:             &internet.StreamConfig{ProtocolName: "raw", SocketSettings: sock},
	}
	cfg := &configpb.InboundHandlerConfig{Tag: ip, ReceiverSettings: serial.ToTypedMessage(receiver), ProxySettings: serial.ToTypedMessage(door)}
	h, err := inbound.NewHandler(s.Ctx, cfg, s.Policy, s.Stats, e, func(ctx context.Context, _ *serial.TypedMessage) (proxy.Inbound, proto.Message, error) {
		p, err := dokodemo.New(ctx, door)
		return p, door, err
	})
	if err != nil {
		return err
	}
	return s.Inbound.AddHandler(s.Ctx, h)
}

func (e *engine) configure(c config, security *reality.Config) error {
	internet.Transports = map[string]internet.Transport{
		"raw": {NewConfig: func() interface{} { return new(raw.Config) }, NewDialer: internet.DialerFromFunc(raw.Dial), Listen: raw.ListenTCP},
	}
	s := xruntime.NewInstance(context.Background())
	e.server = s
	s.Policy, s.Stats = new(policy.Instance), new(stats.Instance)
	s.DNS = localdns.New()
	var err error
	if s.Inbound, err = inbound.New(s.Ctx, nil); err != nil {
		return err
	}
	if s.Outbound, err = outbound.New(s.Ctx, nil); err != nil {
		return err
	}
	e.Init(s.Outbound, nil, s.Policy, s.Stats, nil)
	s.Dispatcher = e
	s.AddComponents(s.Policy, s.Stats, &e.DefaultDispatcher, s.Outbound, s.Inbound)
	internet.InitSystemDialer(s.DNS, s.Outbound)

	sec := serial.ToTypedMessage(security)
	stream := &internet.StreamConfig{ProtocolName: "raw", SecurityType: sec.Type, SecuritySettings: []*serial.TypedMessage{sec}}
	// Xray's client-only "-udp443" suffix lets QUIC follow the same list as
	// TCP. The server receives the normal xtls-rprx-vision flow.
	account := &vless.Account{Id: c.UUID, Flow: "xtls-rprx-vision-udp443", Encryption: "none"}
	server := &protocol.ServerEndpoint{
		Address: xnet.NewIPOrDomain(xnet.ParseAddress(c.Server)), Port: c.Port,
		User: &protocol.User{Account: serial.ToTypedMessage(account)},
	}
	if err := e.addOutbound("proxy", stream, func(ctx context.Context, _ *serial.TypedMessage) (proxy.Outbound, proto.Message, error) {
		cfg := &vl.Config{Vnext: server}
		p, err := vl.New(ctx, cfg)
		return p, cfg, err
	}); err != nil {
		return err
	}
	if !c.Probe {
		if e.rules == nil {
			return errors.New("missing routing rules")
		}
		if err := e.addOutbound("direct", nil, func(ctx context.Context, _ *serial.TypedMessage) (proxy.Outbound, proto.Message, error) {
			cfg := new(freedom.Config)
			p, err := freedom.New(ctx, cfg)
			return p, cfg, err
		}); err != nil {
			return err
		}
	}
	if err := e.listen("127.0.0.1", c.Probe); err != nil {
		return err
	}
	if !c.Probe && c.IPv6 {
		return e.listen("::1", false)
	}
	return nil
}

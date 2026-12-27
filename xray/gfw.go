package main

import (
	"bytes"
	"errors"
	"io"
	"os"
	"strings"
	"syscall"
)

const (
	maxGFWBytes = 786432
	maxGFWNames = 45000
)

// A single sorted buffer and 32-bit offsets keep startup and lookup costs
// bounded on ARMv7. The last offset is a sentinel for the final line.
type gfwIndex struct {
	data   []byte
	starts []uint32
}

func loadGFW(path string) (*gfwIndex, error) {
	bad := errors.New("invalid GFW list")
	f, err := os.OpenFile(path, os.O_RDONLY|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil {
		return nil, err
	}
	if !st.Mode().IsRegular() || st.Size() < 2 || st.Size() > maxGFWBytes {
		return nil, bad
	}
	data := make([]byte, st.Size())
	if _, err = io.ReadFull(f, data); err != nil {
		return nil, err
	}
	var extra [1]byte
	if n, err := f.Read(extra[:]); n != 0 || err != io.EOF || data[len(data)-1] != '\n' {
		return nil, bad
	}
	count := bytes.Count(data, []byte{'\n'})
	if count > maxGFWNames {
		return nil, bad
	}
	starts := make([]uint32, count+1)
	var last []byte
	for i := 0; i < count; i++ {
		start := int(starts[i])
		end := start + bytes.IndexByte(data[start:], '\n')
		name := data[start:end]
		if !validDomain(name) || bytes.Compare(last, name) >= 0 {
			return nil, bad
		}
		starts[i+1] = uint32(end + 1)
		last = name
	}
	return &gfwIndex{data, starts}, nil
}

func (g *gfwIndex) contains(name string) bool {
	lo, hi := 0, len(g.starts)-1
	for lo < hi {
		mid := (lo + hi) / 2
		switch bytes.Compare(g.data[g.starts[mid]:g.starts[mid+1]-1], []byte(name)) {
		case 0:
			return true
		case -1:
			lo = mid + 1
		default:
			hi = mid
		}
	}
	return false
}

// Even a bad upstream entry such as "hotspot" must not capture the
// management page. Keep local zones on the LAN resolver.
func (g *gfwIndex) match(name string, bypass map[string]bool) bool {
	listed := false
	for name != "" {
		switch name {
		case "mobile.hotspot", "hotspot.webui", "localhost", "lan", "local", "internal", "ip6.arpa", "in-addr.arpa":
			return false
		}
		if bypass[name] {
			return false
		}
		listed = listed || g.contains(name)
		_, name, _ = strings.Cut(name, ".")
	}
	return listed
}

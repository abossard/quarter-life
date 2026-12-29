package tuios

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"regexp"
	"strconv"
)

// Pane is the exact size of a terminal and where its cursor stands.
type Pane struct {
	Cols, Rows int
	// Col and Row count from 0. They mean nothing unless CursorShown is set.
	Col, Row    int
	CursorShown bool
}

const maxFrame = 8 << 20

var (
	cursorMove = regexp.MustCompile(`\x1b\[(\d+);(\d+)H`)
	cursorShow = regexp.MustCompile(`\x1b\[\?25([hl])`)
)

// Pane reads the size and the cursor of a window. Only the snapshot at the start of stream-pane has them.
func (c *Client) Pane(ctx context.Context, session, window string) (Pane, error) {
	conn, err := Dial(ctx, c.path)
	if err != nil {
		return Pane{}, err
	}
	defer conn.Close()
	stop := context.AfterFunc(ctx, func() { _ = conn.nc.Close() })
	defer stop()
	var size struct {
		Cols int `json:"cols"`
		Rows int `json:"rows"`
	}
	if err := conn.Call(ctx, "stream-pane", Params{"session": session, "window": window}, &size); err != nil {
		return Pane{}, err
	}
	// A frame is a type, the length of its payload, and the payload.
	var head [5]byte
	if _, err := io.ReadFull(conn.r, head[:]); err != nil {
		return Pane{}, err
	}
	n := binary.BigEndian.Uint32(head[1:])
	if head[0] != 'S' || n < snapshotHeader || n > maxFrame {
		return Pane{}, fmt.Errorf("stream-pane: unexpected frame %q of %d bytes", head[0], n)
	}
	payload := make([]byte, n)
	if _, err := io.ReadFull(conn.r, payload); err != nil {
		return Pane{}, err
	}
	return parseSnapshot(payload)
}

// snapshotHeader is a sequence number of 8 bytes and the size as two numbers of 2 bytes.
const snapshotHeader = 12

func parseSnapshot(payload []byte) (Pane, error) {
	if len(payload) < snapshotHeader {
		return Pane{}, errors.New("stream-pane: the snapshot is cut short")
	}
	p := Pane{
		Cols: int(binary.BigEndian.Uint16(payload[8:])),
		Rows: int(binary.BigEndian.Uint16(payload[10:])),
	}
	screen := payload[snapshotHeader:]
	// The snapshot ends with the cursor's state, so the last of each sequence counts.
	if m := last(cursorMove, screen); m != nil {
		row, _ := strconv.Atoi(string(m[1]))
		col, _ := strconv.Atoi(string(m[2]))
		p.Row, p.Col = max(row-1, 0), max(col-1, 0)
		p.CursorShown = true
	}
	if m := last(cursorShow, screen); m != nil && string(m[1]) == "l" {
		p.CursorShown = false
	}
	return p, nil
}

func last(re *regexp.Regexp, b []byte) [][]byte {
	all := re.FindAllSubmatch(b, -1)
	if len(all) == 0 {
		return nil
	}
	return all[len(all)-1]
}

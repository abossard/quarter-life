package manager

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
)

// object is a JSON object that keeps the order of its keys, and keys that nobody here knows.
type object struct {
	keys []string
	vals map[string]json.RawMessage
	at   map[string]int64 // where each value ends in the text it was read from
}

func newObject() *object {
	return &object{vals: map[string]json.RawMessage{}, at: map[string]int64{}}
}

// parseObject reads one JSON object. Its error names the line.
func parseObject(data []byte) (*object, error) {
	data = bytes.TrimPrefix(data, []byte("\xef\xbb\xbf"))
	o := newObject()
	dec := json.NewDecoder(bytes.NewReader(data))
	open, err := dec.Token()
	if err != nil {
		return nil, atLine(data, dec, err)
	}
	if open != json.Delim('{') {
		return nil, fmt.Errorf("line %d: this must be a JSON object", lineOf(data, dec.InputOffset()))
	}
	for dec.More() {
		t, err := dec.Token()
		if err != nil {
			return nil, atLine(data, dec, err)
		}
		key, _ := t.(string)
		var v json.RawMessage
		if err := dec.Decode(&v); err != nil {
			return nil, atLine(data, dec, err)
		}
		o.set(key, v)
		o.at[key] = dec.InputOffset() - int64(len(v))
	}
	if _, err := dec.Token(); err != nil {
		return nil, atLine(data, dec, err)
	}
	if t, err := dec.Token(); err != io.EOF {
		if err == nil {
			err = fmt.Errorf("unexpected %v after the end", t)
		}
		return nil, atLine(data, dec, err)
	}
	return o, nil
}

func atLine(data []byte, dec *json.Decoder, err error) error {
	at := dec.InputOffset()
	var syntax *json.SyntaxError
	if errors.As(err, &syntax) {
		at = max(at, syntax.Offset)
	}
	if err == io.EOF || err == io.ErrUnexpectedEOF {
		at, err = int64(len(data)), errors.New("the file ends too early")
	}
	return fmt.Errorf("line %d: %w", lineOf(data, at), err)
}

func lineOf(data []byte, at int64) int {
	at = min(max(at, 0), int64(len(data)))
	return 1 + bytes.Count(data[:at], []byte("\n"))
}

func (o *object) set(key string, v json.RawMessage) {
	if _, ok := o.vals[key]; !ok {
		o.keys = append(o.keys, key)
	}
	o.vals[key] = v
}

func (o *object) MarshalJSON() ([]byte, error) {
	var b bytes.Buffer
	b.WriteByte('{')
	for i, k := range o.keys {
		if i > 0 {
			b.WriteByte(',')
		}
		name, err := json.Marshal(k)
		if err != nil {
			return nil, err
		}
		b.Write(name)
		b.WriteByte(':')
		b.Write(o.vals[k])
	}
	b.WriteByte('}')
	return b.Bytes(), nil
}

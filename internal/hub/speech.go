package hub

import (
	"encoding/binary"
	"encoding/json"

	"quarterlife/internal/voice"
)

const (
	speechMagic = "QLA1"
	micMagic    = "QLM1"
	sampleSize  = 2
)

type speechHead struct {
	ReqID      string   `json:"req_id"`
	Window     string   `json:"window"`
	Purpose    string   `json:"purpose"`
	Text       string   `json:"text"`
	Spoken     string   `json:"spoken"`
	Rate       int      `json:"rate"`
	DurationMS int      `json:"duration_ms"`
	Visemes    [][3]any `json:"visemes"`
}

// encodeSpeech makes a QLA1 frame. spoken is what is said, as people write it.
func encodeSpeech(r request, spoken string, sp *voice.Speech) ([]byte, error) {
	head := speechHead{ReqID: string(r.ReqID), Window: r.Window, Purpose: r.Purpose, Text: r.Text, Spoken: spoken,
		Rate: sp.Rate, Visemes: make([][3]any, 0, len(sp.Visemes))}
	if sp.Rate > 0 {
		head.DurationMS = len(sp.PCM) * 1000 / sp.Rate
	}
	for _, v := range sp.Visemes {
		head.Visemes = append(head.Visemes, [3]any{v.MS, v.Shape, v.Weight})
	}
	meta, err := json.Marshal(head)
	if err != nil {
		return nil, err
	}
	out := make([]byte, 0, len(speechMagic)+4+len(meta)+sampleSize*len(sp.PCM))
	out = append(out, speechMagic...)
	out = binary.LittleEndian.AppendUint32(out, uint32(len(meta)))
	out = append(out, meta...)
	for _, s := range sp.PCM {
		out = binary.LittleEndian.AppendUint16(out, uint16(s))
	}
	return out, nil
}

// decodeMic returns the samples of a QLM1 frame.
func decodeMic(b []byte) (pcm []int16, ok bool) {
	if len(b) < len(micMagic) || string(b[:len(micMagic)]) != micMagic {
		return nil, false
	}
	b = b[len(micMagic):]
	pcm = make([]int16, len(b)/sampleSize)
	for i := range pcm {
		pcm[i] = int16(binary.LittleEndian.Uint16(b[sampleSize*i:]))
	}
	return pcm, true
}

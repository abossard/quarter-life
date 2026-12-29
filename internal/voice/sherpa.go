//go:build cgo && !novoice && !android && !ios && !musl && ((linux && (amd64 || arm64)) || (darwin && (amd64 || arm64)) || (windows && amd64))

package voice

import (
	"errors"
	"path/filepath"

	sherpa "github.com/k2-fsa/sherpa-onnx-go/sherpa_onnx"
)

// neural says that this build has the sherpa-onnx runtime.
const neural = true

// piper speaks with a VITS model. The runtime may be called from several goroutines.
type piper struct {
	tts  *sherpa.OfflineTts
	rate int
}

func newPiper(dir string, threads int) (synth, error) {
	tts := sherpa.NewOfflineTts(&sherpa.OfflineTtsConfig{
		Model: sherpa.OfflineTtsModelConfig{
			Vits: sherpa.OfflineTtsVitsModelConfig{
				Model:       filepath.Join(dir, "en_US-libritts_r-medium.onnx"),
				Tokens:      filepath.Join(dir, "tokens.txt"),
				DataDir:     filepath.Join(dir, "espeak-ng-data"),
				NoiseScale:  0.333, // the values that the model was published with
				NoiseScaleW: 0.333,
				LengthScale: 1,
			},
			NumThreads: threads,
			Provider:   "cpu",
		},
		MaxNumSentences: 1,
		SilenceScale:    1,
	})
	if tts == nil {
		return nil, errors.New("the voice model does not load")
	}
	return &piper{tts, tts.SampleRate()}, nil
}

// pace slows the model down. By itself it reads short lines at 260 words a minute, which is hard to follow. Its
// sounds have whole numbers of frames, so the real change is smaller: 0.7 gives about 210 words a minute.
const pace = 0.7

func (p *piper) speak(text string, speaker int, speed float32) ([]float32, int, error) {
	a := p.tts.GenerateWithConfig(text, &sherpa.GenerationConfig{Sid: speaker, Speed: speed * pace, SilenceScale: 1}, nil)
	if a == nil || len(a.Samples) == 0 {
		return nil, 0, errors.New("the voice model gave no sound")
	}
	return a.Samples, a.SampleRate, nil
}

func (p *piper) close() { sherpa.DeleteOfflineTts(p.tts) }

// recognizer writes down speech. Only one goroutine may use it at a time, because the voice detector keeps state.
type recognizer struct {
	rec *sherpa.OfflineRecognizer
	vad *sherpa.VoiceActivityDetector
}

func newRecognizer(dir, vadDir string, threads int) (scribe, error) {
	at := func(name string) string { return filepath.Join(dir, name) }
	vad := sherpa.NewVoiceActivityDetector(&sherpa.VadModelConfig{
		SileroVad: sherpa.SileroVadModelConfig{
			Model: filepath.Join(vadDir, "silero_vad.onnx"), Threshold: 0.4, MinSilenceDuration: 0.4, MinSpeechDuration: 0.12,
			WindowSize: vadWindow, MaxSpeechDuration: maxPhrase,
		},
		SampleRate: hearRate, NumThreads: 1, Provider: "cpu",
	}, 120)
	if vad == nil {
		return nil, errors.New("the voice detector does not load")
	}
	rec := sherpa.NewOfflineRecognizer(&sherpa.OfflineRecognizerConfig{
		FeatConfig: sherpa.FeatureConfig{SampleRate: hearRate, FeatureDim: 80},
		ModelConfig: sherpa.OfflineModelConfig{
			Transducer: sherpa.OfflineTransducerModelConfig{Encoder: at("encoder.int8.onnx"), Decoder: at("decoder.int8.onnx"), Joiner: at("joiner.int8.onnx")},
			Tokens:     at("tokens.txt"),
			ModelType:  "nemo_transducer",
			NumThreads: threads,
			Provider:   "cpu",
		},
		DecodingMethod: "greedy_search",
	})
	if rec == nil {
		sherpa.DeleteVoiceActivityDetector(vad)
		return nil, errors.New("the speech model does not load")
	}
	return &recognizer{rec, vad}, nil
}

func (r *recognizer) speech(samples []float32) []span {
	defer r.vad.Reset()
	for i := 0; i+vadWindow <= len(samples); i += vadWindow {
		r.vad.AcceptWaveform(samples[i : i+vadWindow])
	}
	r.vad.Flush()
	var out []span
	for ; !r.vad.IsEmpty(); r.vad.Pop() {
		s := r.vad.Front()
		out = append(out, span{s.Start, s.Start + len(s.Samples)})
	}
	return out
}

func (r *recognizer) write(samples []float32) string {
	s := sherpa.NewOfflineStream(r.rec)
	defer sherpa.DeleteOfflineStream(s)
	s.AcceptWaveform(hearRate, samples)
	r.rec.Decode(s)
	if res := s.GetResult(); res != nil {
		return res.Text
	}
	return ""
}

func (r *recognizer) close() {
	sherpa.DeleteOfflineRecognizer(r.rec)
	sherpa.DeleteVoiceActivityDetector(r.vad)
}

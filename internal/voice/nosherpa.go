//go:build !(cgo && !novoice && !android && !ios && !musl && ((linux && (amd64 || arm64)) || (darwin && (amd64 || arm64)) || (windows && amd64)))

package voice

// neural says that this build has the sherpa-onnx runtime. Without it only the voice of the system is left.
const neural = false

func newPiper(string, int) (synth, error) { return nil, ErrOff }

func newRecognizer(string, string, int) (scribe, error) { return nil, ErrOff }

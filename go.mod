module quarterlife

go 1.27

// An older Go fetches this release by itself. Without this line it looks for one called 1.27, and there is none.
toolchain go1.27.5

require (
	github.com/coder/websocket v1.8.17
	github.com/k2-fsa/sherpa-onnx-go v1.12.40
	golang.org/x/term v0.49.0
)

require (
	github.com/k2-fsa/sherpa-onnx-go-linux v1.12.40 // indirect
	github.com/k2-fsa/sherpa-onnx-go-macos v1.12.40 // indirect
	github.com/k2-fsa/sherpa-onnx-go-windows v1.12.40 // indirect
	golang.org/x/sys v0.51.0 // indirect
)

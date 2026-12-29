package voice

// The numbers in this file were measured on 256 lines by as many speakers of the voice model, cut with the
// durations that the model itself predicts (its Ceil node, which the runtime does not expose).

// averageShape is the mean spectrum of a speaking voice in log10 per band.
var averageShape = [len(bandEdges) - 1]float32{-0.10, -0.16, -0.38, -0.41, -0.46, -0.58}

// stressLength is how much longer a stressed vowel is, on the log scale.
const stressLength = 0.70

var acoustics = [classes]acoustic{
	cSil: {mean: frame{-3.88, 0.05, -0.33, 0.34, 0.44, 0.41, 0.61, -0.70}, dev: frame{0.85, 0.67, 0.57, 0.70, 0.78, 0.85, 0.95, 1.00}},
	cPB:  {mean: frame{-2.78, 0.36, -0.46, -0.41, -0.54, -0.53, -0.14, 0.40}, dev: frame{1.44, 0.28, 0.59, 1.09, 1.39, 1.42, 1.45, 2.03}, length: 1.42, spread: 0.38},
	cM:   {mean: frame{-0.52, 0.39, -0.33, -0.93, -1.31, -1.91, -1.99, 0.07}, dev: frame{0.77, 0.27, 0.46, 0.79, 0.78, 0.95, 0.97, 0.98}, length: 1.33, spread: 0.36},
	cF:   {mean: frame{-2.30, -0.40, -0.46, 0.29, 0.49, 0.71, 1.22, -0.22}, dev: frame{1.08, 0.84, 0.45, 0.80, 1.08, 1.23, 1.40, 1.12}, length: 1.39, spread: 0.38},
	cTH:  {mean: frame{-2.09, 0.12, -0.16, -0.23, -0.08, -0.01, 0.60, 0.48}, dev: frame{1.57, 0.48, 0.52, 0.81, 0.89, 1.10, 1.40, 1.67}, length: 1.19, spread: 0.32},
	cTD:  {mean: frame{-1.71, -0.04, -0.47, -0.69, -0.40, -0.23, -0.14, -0.35}, dev: frame{1.31, 0.87, 0.77, 1.01, 1.17, 1.54, 1.84, 1.73}, length: 1.27, spread: 0.37},
	cN:   {mean: frame{-0.81, 0.40, -0.23, -1.02, -1.01, -1.33, -1.55, -0.04}, dev: frame{1.06, 0.18, 0.47, 0.86, 0.92, 0.99, 0.93, 0.98}, length: 1.33, spread: 0.41},
	cL:   {mean: frame{-0.69, 0.10, 0.30, 0.16, -1.46, -0.85, -0.81, 0.11}, dev: frame{0.90, 0.34, 0.34, 0.62, 0.95, 0.88, 1.19, 1.11}, length: 1.43, spread: 0.38},
	cKG:  {mean: frame{-2.56, -0.16, -0.29, 0.21, 0.34, 0.29, 0.43, 0.32}, dev: frame{1.23, 0.69, 0.55, 1.19, 1.19, 1.26, 1.22, 1.97}, length: 1.49, spread: 0.32},
	cNG:  {mean: frame{-0.54, 0.41, -0.26, -1.04, -1.51, -1.67, -1.80, -0.25}, dev: frame{0.59, 0.16, 0.42, 0.62, 0.70, 0.84, 0.60, 0.42}, length: 1.36, spread: 0.36},
	cCH:  {mean: frame{-1.29, -1.71, -1.61, -0.85, 0.33, 1.43, 1.51, 0.25}, dev: frame{0.88, 1.42, 0.91, 0.73, 0.99, 1.22, 1.29, 1.21}, length: 1.77, spread: 0.36},
	cS:   {mean: frame{-1.15, -1.82, -1.76, -0.88, -0.33, 0.99, 2.44, -0.00}, dev: frame{0.66, 1.38, 0.88, 0.55, 0.58, 0.83, 0.74, 0.91}, length: 1.54, spread: 0.39},
	cR:   {mean: frame{-0.63, -0.00, 0.22, 0.20, 0.17, -1.21, -1.35, 0.25}, dev: frame{0.87, 0.55, 0.45, 0.68, 0.81, 1.15, 1.34, 1.17}, length: 1.43, spread: 0.47},
	cW:   {mean: frame{-1.26, 0.10, 0.12, -0.09, -1.14, -1.21, -1.28, 0.71}, dev: frame{1.33, 0.49, 0.41, 0.96, 1.33, 1.32, 1.51, 1.10}, length: 1.22, spread: 0.33},
	cY:   {mean: frame{-1.70, 0.01, -0.22, -0.91, -0.14, 0.42, 0.05, 0.87}, dev: frame{1.61, 0.67, 0.50, 1.02, 1.00, 0.98, 1.23, 1.21}, length: 1.21, spread: 0.41},
	cH:   {mean: frame{-1.68, 0.05, -0.19, -0.15, 0.21, 0.37, 0.09, 0.51}, dev: frame{1.52, 0.63, 0.56, 0.82, 0.85, 1.12, 1.17, 0.83}, length: 1.23, spread: 0.39},
	cA:   {mean: frame{-0.50, 0.04, 0.22, 0.76, 0.26, -0.21, -0.71, 0.22}, dev: frame{1.02, 0.34, 0.34, 0.66, 0.78, 0.77, 0.87, 1.03}, length: 1.65, spread: 0.63},
	cAH:  {mean: frame{-0.58, 0.18, 0.17, -0.12, -0.36, -0.61, -0.86, 0.17}, dev: frame{0.79, 0.40, 0.42, 0.78, 0.82, 0.92, 1.09, 1.38}, length: 1.31, spread: 0.45},
	cE:   {mean: frame{-0.32, 0.07, 0.35, -0.16, 0.20, -0.06, -0.65, 0.31}, dev: frame{0.65, 0.39, 0.35, 0.70, 0.67, 0.78, 0.94, 1.17}, length: 1.48, spread: 0.47},
	cI:   {mean: frame{-0.72, 0.18, 0.14, -0.74, -0.17, -0.13, -0.64, 0.03}, dev: frame{1.18, 0.38, 0.45, 0.83, 0.78, 0.85, 1.08, 1.15}, length: 1.49, spread: 0.55},
	cO:   {mean: frame{-0.31, -0.00, 0.38, 0.55, -0.90, -0.95, -1.23, 0.38}, dev: frame{0.80, 0.35, 0.30, 0.62, 0.89, 0.90, 1.01, 1.03}, length: 1.58, spread: 0.45},
	cU:   {mean: frame{-0.37, 0.12, 0.22, -0.48, -0.77, -0.93, -1.24, 0.02}, dev: frame{0.69, 0.45, 0.43, 0.86, 0.95, 0.93, 1.00, 1.01}, length: 1.43, spread: 0.59},
}

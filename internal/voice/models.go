package voice

const (
	huggingface = "https://huggingface.co/csukuangfj/"
	releases    = "https://github.com/k2-fsa/sherpa-onnx/releases/download/"
)

// voiceModel is Piper's libritts_r voice (CC BY 4.0). The two publishers pack the same weights:
// Hugging Face as loose files at a fixed revision, GitHub as an archive that also holds 100 languages we skip.
var voiceModel = model{
	dir: "vits-piper-en_US-libritts_r-medium", label: "voice model",
	sources: []source{
		{files: append(at(piperURL,
			file{path: "en_US-libritts_r-medium.onnx", size: 78581047, sha256: "acd9425049d887a4d04681010c3b2ed143898b824e5bc1f2ef6ddaee4b11ad0e"},
		), at(piperURL, piperData...)...)},
		{
			archive: &file{
				path: "vits-piper-en_US-libritts_r-medium.tar.bz2", size: 82038311, sha256: "10dc268f3e371696d721486123e2705a9fc1faa113491979fde4d88dba1f1b1c",
				url: releases + "tts-models/vits-piper-en_US-libritts_r-medium.tar.bz2",
			},
			files: append([]file{
				{path: "en_US-libritts_r-medium.onnx", size: 78529840, sha256: "8cce84cee4060bc3c2194bf95d33253c48dc8ff15e197b3b7a00b334ee0017f4"},
			}, piperData...),
		},
	},
}

const piperURL = huggingface + "vits-piper-en_US-libritts_r-medium/resolve/fe872db7e697e9f2a45d09328953f1fd2a9df630/"

// piperData are the token table and the part of espeak-ng's data that American English needs.
var piperData = []file{
	{path: "tokens.txt", size: 954, sha256: "620e1aecf1a68fea3ba5850d137b0138fa2037c9b372dad13b95a2a215d0849a"},
	{path: "espeak-ng-data/phontab", size: 55796, sha256: "886f3fa402cb0ba73d483aa8ad000af47a6b7cc06293c75a97913fba68a530f6"},
	{path: "espeak-ng-data/phonindex", size: 39074, sha256: "3ca7b8fa3b42624e4b0f152707e7a39245fce569aa99ea47c055d9e622fcf0c4"},
	{path: "espeak-ng-data/phondata", size: 550424, sha256: "4e0288957874029a8c3c9f41a8f517ad4bf18127046decbdd4b9d1d6807ce3a3"},
	{path: "espeak-ng-data/intonations", size: 2040, sha256: "3f8af65fd3eda9759a10f021d61361c120871f463515229c925995c7f90918cc"},
	{path: "espeak-ng-data/en_dict", size: 166944, sha256: "71bd330ba8a2e3e8076e631508208ef49449d6147c17b7bd2b4b1e1468292e35"},
	{path: "espeak-ng-data/lang/gmw/en-US", size: 257, sha256: "41534c2a22df5dd4f1052ff9e1a33a3ea7bff5a26b5c02bdad5ba8ddb7524704"},
}

// earsModel is Parakeet Ultra: Moondream's further training of NVIDIA's parakeet-tdt-0.6b-v3 (CC BY 4.0). It knows
// 25 European languages and copes best with accents. The archive keeps the encoder's weights in a file of their own.
var earsModel = model{
	dir: "parakeet-tdt-0.6b-ultra-int8", label: "speech recognition model",
	sources: []source{
		{files: at(huggingface+"sherpa-onnx-nemo-parakeet-tdt-0.6b-ultra-int8/resolve/4b0343cafa24552cee726dedd0c36d7aaf97d87d/", append([]file{
			{path: "encoder.int8.onnx", size: 653312951, sha256: "11c856ea0e80397aeff33bdb14ff80e7adf67d331da1797626a9c57b16aa1250"},
		}, parakeetFiles...)...)},
		{
			archive: &file{
				path: "sherpa-onnx-nemo-parakeet-tdt-0.6b-ultra-int8.tar.bz2", size: 487805035, sha256: "daf0c8a415d98707b4d0815387d9fce02449725710f7447062578a5dd823d50b",
				url: releases + "asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-ultra-int8.tar.bz2",
			},
			files: append([]file{
				{path: "encoder.int8.onnx", size: 42455741, sha256: "8acac1919699fbb0e1d10bb60fd502e41929e3850c739534cbc5a6a451720c22"},
				{path: "encoder.int8.weights", size: 610897920, sha256: "db43529de7127784ec7caddc94e1fe59bedd9571ac27efbd249d6ffb14e9b53d"},
			}, parakeetFiles...),
		},
	},
}

var parakeetFiles = []file{
	{path: "decoder.int8.onnx", size: 11845274, sha256: "1fab98fe6c12aded87d2da66272cc9e148d0a0044ce3850a12fe56302ec4a922"},
	{path: "joiner.int8.onnx", size: 6355277, sha256: "8a71aaccfdba3d451775507a889afd2257d2e754463fd81095a8c8f290f924c2"},
	{path: "tokens.txt", size: 93939, sha256: "d58544679ea4bc6ac563d1f545eb7d474bd6cfa467f0a6e2c1dc1c7d37e3c35d"},
}

// lightEarsModel is NVIDIA's 110M Parakeet hybrid (CC BY 4.0), English only. Its publisher packs it as an archive;
// the second source is a copy of the very same files.
var lightEarsModel = model{
	dir: "parakeet-tdt-110m-en-int8", label: "light speech recognition model",
	sources: []source{
		{
			archive: &file{
				path: "sherpa-onnx-nemo-parakeet_tdt_transducer_110m-en-36000-int8.tar.bz2", size: 108035095, sha256: "f628312e9fdf8686374cb01a69425c41732529d540860311f16f37cbc32cfe9b",
				url: releases + "asr-models/sherpa-onnx-nemo-parakeet_tdt_transducer_110m-en-36000-int8.tar.bz2",
			},
			files: lightFiles,
		},
		{files: at("https://huggingface.co/punitd/sherpa-onnx-nemo-parakeet_tdt_transducer_110m-en-36000-int8/resolve/66a4fa70643dc7ce25c9b38b2f87e1b35ddad33d/", lightFiles...)},
	},
}

var lightFiles = []file{
	{path: "encoder.int8.onnx", size: 131113202, sha256: "0f35509ddeb9b39002fb077d979a9fe74f06eb0bc4dd5c34f512f82e5111d657"},
	{path: "decoder.int8.onnx", size: 3955863, sha256: "f7c331c5504c2e593c76ed22b728e3f554af6c4a383dde862e719ced08b1da19"},
	{path: "joiner.int8.onnx", size: 1411403, sha256: "bf7dff69e9f2cdbe9943d70da358f38b361c115ba0105bae7e908e0d6ec782f6"},
	{path: "tokens.txt", size: 9953, sha256: "450e56bd2f036fe5b6aa821865838cc5aa9d8b0106134ce9a9ba0664abe6cd10"},
}

// vadModel is Silero's voice detector, version 4 (MIT). The second source is a smaller file of the same version.
var vadModel = model{
	dir: "silero-vad", label: "voice detector",
	sources: []source{
		{files: []file{{
			path: "silero_vad.onnx", size: 1807522, sha256: "a35ebf52fd3ce5f1469b2a36158dba761bc47b973ea3382b3186ca15b1f5af28",
			url: huggingface + "vad/resolve/fba88cd2e921609e7675c3aaf51e0b9b295da4bc/silero_vad.onnx",
		}}},
		{files: []file{{
			path: "silero_vad.onnx", size: 643854, sha256: "9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6",
			url: releases + "asr-models/silero_vad.onnx",
		}}},
	},
}

// at gives files that are published loose their address.
func at(base string, files ...file) []file {
	out := make([]file, len(files))
	for i, x := range files {
		x.url = base + x.path
		out[i] = x
	}
	return out
}

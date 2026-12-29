//go:build ignore

// Command gen_dict packs cmudict.dict (https://github.com/cmusphinx/cmudict) into cmudict.gz:
// sorted lines of "word phones", one byte a phone, first pronunciation only.
//
//	go run gen_dict.go cmudict.dict
package main

import (
	"bufio"
	"compress/gzip"
	"log"
	"os"
	"slices"
	"strings"
)

// phones maps ARPAbet to the codes that phonemes.go reads.
var phones = map[string]string{
	"P": "p", "B": "b", "M": "m", "F": "f", "V": "v", "TH": "0", "DH": "9", "T": "t", "D": "d", "N": "n", "L": "l",
	"NG": "g", "K": "k", "G": "G", "HH": "h", "CH": "c", "JH": "j", "SH": "S", "ZH": "Z", "S": "s", "Z": "z", "R": "r",
	"W": "w", "Y": "y", "AA": "A", "AE": "@", "AH": "^", "AO": "O", "AW": "W", "AY": "a", "EH": "E", "ER": "R", "EY": "e",
	"IH": "i", "IY": "Y", "OW": "o", "OY": "X", "UH": "u", "UW": "U",
}

func main() {
	in, err := os.Open(os.Args[1])
	if err != nil {
		log.Fatal(err)
	}
	defer in.Close()
	var lines []string
	for sc := bufio.NewScanner(in); sc.Scan(); {
		line, _, _ := strings.Cut(sc.Text(), "#")
		f := strings.Fields(line)
		if len(f) < 2 || strings.Trim(f[0], "abcdefghijklmnopqrstuvwxyz'") != "" {
			continue // other spellings of a word are marked "word(2)"
		}
		var b strings.Builder
		for _, p := range f[1:] {
			name := strings.TrimRight(p, "012")
			code, ok := phones[name]
			if !ok {
				log.Fatalf("unknown phone %q in %q", p, line)
			}
			if p == "AH0" {
				code = "x" // schwa
			}
			if strings.HasSuffix(p, "1") {
				b.WriteByte('\'')
			}
			b.WriteString(code)
		}
		lines = append(lines, f[0]+" "+b.String())
	}
	slices.Sort(lines)
	out, err := os.Create("cmudict.gz")
	if err != nil {
		log.Fatal(err)
	}
	z, _ := gzip.NewWriterLevel(out, gzip.BestCompression)
	if _, err := z.Write([]byte(strings.Join(lines, "\n") + "\n")); err != nil {
		log.Fatal(err)
	}
	if err := z.Close(); err != nil {
		log.Fatal(err)
	}
	if err := out.Close(); err != nil {
		log.Fatal(err)
	}
	log.Printf("%d words", len(lines))
}

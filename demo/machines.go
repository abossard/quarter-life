package demo

import (
	"context"
	"fmt"
	"math"
	"math/rand/v2"
	"strings"
	"time"
)

// machine is a program without an agent: something that runs in a corner of a room.
type machine struct {
	every time.Duration
	frame func(m *run) []string
}

// run is the state of a machine.
type run struct {
	n    int
	w, h int
	rng  *rand.Rand
	log  []string
	load []float64
}

var machines = map[string]machine{
	"gatewatch": {900 * time.Millisecond, gatewatch},
	"loom":      {1500 * time.Millisecond, loom},
	"tidegauge": {time.Second, tidegauge},
	"orrery":    {250 * time.Millisecond, orrery},
}

func runMachine(ctx context.Context, m machine, rng *rand.Rand) error {
	t, err := openTTY()
	if err != nil {
		return err
	}
	defer t.close()
	keys := make(chan key, 16)
	go readKeys(keys)
	r := &run{rng: rng}
	tick := time.NewTicker(m.every)
	defer tick.Stop()
	for {
		r.w, r.h = t.size()
		t.draw(m.frame(r), -1, 0)
		r.n++
		select {
		case <-ctx.Done():
			return nil
		case _, ok := <-keys:
			if !ok {
				return nil
			}
		case <-tick.C:
		}
	}
}

func (r *run) add(l string) {
	r.log = append(r.log, l)
	r.log = r.log[max(len(r.log)-r.h, 0):]
}

func (r *run) pick(of ...string) string { return of[r.rng.IntN(len(of))] }

func clock() string { return paint(grey, time.Now().Format("15:04:05")) }

// gatewatch is the access log of the drawbridge.
func gatewatch(r *run) []string {
	if r.n == 0 {
		r.add(paint(bold+white, "gatewatch") + paint(grey, "  every knock at the drawbridge"))
		r.add("")
	}
	for range 1 + r.rng.IntN(2) {
		code, color := 200, green
		switch n := r.rng.IntN(20); {
		case n == 0:
			code, color = 503, red
		case n < 3:
			code, color = 404, amber
		case n < 5:
			code, color = 201, cyan
		}
		r.add(fmt.Sprintf("%s  %s  %s %s %s", clock(), paint(color, fmt.Sprint(code)), paint(blue, pad(r.pick("GET", "GET", "GET", "POST", "PUT"), 4)),
			pad(r.pick("/gate/north", "/gate/south", "/hoist/lift", "/hoist/status", "/healthz", "/bell/ring", "/guests/42"), 16),
			paint(grey, fmt.Sprintf("%4d ms", 2+r.rng.IntN(90)))))
	}
	return r.log
}

// loom is the development server of the user interface.
func loom(r *run) []string {
	if r.n == 0 {
		for _, l := range []string{"", "  " + paint(green+bold, "LOOM") + paint(grey, "  ready in 312 ms"), "",
			"  " + paint(green, "➜") + "  Local:   " + paint(cyan, "http://localhost:5173/"), "  " + paint(green, "➜") + paint(grey, "  press h to weave"), ""} {
			r.add(l)
		}
	}
	if r.rng.IntN(4) == 0 {
		r.add(clock() + " " + paint(cyan, "[loom]") + " " + paint(green, "update") + " " + r.pick("/src/Banner.tsx", "/src/theme.css", "/src/Gate.tsx", "/src/Settings.tsx") +
			paint(grey, fmt.Sprintf("  %d threads", 3+r.rng.IntN(40))))
	}
	return r.log
}

var bars = []rune("▁▂▃▄▅▆▇█")

// tidegauge shows how much water is in the moat.
func tidegauge(r *run) []string {
	width := max(min(r.w-24, 72), 10)
	if r.load == nil {
		r.load = make([]float64, 3)
	}
	out := []string{"", "  " + paint(bold+white, "TIDEGAUGE") + paint(grey, "   moat pressure, all sluices"), ""}
	for i, name := range []string{"north sluice", "east sluice", "drain"} {
		t := float64(r.n)
		r.load[i] = 0.5 + 0.3*math.Sin(t/9+float64(i)*2) + 0.15*math.Sin(t/3.1+float64(i))
		level := min(max(r.load[i], 0), 1)
		full := int(level * float64(width))
		color := map[bool]string{true: amber, false: cyan}[level > 0.8]
		out = append(out, fmt.Sprintf("  %s %s%s %3.0f%%", pad(name, 13), paint(color, strings.Repeat("█", full)), paint(grey, strings.Repeat("░", width-full)), level*100), "")
	}
	var wave strings.Builder
	for x := range width + 14 {
		v := 0.5 + 0.35*math.Sin(float64(r.n+x)/6) + 0.15*math.Sin(float64(r.n*2+x)/2.7)
		wave.WriteRune(bars[int(min(max(v, 0), 0.999)*float64(len(bars)))])
	}
	return append(out, "  "+paint(blue, wave.String()), "", paint(grey, fmt.Sprintf("  %d m³ of water, %d eels, 0 intruders", 4180+r.n%40, 12+r.n/50%5)))
}

// orrery is a model of the planets that turns.
func orrery(r *run) []string {
	h := min(r.h-2, 30)
	w := min(r.w, h*4)
	type cell struct {
		c     rune
		color string
	}
	grid := make([][]cell, h)
	for y := range grid {
		grid[y] = make([]cell, w)
	}
	cx, cy := float64(w)/2, float64(h)/2
	put := func(x, y float64, c rune, color string) {
		if xi, yi := int(math.Round(x)), int(math.Round(y)); yi >= 0 && yi < h && xi >= 0 && xi < w {
			grid[yi][xi] = cell{c, color}
		}
	}
	planets := []struct {
		share, speed float64
		c            rune
		color        string
	}{{0.28, 0.16, '•', grey}, {0.46, 0.10, '●', amber}, {0.66, 0.063, '●', blue}, {0.92, 0.034, '◉', orange}}
	for _, p := range planets {
		rx, ry := cx*p.share, cy*p.share
		for a := 0.0; a < 2*math.Pi; a += 0.035 {
			put(cx+rx*math.Cos(a), cy+ry*math.Sin(a), '·', "\x1b[38;2;62;66;76m")
		}
	}
	put(cx-1, cy, '(', amber)
	put(cx, cy, '☼', amber)
	put(cx+1, cy, ')', amber)
	for i, p := range planets {
		a := float64(r.n)*p.speed + float64(i)*1.9
		x, y := cx+cx*p.share*math.Cos(a), cy+cy*p.share*math.Sin(a)
		put(x, y, p.c, p.color)
		if i == 2 {
			b := float64(r.n) * 0.31
			put(x+3*math.Cos(b), y+1.4*math.Sin(b), '∙', white)
		}
	}
	out := make([]string, 0, h+2)
	margin := strings.Repeat(" ", max((r.w-w)/2, 0))
	for _, row := range grid {
		var b strings.Builder
		b.WriteString(margin)
		last := ""
		for _, c := range row {
			if c.c == 0 {
				b.WriteByte(' ')
				continue
			}
			if c.color != last {
				b.WriteString(c.color)
				last = c.color
			}
			b.WriteRune(c.c)
		}
		out = append(out, b.String()+reset)
	}
	return append(out, margin+paint(grey, fmt.Sprintf("  ORRERY  day %d  all bodies nominal", r.n/8)))
}

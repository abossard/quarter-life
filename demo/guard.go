package demo

import (
	"bufio"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"

	"quarterlife/internal/tuios"
)

// The guard is this program once more. It owns the daemon of the demo and holds the end of a pipe from quarterlife. When that
// closes, quarterlife is gone, also when it was killed and could say nothing, and the guard ends the daemon and the
// game, and deletes the folder. Its command line does not say quarterlife, because that is what people kill by name.
const guardName = "demo-guard"

// What quarterlife tells the guard, one line each.
const (
	guardGo   = "go"   // start the daemon
	guardGame = "game" // and the process id of the game, or 0 when it ended
)

// startGuard starts the guard in the folder of the demo. The daemon waits until quarterlife says so.
func (d *Demo) startGuard(program string, o Options) error {
	self, err := os.Executable()
	if err != nil {
		return err
	}
	bin := filepath.Join(d.dir, "bin")
	if err := os.MkdirAll(bin, 0o700); err != nil {
		return err
	}
	link := filepath.Join(bin, guardName)
	if err := os.Symlink(self, link); err != nil {
		return err
	}
	guard := exec.Command(link, program)
	guard.Args[0], guard.Dir, guard.Env = guardName, d.dir, d.environ(o)
	detach(guard) // Ctrl+C goes to quarterlife, which then ends everything in order.
	tell, err := guard.StdinPipe()
	if err != nil {
		return err
	}
	says, err := guard.StdoutPipe()
	if err != nil {
		return err
	}
	if err := guard.Start(); err != nil {
		return fmt.Errorf("the demo cannot be watched over: %w", err)
	}
	d.tell, d.guarded = tell, make(chan struct{})
	go func() {
		// It says the process id of the daemon, and closes the line when the daemon ended.
		r := bufio.NewReader(says)
		line, _ := r.ReadString('\n')
		d.pid.Store(int64(number(line)))
		_, _ = io.Copy(io.Discard, r)
		close(d.done)
		_ = guard.Wait()
		close(d.guarded)
	}()
	return nil
}

func number(s string) int { n, _ := strconv.Atoi(strings.TrimSpace(s)); return n }

// Watch lets the game end with the demo. pid is 0 when it ended.
func (d *Demo) Watch(pid int) { _, _ = fmt.Fprintln(d.tell, guardGame, pid) }

// standGuard is the guard. Its folder is that of the demo.
func standGuard(program string) error {
	signal.Ignore(os.Interrupt, syscall.SIGHUP)
	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGTERM)
	dir, err := os.Getwd()
	if err != nil {
		return err
	}
	if !strings.HasPrefix(filepath.Base(dir), folderName) {
		return fmt.Errorf("%s is not the folder of a demo", dir) // It is deleted at the end.
	}
	var daemon, game *os.Process
	gone := make(chan struct{}) // the daemon
	var once sync.Once
	over := func() { once.Do(func() { close(gone); _ = os.Stdout.Close() }) }
	orders := make(chan string)
	go func() {
		defer close(orders)
		for in := bufio.NewScanner(os.Stdin); in.Scan(); {
			orders <- in.Text()
		}
	}()
	for on := true; on; {
		select {
		case <-stop:
			on = false
		case order, ok := <-orders:
			what, more, _ := strings.Cut(order, " ")
			switch {
			case !ok:
				on = false
			case what == guardGame:
				game = nil
				if pid := number(more); pid > 1 {
					game, _ = os.FindProcess(pid)
				}
			case what == guardGo && daemon == nil:
				if daemon, err = startDaemon(program, over); err != nil {
					over()
				}
			}
		}
	}
	if game != nil {
		_ = terminate(game)
		defer endGame(game)
	}
	if daemon != nil {
		_ = terminate(daemon)
		select {
		case <-gone:
		case <-time.After(stopTimeout):
			_ = daemon.Kill()
			<-gone
		}
	}
	return removeAll(dir)
}

// endGame kills the game when it does not end by itself. It is no child of the guard, so there is nothing to wait for.
func endGame(game *os.Process) {
	for end := time.Now().Add(stopTimeout); game.Signal(syscall.Signal(0)) == nil; time.Sleep(100 * time.Millisecond) {
		if time.Now().After(end) {
			_ = game.Kill()
			return
		}
	}
}

// startDaemon starts the daemon and calls over when it ended. What it says goes to daemon.log.
func startDaemon(program string, over func()) (*os.Process, error) {
	log, err := os.Create("daemon.log")
	if err != nil {
		return nil, err
	}
	defer log.Close()
	daemon := exec.Command(program, "daemon", "--no-restore")
	daemon.Dir = "home"
	daemon.Stdout, daemon.Stderr = log, log
	detach(daemon)
	if err := daemon.Start(); err != nil {
		fmt.Fprintln(log, err)
		return nil, err
	}
	fmt.Println(daemon.Process.Pid)
	go func() {
		_ = daemon.Wait()
		over()
	}()
	return daemon.Process, nil
}

// Stop ends the daemon and with it the crew, and deletes the folder of the demo.
func (d *Demo) Stop() error {
	if d.tell != nil {
		_ = d.tell.Close()
		select {
		case <-d.guarded:
		case <-time.After(2 * stopTimeout):
		}
		if pid := int(d.pid.Load()); pid > 1 && tuios.Alive(d.Socket) {
			// Somebody killed the guard.
			if p, err := os.FindProcess(pid); err == nil && !errors.Is(terminate(p), os.ErrProcessDone) {
				for end := time.Now().Add(stopTimeout); tuios.Alive(d.Socket); time.Sleep(50 * time.Millisecond) {
					if time.Now().After(end) {
						_ = p.Kill()
						break
					}
				}
			}
		}
	}
	return removeAll(d.dir)
}

// removeAll deletes a folder. A member of the crew that is just writing its record can put a file back.
func removeAll(dir string) (err error) {
	for range 20 {
		if err = os.RemoveAll(dir); err == nil {
			return nil
		}
		time.Sleep(50 * time.Millisecond)
	}
	return err
}

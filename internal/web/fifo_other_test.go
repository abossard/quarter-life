//go:build !unix

package web

import "errors"

func mkfifo(string) error { return errors.New("there are no pipes in folders here") }

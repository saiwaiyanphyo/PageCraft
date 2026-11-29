// Launcher for the pagecraft Mac app.
//
// The app itself is written in Swift (Sources/Pagecraft) and uses Apple's
// built-in PDF engine. This small launcher makes sure the Swift program is
// compiled (running build.sh when the sources are newer than the program) and
// then starts it with the same arguments, e.g. `--screenshot shot.png`.
package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"syscall"
	"time"
)

func appDir() string {
	candidates := []string{}
	if _, file, _, ok := runtime.Caller(0); ok {
		candidates = append(candidates, filepath.Dir(file))
	}
	if exe, err := os.Executable(); err == nil {
		candidates = append(candidates, filepath.Dir(exe))
	}
	if wd, err := os.Getwd(); err == nil {
		candidates = append(candidates, wd, filepath.Join(wd, "app"))
	}
	for _, c := range candidates {
		if _, err := os.Stat(filepath.Join(c, "Sources", "Pagecraft", "main.swift")); err == nil {
			return c
		}
	}
	return "."
}

func newestSource(dir string) time.Time {
	var newest time.Time
	_ = filepath.Walk(filepath.Join(dir, "Sources"), func(_ string, info os.FileInfo, err error) error {
		if err == nil && !info.IsDir() && info.ModTime().After(newest) {
			newest = info.ModTime()
		}
		return nil
	})
	return newest
}

func main() {
	dir := appDir()
	bin := filepath.Join(dir, "build", "pagecraft")
	info, err := os.Stat(bin)
	if err != nil || info.ModTime().Before(newestSource(dir)) {
		cmd := exec.Command("/bin/sh", filepath.Join(dir, "build.sh"))
		cmd.Dir = dir
		cmd.Stdout = os.Stderr
		cmd.Stderr = os.Stderr
		if err := cmd.Run(); err != nil {
			fmt.Fprintln(os.Stderr, "could not build the Swift app:", err)
			os.Exit(1)
		}
	}
	args := append([]string{bin}, os.Args[1:]...)
	if err := syscall.Exec(bin, args, os.Environ()); err != nil {
		fmt.Fprintln(os.Stderr, "could not start pagecraft:", err)
		os.Exit(1)
	}
}

package main

import (
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

var (
	makeTargetPattern   = regexp.MustCompile(`(?m)^([a-z][a-z0-9-]*):`)
	codePattern         = regexp.MustCompile("(?s)```.*?```|`[^`\n]+`")
	shellCommentPattern = regexp.MustCompile(`(?m)(^|\s)#.*$`)
	makeCommandPattern  = regexp.MustCompile(`\bmake((?: +[a-z][a-z0-9-]*\b)+)`)
	linkPattern         = regexp.MustCompile(`\]\(([^)#\s]+)`)
)

// readText returns a repository file with line endings normalized for Windows checkouts.
func readText(t *testing.T, fileName string) string {
	t.Helper()
	contents, err := os.ReadFile(fileName)
	if err != nil {
		t.Fatalf("read %s: %v", fileName, err)
	}
	return strings.ReplaceAll(string(contents), "\r\n", "\n")
}

// TestDocumentation catches renamed Make targets, moved files, and undocumented workflows.
func TestDocumentation(t *testing.T) {
	targets := map[string]bool{}
	for _, match := range makeTargetPattern.FindAllStringSubmatch(readText(t, "Makefile"), -1) {
		targets[match[1]] = true
	}
	documents, err := filepath.Glob("docs/*.md")
	if err != nil {
		t.Fatalf("find documents: %v", err)
	}
	documents = append(documents, "AGENTS.md", "README.md", ".github/copilot-instructions.md")
	for _, document := range documents {
		t.Run(filepath.ToSlash(document), func(t *testing.T) {
			text := readText(t, document)
			for _, code := range codePattern.FindAllString(text, -1) {
				code = shellCommentPattern.ReplaceAllString(code, "")
				for _, match := range makeCommandPattern.FindAllStringSubmatch(code, -1) {
					for _, target := range strings.Fields(match[1]) {
						if !targets[target] {
							t.Errorf("make target %q does not exist", target)
						}
					}
				}
			}
			for _, match := range linkPattern.FindAllStringSubmatch(text, -1) {
				if strings.Contains(match[1], "://") {
					continue
				}
				if _, err := os.Stat(filepath.Join(filepath.Dir(document), match[1])); err != nil {
					t.Errorf("broken link %q: %v", match[1], err)
				}
			}
		})
	}
	workflows, err := filepath.Glob(".github/workflows/*.y*ml")
	if err != nil {
		t.Fatalf("find workflows: %v", err)
	}
	guide := readText(t, "docs/ci-cd.md")
	for _, workflow := range workflows {
		if name := filepath.Base(workflow); !strings.Contains(guide, "`"+name+"`") {
			t.Errorf("docs/ci-cd.md does not describe %s", name)
		}
	}
}

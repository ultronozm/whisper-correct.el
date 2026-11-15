EMACS ?= emacs
EMACSFLAGS ?= -Q --batch
DEPS ?=
LOAD_PATH = -L . $(foreach dir,$(DEPS),-L $(dir))
SOURCES = whisper-correct.el

.PHONY: check compile test clean

check: compile test

compile:
	$(EMACS) $(EMACSFLAGS) $(LOAD_PATH) --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile $(SOURCES) whisper-correct-tests.el

test:
	$(EMACS) $(EMACSFLAGS) $(LOAD_PATH) --eval '(setq load-prefer-newer t)' -l whisper-correct-tests.el -f ert-run-tests-batch-and-exit

clean:
	rm -f *.elc

BATS := ./test/bats/bin/bats
# One or more test files, or test/ for the whole suite. Never pass -r (see .claude/rules/testing.md).
TESTS ?= test/
# Print only failures, skips and a count, unless VERBOSE is set.
FORMAT := $(if $(VERBOSE),,-F "$(CURDIR)/test/test_helper/format-quiet")

.PHONY: test
test:
	@if [ ! -x $(BATS) ]; then \
	  echo 'make: test/bats/ is empty; run: git submodule update --init --recursive' >&2; \
	  exit 1; \
	fi
	@if command -v parallel >/dev/null 2>&1; then \
	  echo 'make: GNU parallel found; running tests in parallel'; \
	  BATS_FILE_EXTENSION=sh $(BATS) -j "$$(getconf _NPROCESSORS_ONLN)" $(FORMAT) $(TESTS); \
	else \
	  echo 'make: GNU parallel not on PATH; running tests serially'; \
	  BATS_FILE_EXTENSION=sh $(BATS) $(FORMAT) $(TESTS); \
	fi

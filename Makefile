# SPDX-License-Identifier: MIT

ZNAV_ZSH ?= zsh
ZNAV_BENCH_ITERS ?= 1000

.PHONY: all check lint test proof bench install uninstall install-macos-shortcut uninstall-macos-shortcut

all: test

lint:
	@for f in znav.plugin.zsh zsh-znav.plugin.zsh functions/znav functions/_znav functions/_znav_chpwd functions/_znav_directory_name functions/_znav_zshexit functions/_znav_precmd_once install.sh uninstall.sh macos/install-macos-shortcut.sh macos/uninstall-macos-shortcut.sh tests/*.zsh benchmarks/*.zsh; do \
		[ -f "$$f" ] || continue; \
		"$(ZNAV_ZSH)" -n "$$f" || exit 1; \
	done
	test -x install.sh && test -x uninstall.sh && test -x macos/install-macos-shortcut.sh && test -x macos/uninstall-macos-shortcut.sh && test -x benchmarks/run_bench.zsh && test -x benchmarks/info_efficiency.py && test -x benchmarks/update_readme.py

test: lint
	"$(ZNAV_ZSH)" ./tests/run_tests.zsh

proof:
	python3 ./proofs/verify_all.py
	python3 ./tests/audit_proofs.py

check: test proof

bench:
	ZNAV_BENCH_ITERS=$(ZNAV_BENCH_ITERS) "$(ZNAV_ZSH)" ./benchmarks/run_bench.zsh

install:
	./install.sh

uninstall:
	./uninstall.sh

install-macos-shortcut:
	./macos/install-macos-shortcut.sh

uninstall-macos-shortcut:
	./macos/uninstall-macos-shortcut.sh

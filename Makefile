EMACS ?= emacs
PYTHON ?= python3
export EMACS

.PHONY: check test package
check test package:
	$(PYTHON) scripts/build.py $@

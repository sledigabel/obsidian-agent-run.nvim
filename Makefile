.PHONY: test test-file lint

## Run all tests
test:
	@nvim --headless --noplugin -u tests/minimal_init.lua \
		-c 'lua arg = {"tests/"}; require("busted.runner")({standalone = false})' \
		-c 'qa!'

## Run a single test file, e.g.: make test-file FILE=tests/parser_spec.lua
test-file:
	@nvim --headless --noplugin -u tests/minimal_init.lua \
		-c 'lua arg = {"$(FILE)"}; require("busted.runner")({standalone = false})' \
		-c 'qa!'

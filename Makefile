ROCKS := .rocks
LUAROCKS := luarocks --lua-version 5.1 --tree $(ROCKS)

.PHONY: deps test

deps:
	$(LUAROCKS) install busted
	$(LUAROCKS) install nlua

test:
	eval "$$($(LUAROCKS) path)" && $(ROCKS)/bin/busted </dev/null

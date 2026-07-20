PREFIX ?= /usr/local
DESTDIR ?=

.PHONY: test install uninstall dist

test:
	./tests/test_imgconvert.sh

install:
	install -d "$(DESTDIR)$(PREFIX)/bin"
	install -m 0755 bin/imgconvert "$(DESTDIR)$(PREFIX)/bin/imgconvert"

uninstall:
	rm -f "$(DESTDIR)$(PREFIX)/bin/imgconvert"

dist:
	./scripts/make-dist

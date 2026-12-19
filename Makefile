.PHONY: build run server test docs clean

build:
	cmake -B build && cmake --build build
	cd apps/interpreter && dune build
	cd apps/lsp && dune build

run: build
	cd apps/interpreter && LD_LIBRARY_PATH=../../build dune exec bin/main.exe -- examples/finite.sun

server: build
	cd apps/server && LD_LIBRARY_PATH=../../build:../../build/lib/core:../../build/lib/drivers/kasa:../../build/lib/drivers/debug go run .

test: build
	LD_LIBRARY_PATH=$(CURDIR)/build dune test
	cd apps/server && go test ./...
	npm test -w @apollo/typescript

docs:
	npm run build -w @apollo/docs

clean:
	rm -rf build
	cd apps/interpreter && dune clean

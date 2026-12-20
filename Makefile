.PHONY: build run test docs clean

build:
	cmake -B build -DAPOLLO_BUILD_TESTS=ON && cmake --build build
	cd apps/interpreter && dune build
	cd apps/lsp && dune build

run: build
	cd apps/interpreter && LD_LIBRARY_PATH=../../build dune exec bin/main.exe -- run examples/finite.sun

test: build
	ctest --test-dir build --output-on-failure
	LD_LIBRARY_PATH=$(CURDIR)/build dune test

docs:
	npm run build -w @apollo/docs

clean:
	rm -rf build
	cd apps/interpreter && dune clean

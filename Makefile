.PHONY: build run clean

build:
	cmake -B build && cmake --build build
	cd interpreter && dune build

run: build
	cd interpreter && LD_LIBRARY_PATH=../build dune exec bin/main.exe -- examples/finite.sun

server: build
	cd apps/server && LD_LIBRARY_PATH=../../build:../../build/lib/core:../../build/lib/drivers/kasa:../../build/lib/drivers/debug go run .

clean:
	rm -rf build
	cd interpreter && dune clean

.PHONY: build run clean

build:
	cmake -B build && cmake --build build
	cd interpreter && dune build

run: build
	cd interpreter && LD_LIBRARY_PATH=../build/lib/core:../build/lib/connectors/kasa dune exec bin/main.exe

clean:
	rm -rf build
	cd interpreter && dune clean
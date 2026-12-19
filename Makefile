.PHONY: build run clean

build:
	cmake -B build && cmake --build build
	cd interpreter && dune build

run: build
	cd interpreter && LD_LIBRARY_PATH=../build dune exec bin/main.exe -- examples/finite.sun

server: build
	cd server && LD_LIBRARY_PATH=../build:../build/lib/core:../build/lib/connectors/kasa:../build/lib/connectors/debug go run main.go

clean:
	rm -rf build
	cd interpreter && dune clean

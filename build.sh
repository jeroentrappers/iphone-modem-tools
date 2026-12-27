#!/bin/sh
# Build the phone-side tools as static aarch64 binaries (musl), into out/.
#   CC: an aarch64 musl C compiler (default aarch64-linux-musl-gcc), e.g.
#       CC="clang --target=aarch64-linux-musl --sysroot=/path/to/sysroot -fuse-ld=lld" ./build.sh
#   CFLAGS: extra flags (the tools need nothing beyond libc and the kernel's UAPI headers)
set -e
cd "$(dirname "$0")"
CC=${CC:-aarch64-linux-musl-gcc}
mkdir -p out
for t in bbload/bbload bbact/bbact gnssd/gnssd gpioline/gpioline rmnetlink/rmnetlink; do
	$CC -O2 -Wall -Wextra -Wno-unused-parameter -static ${CFLAGS:-} -o out/${t#*/} $t.c
	echo "built out/${t#*/}"
done
# gpio is freestanding (raw syscalls, its own _start): no libc
$CC -O2 -static -nostdlib -ffreestanding -fno-stack-protector ${CFLAGS:-} -o out/gpio gpio/gpio.c
echo "built out/gpio"

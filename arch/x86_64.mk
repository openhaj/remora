# arch/x86_64.mk - 64-bit x86.
#
# Model for a new arch: copy this file to mk/arch/<name>.mk in the
# project that needs it. The name
# must not contain a dash, and is what `uname -m` says if it can be a host.
#
#   ARCH_DESC       one line, for people
#   ARCH_TRIPLE     arch part of the clang --target
#   ARCH_MARCH      default CPU flag, used when CPU is not set
#   ARCH_CPU_FLAG   flag that CPU=... is appended to (-mcpu= on ARM)
#   ARCH_CFLAGS     other flags that every object needs
#
# ARM only (they end the target name: none-eabi, linux-gnueabihf):
#   ARCH_GNU        arch part of the GNU tools, if not <name>
#   ARCH_EABI       `eabi`, without an OS
#   ARCH_LIBC_ABI   `eabi` or `eabihf`, on Linux
#
# Example, armv5te:
#   ARCH_DESC := 32-bit ARMv5TE    ARCH_MARCH    := -march=armv5te
#   ARCH_TRIPLE := armv5te         ARCH_CPU_FLAG := -mcpu=
#   ARCH_GNU := arm                ARCH_CFLAGS   := -marm -mfloat-abi=soft
#   ARCH_EABI := eabi              ARCH_LIBC_ABI := eabi

ARCH_DESC		:= 64-bit x86
ARCH_TRIPLE		:= x86_64
ARCH_MARCH		:=
ARCH_CPU_FLAG	:= -march=
ARCH_CFLAGS		:=

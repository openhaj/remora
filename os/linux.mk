# os/linux.mk - Linux.
#
# Model for a new OS: copy this file (or freestanding.mk, for a target
# without a libc) to mk/os/<name>.mk in the project that needs it, and
# write `include $(REMORA)/os/freestanding.mk` to start from it. The name
# is what `uname -s` says,
# in lower case, if it can be a host.
#
#   OS_DESC           one line, for people
#   OS_HOSTED         1 if there is a libc (needed by MODE=asan)
#   OS_TRIPLE         clang --target
#   OS_GNU_PREFIX     prefix of the GNU tools: arm-none-eabi-
#   OS_CPPFLAGS, OS_CFLAGS, OS_LDFLAGS
#   OS_CLANG_CFLAGS   flags that gcc does not know
#   OS_EXE, OS_SO     extension of a program (.exe) and of a shared
#                     library (so)

OS_DESC			:= Linux
OS_HOSTED		:= 1
OS_TRIPLE		:= $(ARCH_TRIPLE)-linux-gnu$(ARCH_LIBC_ABI)
OS_GNU_PREFIX	:= $(or $(ARCH_GNU),$(ARCH))-linux-gnu$(ARCH_LIBC_ABI)-
OS_SO			:= so

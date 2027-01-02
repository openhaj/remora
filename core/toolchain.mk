# core/toolchain.mk - compiler, archiver and target flags.
#
#   TOOLCHAIN=clang|gcc   default: clang when installed
#   CC=... CXX=... AR=... force a program
#   CPU=...               CPU of the target (see CPU_<arch> in config.mk)
#   SYSROOT=...           headers and libs of a hosted cross target. Also
#                         SYSROOT_<arch>, for `make package` for example
#
#   HOSTCC=...            compiler of this machine, for the tools
#
# Out: CC, CXX, AR, HOSTCC, TARGET_FLAGS, TARGET_LDFLAGS

_has = $(shell command -v $(firstword $(1)) 2>/dev/null)

ifeq ($(TOOLCHAIN),)
TOOLCHAIN	:= $(if $(call _has,clang),clang,gcc)
endif
ifeq ($(filter clang gcc,$(TOOLCHAIN)),)
$(call die,TOOLCHAIN must be clang or gcc (got '$(TOOLCHAIN)'))
endif

HOSTCC	?= $(if $(call _has,clang),clang,cc)

# Prefix of the GNU tools of a cross target: arm-none-eabi-
_gnu	:= $(if $(CROSS),$(OS_GNU_PREFIX))

ifneq ($(filter default undefined,$(origin CC)),)
CC	:= $(if $(filter clang,$(TOOLCHAIN)),clang,$(_gnu)gcc)
endif
ifneq ($(filter default undefined,$(origin CXX)),)
CXX	:= $(if $(filter clang,$(TOOLCHAIN)),clang++,$(_gnu)g++)
endif
# An archive of LTO objects needs the archiver of the compiler.
IS_CLANG	:= $(findstring clang,$(notdir $(firstword $(CC))))
ifneq ($(filter default undefined,$(origin AR)),)
AR	:= $(or $(notdir $(call _has,$(if $(IS_CLANG),llvm-ar,$(_gnu)gcc-ar))),$(_gnu)ar)
endif

ifeq ($(call _has,$(CC)),)
$(call die,compiler '$(CC)' not found for $(TARGET))
endif

CPU		?= $(lastword $(call _by,CPU))
SYSROOT	?= $(lastword $(call _by,SYSROOT))

TARGET_FLAGS := \
	$(if $(CPU),$(ARCH_CPU_FLAG)$(CPU),$(ARCH_MARCH)) $(ARCH_CFLAGS) $(OS_CFLAGS) \
	$(if $(SYSROOT),--sysroot=$(SYSROOT))
ifneq ($(IS_CLANG),)
TARGET_FLAGS := $(if $(CROSS),--target=$(OS_TRIPLE)) $(TARGET_FLAGS) $(OS_CLANG_CFLAGS)
endif

TARGET_LDFLAGS := $(OS_LDFLAGS) $(if $(IS_CLANG),$(if $(CROSS),-fuse-ld=lld))

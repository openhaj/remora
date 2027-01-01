# os/freestanding.mk - no OS, no libc.

OS_DESC			:= Freestanding (no OS, no libc)
OS_HOSTED		:=
OS_TRIPLE		:= $(ARCH_TRIPLE)-none-$(or $(ARCH_EABI),elf)
OS_GNU_PREFIX	:= $(or $(ARCH_GNU),$(ARCH))-$(if $(ARCH_EABI),none-eabi,elf)-
OS_CFLAGS		:= -ffreestanding -fno-builtin -fno-stack-protector
OS_CLANG_CFLAGS	:= -nostdlibinc
OS_LDFLAGS		:= -nostdlib -static
OS_SO			:= so

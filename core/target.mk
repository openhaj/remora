# core/target.mk - choose the target and check it is supported.
#
# In:  TARGETS, TARGETS_UNTESTED, DEFAULT_TARGET
# Out: TARGET, ARCH, OS, HOST, CROSS, VERIFIED, and the ARCH_* / OS_* descriptions
#
# TARGET is, in order:
#   1. TARGET=<arch>-<os>, or TARGET=host, on the command line
#   2. ARCH=<arch> and / or OS=<os> (the other one comes from the host)
#   3. DEFAULT_TARGET
#   4. the host, or <host arch>-freestanding when the project supports
#      that and not the host OS

_uname_m	:= $(shell uname -m)
_uname_s	:= $(shell uname -s | tr 'A-Z' 'a-z')

# Machines we build on that `uname -m` does not call by their arch/ name.
_host_amd64		:= x86_64
_host_arm64		:= aarch64

HOST_ARCH	:= $(or $(_host_$(_uname_m)),$(_uname_m))
HOST_OS		:= $(if $(filter mingw% msys% cygwin%,$(_uname_s)),windows,$(_uname_s))
HOST		:= $(HOST_ARCH)-$(HOST_OS)

KNOWN_ARCHS		:= $(sort $(basename $(notdir $(call addon_all,arch))))
KNOWN_OSES		:= $(sort $(basename $(notdir $(call addon_all,os))))
KNOWN_TARGETS	:= $(foreach a,$(KNOWN_ARCHS),$(foreach o,$(KNOWN_OSES),$(a)-$(o)))
SUPPORTED		:= $(filter $(TARGETS) $(TARGETS_UNTESTED),$(KNOWN_TARGETS))
VERIFIED		:= $(filter $(TARGETS),$(KNOWN_TARGETS))

# ----- Choice -----

_cmd = $(filter command,$(origin $(1)))

ifeq ($(TARGET),host)
override TARGET	:= $(HOST)
else ifeq ($(TARGET),)
  ifneq ($(call _cmd,ARCH)$(call _cmd,OS),)
override TARGET	:= $(if $(call _cmd,ARCH),$(ARCH),$(HOST_ARCH))-$(if $(call _cmd,OS),$(OS),$(HOST_OS))
  else ifneq ($(DEFAULT_TARGET),)
override TARGET	:= $(DEFAULT_TARGET)
  else ifneq ($(filter $(HOST),$(SUPPORTED)),)
override TARGET	:= $(HOST)
  else ifneq ($(filter $(HOST_ARCH)-freestanding,$(SUPPORTED)),)
override TARGET	:= $(HOST_ARCH)-freestanding
  else
override TARGET	:= $(HOST)
  endif
endif

override ARCH	:= $(firstword $(subst -, ,$(TARGET)))
override OS		:= $(patsubst $(ARCH)-%,%,$(TARGET))
CROSS			:= $(if $(filter $(HOST),$(TARGET)),,1)

# Values of a variable for the current arch, os, target and mode.
_by = $($(1)_$(ARCH)) $($(1)_$(OS)) $($(1)_$(TARGET)) $($(1)_$(MODE))

# ----- Checks -----

ifneq ($(NEEDS_TARGET),)

ifeq ($(filter $(TARGET),$(KNOWN_TARGETS)),)
$(call die,unknown target '$(TARGET)'. Archs: $(KNOWN_ARCHS). OS: $(KNOWN_OSES). \
Others need a file in mk/arch/ or mk/os/)
endif

# full | untested | freestanding | (empty: not supported)
SUPPORT := $(firstword $(if $(MK_TOOL),full) \
	$(if $(filter $(TARGETS),$(TARGET)),full) \
	$(if $(filter $(TARGETS_UNTESTED),$(TARGET)),untested) \
	$(if $(HAS_LIB),$(if $(filter $(TARGETS),$(ARCH)-freestanding),freestanding)))

ifeq ($(SUPPORT),)
$(call die,$(PROJECT_NAME) does not support $(TARGET)$(if $(CROSS),, (this host)). \
Supported: $(SUPPORTED). Use TARGET=<arch>-<os>)
endif

include $(call addon,arch/$(ARCH))
include $(call addon,os/$(OS))

endif

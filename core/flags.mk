# core/flags.mk - final compile and link flags.
#
# Out: ALL_CPPFLAGS, ALL_CFLAGS, ALL_CXXFLAGS, ALL_LDFLAGS, ALL_LDLIBS, DIAG
#
# CPPFLAGS, CFLAGS, CXXFLAGS, LDFLAGS and LDLIBS from the command line or the
# environment are added last.
#
# _of: the product they are for, when it matters. Set while a product is
# linked, and while the files of one with its own flags are compiled.

WARNINGS ?= \
	-Wall -Wextra -Wpedantic \
	-Wshadow -Wconversion -Wsign-conversion -Wcast-align \
	-Wstrict-prototypes -Wmissing-prototypes -Wmissing-declarations \
	-Wold-style-definition -Wpointer-arith -Wwrite-strings -Wundef \
	-Wredundant-decls -Wnested-externs

ifeq ($(MODE),release)
_mode_cppflags	:= -DNDEBUG
_mode_cflags	:= -O2
else ifeq ($(MODE),debug)
_mode_cflags	:= -O0 -g3
else ifeq ($(MODE),asan)
  ifeq ($(OS_HOSTED),)
$(call die,MODE=asan needs an OS$(,) $(TARGET) has none)
  endif
_mode_cflags	:= -O1 -g3 -fno-omit-frame-pointer -fsanitize=address,undefined
_mode_ldflags	:= -fsanitize=address,undefined
else
$(call die,MODE must be release$(,) debug or asan (got '$(MODE)'))
endif

# Flags for this project and its dependents.
PUBLIC_CPPFLAGS	:= $(EXPORT_CPPFLAGS) $(call _by,EXPORT_CPPFLAGS)
PUBLIC_CFLAGS	:= $(EXPORT_CFLAGS) $(call _by,EXPORT_CFLAGS)
PUBLIC_LDFLAGS	:= $(EXPORT_LDFLAGS) $(call _by,EXPORT_LDFLAGS)
PUBLIC_LDLIBS	:= $(EXPORT_LDLIBS) $(call _by,EXPORT_LDLIBS)

_macro := $(shell echo '$(PROJECT_NAME)' | tr 'a-z.-' 'A-Z__')

_isolated	= $(if $(_of),$($(_of)_ISOLATED))
# $(call _own,CFLAGS): the flags of this product only.
_own		= $(if $(_of),$($(_of)_$(1)) $(call _by,$(_of)_$(1)))
_pic		= $(if $(_isolated),$(filter shared,$($(_of)_TYPE)),$(filter 1,$(MK_PIC)))

ALL_CPPFLAGS = $(strip \
	$(if $(_isolated),,-I$(INC_DIR) -I$(SRC_DIR) -D$(_macro)_VERSION='"$(VERSION)"') \
	$(OS_CPPFLAGS) $(_mode_cppflags) \
	$(if $(_isolated),,$(PUBLIC_CPPFLAGS) $(PROJECT_CPPFLAGS) $(call _by,PROJECT_CPPFLAGS) \
	$(DEP_CPPFLAGS)) $(call _own,CPPFLAGS) $(CPPFLAGS))

# Common to every language.
_codegen = $(TARGET_FLAGS) $(_mode_cflags) \
	$(if $(filter freestanding,$(SUPPORT)),-ffreestanding) \
	$(if $(_pic),-fPIC) $(if $(filter 1,$(WERROR)),-Werror) \
	$(if $(_isolated),,$(DEP_CFLAGS) $(PUBLIC_CFLAGS))

ALL_CFLAGS = $(strip \
	-std=$(STD) $(WARNINGS) $(_codegen) \
	$(if $(_isolated),,$(PROJECT_CFLAGS) $(call _by,PROJECT_CFLAGS)) $(call _own,CFLAGS) $(CFLAGS))

_c_only = -Wstrict-prototypes -Wmissing-prototypes -Wold-style-definition -Wnested-externs
ALL_CXXFLAGS = $(strip \
	-std=$(or $(CXXSTD),c++17) $(filter-out $(_c_only),$(WARNINGS)) $(_codegen) \
	$(if $(_isolated),,$(PROJECT_CXXFLAGS) $(call _by,PROJECT_CXXFLAGS)) $(call _own,CXXFLAGS) $(CXXFLAGS))

ALL_LDFLAGS = $(strip \
	$(TARGET_FLAGS) $(TARGET_LDFLAGS) $(_mode_ldflags) \
	$(if $(_isolated),,$(DEP_LDFLAGS) $(PUBLIC_LDFLAGS) \
	$(PROJECT_LDFLAGS) $(call _by,PROJECT_LDFLAGS)) $(LDFLAGS))

ALL_LDLIBS = $(strip \
	$(if $(_isolated),,$(DEP_LIBS) $(DEP_LDLIBS) $(PUBLIC_LDLIBS) \
	$(PROJECT_LDLIBS) $(call _by,PROJECT_LDLIBS)) $(LDLIBS))

# Compiler messages are captured, so the color has to be asked for.
DIAG := $(if $(_color),-fdiagnostics-color=always)

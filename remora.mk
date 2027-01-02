# remora.mk - entry point of the engine, included by the Makefile of a
# project:
#
#   include remora/remora.mk
#
# The engine lives in its own directory and reads, from the project:
#
#   config.mk    what to build                    needed
#   sources.mk   the source files                 needed
#   project.mk   rules of this project only       optional
#   mk/arch/, mk/os/, mk/lang/                    optional
#                more archs, OSes and languages, in files like the ones
#                of arch/, os/ and lang/ here
#
# It writes in build/ and release/ only. Anything else is the project's.
#
# HOW IT WORKS
#
#   1. target.mk picks the target (TARGET=, else the host) and checks that
#      config.mk supports it; toolchain.mk and flags.mk deduce the
#      compiler (clang if possible) and the flags.
#   2. deps.mk finds each dependency: shared by a project above, given by
#      the caller (<NAME>_DIR=), or its submodule, pulled if empty. Each
#      one does the same for its own, so every library exists once.
#   3. Every project reports its files and flags (api.mk). That is the
#      plan: the totals are known before the first compile.
#   4. The products are compiled together, then linked in order, the base
#      project last (plan.mk, build.mk),
#      and display.mk draws the progress. Only what changed is compiled.
#
# README.md has the details.

ifeq ($(filter 4.% 5.%,$(MAKE_VERSION)),)
$(error GNU make 4.0 or later is needed (this is $(MAKE_VERSION)))
endif

.DEFAULT_GOAL	:= all
MAKEFLAGS		+= --no-print-directory
.SUFFIXES:
, := ,

PROJECT_DIR	:= $(CURDIR)

# Directory of the engine, and where archs, OSes and languages are found:
# the base project, then this one, then the engine. So a project and its
# dependencies are all compiled with the files of the base.
REMORA		:= $(patsubst %/,%,$(dir $(lastword $(MAKEFILE_LIST))))
# $(call addon,arch/x86_64): that file. $(call addon_all,arch): all of them.
_addon_dirs	:= $(addsuffix /mk,$(MK_CWD)) mk $(REMORA)
addon		= $(firstword $(wildcard $(addsuffix /$(1).mk,$(_addon_dirs))))
addon_all	= $(wildcard $(addsuffix /$(1)/*.mk,$(_addon_dirs)))
MODE		?= release

include $(REMORA)/core/color.mk
include config.mk

NAME		:= $(or $(NAME),$(PROJECT_NAME))
DEPS_DIR	:= $(or $(DEPS_DIR),lib)

include $(REMORA)/core/products.mk

# These work whatever the target is, even on an unsupported host.
_no_target		:= print-% package help targets all-targets clean fclean format init headers-add headers-check
NEEDS_TARGET	:= $(filter-out $(_no_target),$(or $(MAKECMDGOALS),all))

include $(REMORA)/core/target.mk

# ----- Plan: set here by the base, received by the deps -----

# _resolve, _export, _objects and _build are the only goals that run
# inside a plan: any other goal makes this project the base.
ifeq ($(filter _%,$(MAKECMDGOALS)),)
override MK_OUT			:= $(abspath $(BUILD_DIR))/$(TARGET)$(addprefix /,$(VARIANT))/$(MODE)
override MK_HOST_OUT	:= $(abspath $(BUILD_DIR))/$(HOST)/release
override MK_PLAN		:=
override MK_AS			:=
override MK_UNIT		:=
override MK_TOOL		:=
override MK_CWD			:= $(CURDIR)
override MK_PIC			= $(if $(filter shared,$(foreach p,$(_available),$(if $($(p)_ISOLATED),,$(call product_type,$(p))))),1)
endif
MK_ID := $(or $(MK_AS),$(PROJECT_NAME))

ifneq ($(NEEDS_TARGET),)
include $(REMORA)/core/toolchain.mk
include $(REMORA)/core/files.mk
include $(REMORA)/core/flags.mk
include $(REMORA)/core/deps.mk
include $(REMORA)/core/api.mk
include $(REMORA)/core/build.mk
include $(REMORA)/core/display.mk
endif

# Rules of this project only (see README.md). EXTRA_OUTPUTS: files made
# from the result, when this project is the base.
-include project.mk
ifeq ($(MK_AS)$(MK_TOOL),)
  ifneq ($(filter $(MK_UNIT),$(lastword $(UNITS))),)
_build: $(EXTRA_OUTPUTS)
  endif
ALL_OUTPUTS := $(OUTPUTS) $(EXTRA_OUTPUTS)
endif

# ----- Build -----

all: MK_PLAN := $(MK_OUT)/plan
all:
	@$(show_header)
ifneq ($(strip $(DEP_NAMES) $(TOOLS)),)
	@$(call section,Dependencies)
endif
	+@$(call walk,$(MK_PLAN))
	@$(call section,Sources)
	@$(show_plan)
	@$(call section,Build)
	+@$(build_plan)
	@$(if $(OUTPUTS),\
		printf '\n'; printf '%s\n' $(foreach o,$(ALL_OUTPUTS),'$(C_OK)OK$(C_RESET) $(o:$(CURDIR)/%=%)'),\
		printf '\n%s\n' '$(C_WARN)No file listed in sources.mk for $(TARGET)$(C_RESET)')
	@$(if $(UNLISTED_SRC),echo '$(C_WARN)warning$(C_RESET): $(words $(UNLISTED_SRC)) file(s) of $(SRC_DIR)/ not in sources.mk$(,) see `make sources`',:)

release debug asan:
	+@$(MAKE) all MODE=$@

# RUN=<program> chooses one, if there are several.
_run_exec = $(if $(RUN),$(filter %/$(RUN)$(OS_EXE),$(EXEC)),$(if $(word 2,$(EXEC)),,$(EXEC)))
run: all
	$(if $(EXEC),,$(call die,make run: no program for $(TARGET)))
	$(if $(_run_exec),,$(call die,make run: choose one with RUN=: $(notdir $(EXEC))))
	$(if $(CROSS),$(call die,cannot run a $(TARGET) program on $(HOST)))
	@$(_run_exec) $(ARGS)

# Every product, for every verified target (TARGETS). Goes on after a failure,
# fails at the end.
all-targets:
	+@ok=; ko=; for t in $(VERIFIED); do \
		if $(MAKE) all TARGET=$$t ONLY=$(or $(ONLY),all); then ok="$$ok $$t"; else ko="$$ko $$t"; fi; echo; \
	done; \
	$(call section,Targets); \
	for t in $$ok; do echo "  $(C_OK)ok$(C_RESET)      $$t"; done; \
	for t in $$ko; do echo "  $(C_ERR)failed$(C_RESET)  $$t"; done; \
	[ -z "$$ko" ]

# Copy the result to $(RELEASE_DIR)/, with the version and target in its name:
# libfoo-0.1.0-x86_64-linux.a, libfoo-0.1.0-x86_64-linux-debug.a
_tag = $(VERSION)-$(TARGET)$(addprefix -,$(VARIANT))$(if $(filter-out release,$(MODE)),-$(MODE))
dist: all
	@mkdir -p $(RELEASE_DIR)
	@$(foreach o,$(OUTPUTS),cp $(o) $(RELEASE_DIR)/$(basename $(notdir $(o)))-$(_tag)$(suffix $(o)) && \
		echo '$(C_OK)OK$(C_RESET) $(RELEASE_DIR)/$(basename $(notdir $(o)))-$(_tag)$(suffix $(o))' &&) :

clean:
	@echo '$(C_WARN)RM$(C_RESET) $(BUILD_DIR)/'
	@rm -rf $(BUILD_DIR)

fclean: clean
	@echo '$(C_WARN)RM$(C_RESET) $(RELEASE_DIR)/'
	@rm -rf $(RELEASE_DIR)

re:
	+@$(MAKE) clean
	+@$(MAKE) all

# ----- Information -----

# The files of this project, by category, and the ones not built.
_list = $(if $(2),printf '\n%s\n' '  $(1)'; printf '    %s\n' $(2);)
sources:
	@echo '$(C_TITLE)$(PROJECT_NAME)$(C_RESET): $(words $(SRC)) files for $(C_NAME)$(TARGET)$(C_RESET)'
	@$(foreach g,$(ACTIVE_GROUPS),$(call _list,$(C_NAME)$(g)$(C_RESET)$(if $(SINGLE),, $(C_DIM)in $(call group_users,$(g))$(C_RESET)),$(call group_files,$(g)))) \
	$(call _list,$(C_DIM)Other targets only$(C_RESET),$(OTHER_SRC)) \
	$(call _list,$(C_WARN)Not in sources.mk$(C_RESET),$(UNLISTED_SRC)) :

# make print-VERSION: the value of a variable, for scripts.
print-%:
	@echo '$($*)'

targets:
	@echo '$(C_TITLE)$(PROJECT_NAME)$(C_RESET): supported targets'
	@$(foreach t,$(SUPPORTED),echo '  $(C_NAME)$(t)$(C_RESET)$(if \
		$(filter $(t),$(HOST)), (host))$(if $(filter $(t),$(TARGET)), (default))$(if \
		$(filter $(TARGETS),$(t)),, $(C_WARN)(untested)$(C_RESET))';) :

# ----- Package -----

_headers = find . -type f \( -name '*.h' -o -name '*.hpp' -o -name '*.inl' \)

# Every file of a release: see scripts/release.sh.
package:
	+@$(REMORA)/scripts/release.sh $(ARGS)

# What a release has for one target, in the directory $(STAGE).
stage: all
	$(if $(STAGE),,$(call die,usage: make stage STAGE=<directory>))
	@mkdir -p $(STAGE)
	@$(if $(EXEC),mkdir -p $(STAGE)/bin && cp $(EXEC) $(STAGE)/bin/,:)
	@$(if $(LIBS),mkdir -p $(STAGE)/lib && cp $(LIBS) $(STAGE)/lib/,:)
ifneq ($(HAS_LIB),)
	@cd $(INC_DIR) && $(_headers) | while IFS= read -r h; do \
		mkdir -p "$(abspath $(STAGE))/include/$$(dirname "$$h")" && \
		cp "$$h" "$(abspath $(STAGE))/include/$$h" || exit 1; \
	done
endif
	@for f in $(filter-out $(addprefix %/,$(notdir $(OUTPUTS))),$(EXTRA_OUTPUTS)) \
		$(wildcard LICENSE README.md CHANGELOG.md) $(PACKAGE_FILES); do \
		cp "$$f" $(STAGE)/ || exit 1; \
	done

# ----- Install -----

# Left out if the project has its own.
ifeq ($(filter install,$(PROJECT_TARGETS)),)

PREFIX	?= /usr/local
DESTDIR	?=
_root	:= $(abspath $(DESTDIR)$(PREFIX))
_to		= $(addprefix $(_root)/bin/,$(notdir $(EXEC))) $(addprefix $(_root)/lib/,$(notdir $(LIBS)))

install: all
	@for f in $(_to); do \
		mkdir -p "$${f%/*}" && cp "$(MK_OUT)/$${f##*/}" "$$f" && echo "$(C_OK)OK$(C_RESET) $$f" || exit 1; \
	done
ifneq ($(HAS_LIB),)
	@cd $(INC_DIR) && $(_headers) | while IFS= read -r h; do \
		mkdir -p "$(_root)/include/$$(dirname "$$h")" && cp "$$h" "$(_root)/include/$$h" || exit 1; \
	done
endif

uninstall:
	@for f in $(_to); do rm -f "$$f"; echo "$(C_WARN)RM$(C_RESET) $$f"; done
ifneq ($(HAS_LIB),)
	@cd $(INC_DIR) && $(_headers) | while IFS= read -r h; do \
		rm -f "$(_root)/include/$$h"; \
	done
endif

endif

# ----- Tooling -----

# compile_commands.json for clangd (needs `bear`).
compdb:
	@command -v bear >/dev/null 2>&1 || { echo 'bear not found'; exit 1; }
	+@$(MAKE) clean
	+@bear -- $(MAKE) all

# clang-tidy on every source file (uses .clang-tidy).
tidy:
	@clang-tidy $(SRCS) -- $(ALL_CPPFLAGS) -std=$(STD)

format:
	@[ -f .clang-format ] || { echo 'No .clang-format file'; exit 1; }
	@find $(SRC_DIR) $(INC_DIR) -type f \( -name '*.c' -o -name '*.h' \) \
		-exec clang-format -i {} +

init:
	@git config core.hooksPath $(REMORA)/hooks
	@echo '$(C_OK)OK$(C_RESET) git hooks are active'

headers-add:
	@find $(SRC_DIR) $(INC_DIR) -type f \( -name '*.c' -o -name '*.h' -o -name '*.hpp' \
		-o -name '*.cpp' -o -name '*.inl' -o -name '*.S' \) \
		-exec $(REMORA)/scripts/header.sh {} \;

headers-check:
	@$(REMORA)/scripts/header-check.sh

_help = printf '  $(C_NAME)%-15s$(C_RESET) %s\n'
help:
	@echo '$(C_TITLE)$(PROJECT_NAME)$(C_RESET) $(VERSION) ($(if $(SINGLE),$(TYPE),$(PRODUCTS)))'
	@$(call section,Build)
	@$(_help) 'all' 'build for the default target' \
		'debug / asan' 'same, with MODE=debug or MODE=asan' \
		'all-targets' 'build for every supported target' \
		'dist' 'build and copy to $(RELEASE_DIR)/ with version and target in the name' \
		'package' 'build every file of a release (ARGS=--snapshot to try)' \
		'run' 'build and run (programs only, ARGS="...", RUN=<name>)' \
		$(if $(filter install,$(PROJECT_TARGETS)),,'install' 'install to $$(DESTDIR)$$(PREFIX); also: uninstall') \
		'clean / fclean' 'remove $(BUILD_DIR)/; fclean: and $(RELEASE_DIR)/' \
		're' 'clean + all'
ifneq ($(PROJECT_HELP),)
	@$(call section,$(PROJECT_NAME))
	@$(_help) $(PROJECT_HELP)
endif
	@$(call section,Information)
	@$(_help) 'targets' 'list the supported targets' \
		'sources' 'list the files built for TARGET, and the others' \
		'report' 'libraries and file counts, for programs'
	@$(_help) 'deps' 'list the dependencies, without pulling anything' \
		'deps-init' 'pull the missing ones, without building'
	@$(call section,Tooling)
	@$(_help) 'compdb' 'generate compile_commands.json (bear)' \
		'tidy / format' 'run clang-tidy / clang-format' \
		'init' 'install the git hooks' \
		'headers-add' 'add missing license headers; also: headers-check'
	@$(call section,Options)
	@$(_help) 'TARGET=' '<arch>-<os> or host' \
		'MODE=' 'release, debug or asan' \
		'TOOLCHAIN=' 'clang (default) or gcc; or CC= AR= CPU= SYSROOT=' \
		'<NAME>_DIR=' 'use this copy of a dep; <NAME>_LIB= for a built archive' \
		'OFFLINE=1' 'never pull' \
		$(if $(SINGLE),,'ONLY=' 'build one product: $(PRODUCTS)$(,) or all') \
		'WERROR=1' 'warnings are errors' \
		'SHOW_FLAGS=1' 'print the commands' \
		'UNWIND=1' 'one line per file' \
		'COLOR=' 'auto, always or never'

.PHONY: all release debug asan run all-targets dist package stage clean fclean re sources targets \
	install uninstall compdb tidy format init headers-add headers-check help \
	$(PROJECT_TARGETS)

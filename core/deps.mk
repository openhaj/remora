# core/deps.mk - find, fetch and describe the dependencies.
#
# The project make is started from is the base. It walks the tree:
# every project finds its own deps, in this order:
#
#   1. already found by a project above, or earlier in the walk: shared
#   2. <NAME>_DIR=path given by the caller: provided
#      (with <NAME>_LIB=path as well, that archive is linked as is)
#   3. the submodule $(DEPS_DIR)/<name>; pulled if it is empty
#
# then reports itself to the base. So each library exists once, whoever
# needs it, and the base knows every file before the first compile.
#
# The walk is written to the plan, described in core/api.mk.

DEP_NAMES := $(if $(MK_TOOL),,$(foreach d,$(DEPS),$(firstword $(subst >=, ,$(d)))))

# ----- Flags from the deps (once they are in the plan) -----

ifneq ($(MK_PLAN),)
-include $(wildcard $(MK_PLAN)/*.mk)

_closure	:= $(sort $(foreach d,$(DEP_NAMES),$(d) $($(d).closure)))
# A static library goes before the ones it uses: reverse build order.
_order		:= $(if $(_closure),$(shell awk '!seen[$$1]++ { print $$1 }' $(MK_PLAN)/order 2>/dev/null))
DEP_ORDER	:= $(strip $(call _reverse,$(filter $(_closure),$(_order))))

DEP_CPPFLAGS	:= $(foreach d,$(DEP_ORDER),$($(d).cppflags))
DEP_CFLAGS		:= $(foreach d,$(DEP_ORDER),$($(d).cflags))
DEP_LDFLAGS		:= $(foreach d,$(DEP_ORDER),$($(d).ldflags))
DEP_LDLIBS		:= $(foreach d,$(DEP_ORDER),$($(d).ldlibs))
DEP_LIBS		:= $(foreach d,$(DEP_ORDER),$($(d).lib))
DEP_CXX			:= $(firstword $(foreach d,$(DEP_ORDER),$($(d).cxx)))
endif

# ----- Find one dep -----

_prefix	= $(shell echo '$(1)' | tr 'a-z.-' 'A-Z__')
_abs	= $(if $(1),$(abspath $(if $(filter /%,$(1)),$(1),$(MK_CWD)/$(1))))

# One line of the dependency list: name, state, color, text.
_dep_row = printf '  %s%-12s%s %s%-10s%s %s\n' \
	'$(C_NAME)' "$(1)" '$(C_RESET)' '$(3)' "$(2)" '$(C_RESET)' "$(4)"

# $(call _locate,name,dir given,lib given)
define _locate
	set -- $$(awk -v n='$(1)' '$$1 == n { print; exit }' $(MK_PLAN)/locs); \
	if [ $$# -gt 0 ]; then \
		if [ "$$4" != '$(MK_ID)' ] && [ "$$3" != missing ]; then \
			$(call _dep_row,$(1),shared,$(C_DIM),for $(MK_ID)$(,) from $$4); \
		fi; \
	else \
		dir='$(CURDIR)/$(DEPS_DIR)/$(1)'; lib='$(or $(3),-)'; \
		url=$$(git config -f .gitmodules --get-regexp '^submodule\..*\.(path|url)$$' 2>/dev/null \
			| awk -v p='$(DEPS_DIR)/$(1)' '{ k = $$1; sub(/\.[a-z]*$$/, "", k) } \
				$$1 ~ /\.path$$/ && $$2 == p { key = k } \
				$$1 ~ /\.url$$/ { u[k] = $$2 } END { print u[key] }'); \
		if [ -n '$(2)' ]; then \
			dir='$(2)'; from=provided; \
			[ -d "$$dir" ] || { echo '$(C_ERR)$(1): $(call _prefix,$(1))_DIR: no such directory: $(2)$(C_RESET)' >&2; exit 1; }; \
			[ "$$lib" = - ] || [ -f "$$lib" ] || { echo '$(C_ERR)$(1): $(call _prefix,$(1))_LIB: no such file: $(3)$(C_RESET)' >&2; exit 1; }; \
			$(call _dep_row,$(1),provided,$(C_OK),for $(MK_ID)$(,) by the caller: $$dir); \
		elif [ -f "$$dir/Makefile" ]; then \
			from=submodule; \
			$(call _dep_row,$(1),submodule,,for $(MK_ID)$(,) in $${dir#$(MK_CWD)/}); \
		elif [ '$(MK_LIST)' = 1 ]; then \
			from=missing; \
			$(call _dep_row,$(1),missing,$(C_WARN),for $(MK_ID)$(,) from $${url:-an undeclared submodule}); \
		elif [ -z "$$url" ]; then \
			echo '$(C_ERR)$(1): needed by $(MK_ID), not provided and not a submodule.$(C_RESET)' >&2; \
			echo "  in $(CURDIR): git submodule add <url> $(DEPS_DIR)/$(1)" >&2; \
			echo '  or give it:   make $(call _prefix,$(1))_DIR=<path>' >&2; \
			exit 1; \
		elif [ '$(OFFLINE)' = 1 ]; then \
			echo '$(C_ERR)$(1): needed by $(MK_ID), not provided, and OFFLINE=1 forbids to pull it.$(C_RESET)' >&2; \
			exit 1; \
		else \
			from=pulled; \
			$(call _dep_row,$(1),pulling,$(C_WARN),for $(MK_ID)$(,) from $$url); \
			out=$$(git submodule update --init -- '$(DEPS_DIR)/$(1)' 2>&1) \
				&& [ -f "$$dir/Makefile" ] \
				|| { printf '%s\n' "$$out" '$(C_ERR)$(1): pull failed (for $(MK_ID))$(C_RESET)' >&2; exit 1; }; \
			$(call _dep_row,$(1),pulled,$(C_OK),for $(MK_ID)$(,) in $${dir#$(MK_CWD)/} @ $$(git -C "$$dir" rev-parse --short HEAD)); \
		fi; \
		echo "$(1) $$dir $$from $(MK_ID) $$lib $${url:--}" >> $(MK_PLAN)/locs; \
	fi
endef

# ----- Let one dep describe itself -----

# $(call _visit,name)
define _visit
	set -- $$(awk -v n='$(1)' '$$1 == n { print; exit }' $(MK_PLAN)/locs); \
	if [ -f $(MK_PLAN)/$(1).mk ] || [ "$$3" = missing ]; then :; \
	elif [ -f $(MK_PLAN)/$(1).seen ]; then \
		echo '$(C_ERR)dependency cycle: $(1) <-> $(MK_ID)$(C_RESET)' >&2; exit 1; \
	elif grep -qs 'remora\.mk' "$$2/Makefile"; then \
		api=$(if $(filter /%,$(REMORA)),$(REMORA),"$$2/$(REMORA)")/core/api.mk; \
		[ -f "$$api" ] || $(MAKE) -s -C "$$2" print-VERSION >/dev/null || exit 1; \
		grep -qs '^MK_API := $(MK_API)$$' "$$api" || { \
			echo "$(C_ERR)$(1): its remora does not match the one of $(MK_ID) (API $(MK_API)).$(C_RESET)" >&2; \
			echo "  update both: git submodule update --remote $(REMORA), here and in $$2" >&2; exit 1; }; \
		$(MAKE) -C "$$2" _resolve MK_AS='$(1)' || exit 1; \
	elif [ "$$5" != - ]; then \
		{ echo '$(1).version := ?'; echo "$(1).lib := $$5"; \
		  echo "$(1).cppflags := -isystem $$2/include"; } > $(MK_PLAN)/$(1).mk; \
		echo "$(1) ? - 0 0 $$5 $$2 - $$(basename "$$5") -" >> $(MK_PLAN)/order; \
	else \
		echo "$(C_ERR)$(1): $$2 does not use remora.$(C_RESET)" >&2; \
		echo '  give a built archive: make $(call _prefix,$(1))_DIR=<path> $(call _prefix,$(1))_LIB=<file.a>' >&2; \
		exit 1; \
	fi
endef

# $(call _check_version,name,minimum)
define _check_version
	awk -v n='$(1)' -v min='$(2)' ' \
		$$1 == n && $$2 != "?" { \
			split($$2, a, /[.-]/); split(min, b, /[.-]/); \
			for (i = 1; i <= 3; i++) if (a[i] + 0 != b[i] + 0) { \
				if (a[i] + 0 < b[i] + 0) printf "  $(C_WARN)warning$(C_RESET): $(MK_ID) wants %s >= %s, got %s\n", n, min, $$2; \
				exit } }' $(MK_PLAN)/order
endef

.PHONY: _resolve deps deps-init

_resolve:
	+@: > $(MK_PLAN)/$(MK_ID).seen
	$(foreach d,$(DEP_NAMES),$(call _locate_line,$(d)))
	$(foreach d,$(DEP_NAMES),$(call _visit_line,$(d)))
	$(foreach d,$(DEPS),$(if $(findstring >=,$(d)),$(call _version_line,$(d))))
	+@$(MAKE) _export

# One recipe line per dep.
define _locate_line
+@$(call _locate,$(1),$(call _abs,$($(call _prefix,$(1))_DIR)),$(call _abs,$($(call _prefix,$(1))_LIB)))

endef
define _visit_line
+@$(call _visit,$(1))

endef
define _version_line
+@$(call _check_version,$(firstword $(subst >=, ,$(1))),$(lastword $(subst >=, ,$(1))))

endef

# ----- Targets -----

# List the deps. Never pulls: what is not there is shown as missing.
deps:
	@$(if $(DEP_NAMES),:,echo 'No dependency.')
	+@$(call walk,$(MK_OUT)/plan.list,MK_LIST=1)

# Pull the missing submodules and build nothing.
deps-init:
	+@$(call walk,$(MK_OUT)/plan.list)

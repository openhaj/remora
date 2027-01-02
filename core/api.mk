# core/api.mk - what every project answers when another one builds it.
#
# The project make is started from is the base. It calls, in the
# directory of each library (and in its own):
#
#   _resolve   find the deps (core/deps.mk), then report this project
#   _build     compile and link it, showing its progress
#
# The reports are the plan, in $(MK_PLAN):
#   order       one line per product, in build order:
#               project version counts files todo output dir product
#               label tool
#               (counts: files per extension, `c:9$(,)S:1`; todo: files
#               to compile, the others are up to date; product: `-` if
#               there is nothing to build; label: name shown; tool: 1 if
#               it is built for this machine, else `-`)
#   <name>.mk   flags for the dependents
#   locs        where each dep comes from: name dir origin owner lib url
#
# Variables passed down (never set them by hand):
#   MK_PLAN  plan directory        MK_OUT   output directory
#   MK_AS    name of this dep      MK_CWD   directory of the base
#   MK_PIC   1: build with -fPIC     MK_UNIT  product to build
#   MK_TOOL  1: MK_UNIT is a tool    MK_HOST_OUT  output of the tools

MK_API := 3

NEEDS_CXX := $(firstword $(DEP_CXX) $(foreach l,$(SRC_LANGS),$(LANG_$(l)_CXX)))

# ----- Report this project to the base -----

# A prebuilt archive is linked as is: nothing to compile.
_prebuilt = $(filter-out -,$(shell awk '$$1 == "$(MK_ID)" { print $$5; exit }' $(MK_PLAN)/locs))

define _export_text
$(MK_ID).version := $(VERSION)
$(MK_ID).lib := $(or $(_prebuilt),$(STATIC_LIB))
$(MK_ID).cppflags := -isystem $(CURDIR)/$(INC_DIR) $(PUBLIC_CPPFLAGS)
$(MK_ID).cflags := $(PUBLIC_CFLAGS)
$(MK_ID).ldflags := $(PUBLIC_LDFLAGS)
$(MK_ID).ldlibs := $(PUBLIC_LDLIBS)
$(MK_ID).cxx := $(NEEDS_CXX)
$(MK_ID).closure := $(_closure)
endef

_export:
	$(file >$(MK_PLAN)/$(MK_ID).mk,$(_export_text))
ifneq ($(MK_AS),)
	$(if $(ACTIVE),,$(call die,$(MK_ID): no static library for $(TARGET)$(,) it cannot be used as a dependency))
endif
	$(if $(filter untested,$(SUPPORT)),@echo '  $(C_WARN)warning$(C_RESET): $(MK_ID) is untested on $(TARGET)')
	$(foreach t,$(TOOLS),$(call _tool_line,$(t)))
	+@$(if $(_prebuilt),echo '$(MK_ID) $(VERSION) - 0 0 $(_prebuilt) $(CURDIR) - $(notdir $(_prebuilt)) -' \
		>> $(MK_PLAN)/order,$(foreach u,$(or $(UNITS),-),$(call _unit_line,$(u))))

# Report one product.
_unit_line = todo=$$($(MAKE) -n _objects MK_COUNT=1 MK_UNIT=$(1) | grep -c '@STEP@'); \
	echo "$(MK_ID) $(VERSION) $(call _counts,$(call unit_src,$(1))) $(words $(call unit_src,$(1))) $$todo \
$(or $(firstword $(call unit_outputs,$(1))),-) $(CURDIR) $(1) $(call unit_label,$(1)) $(or $(MK_TOOL),-)" >> $(MK_PLAN)/order;

# A tool reports itself: its target is not the same.
define _tool_line
@$(call _dep_row,$(1),tool,,for $(MK_ID)$(,) runs on $(HOST))
	+@$(MAKE) _tool $(_tool_args) MK_UNIT=$(1)

endef
_tool:
	+@$(call _unit_line,$(MK_UNIT))

.PHONY: _export _tool report

# ----- Called by the base -----

# Write a new plan. $(1): plan directory, $(2): extra variables.
walk = rm -rf $(1) && mkdir -p $(1) && : > $(1)/locs && : > $(1)/order && \
	$(MAKE) _resolve $(_args) MK_PLAN=$(1) $(2)
_args = TARGET=$(TARGET) MODE=$(MODE) TOOLCHAIN=$(TOOLCHAIN) CPU=$(CPU) \
	MK_OUT=$(MK_OUT) MK_HOST_OUT=$(MK_HOST_OUT) MK_AS= MK_CWD=$(MK_CWD) MK_PIC=$(MK_PIC)
# The options of the target are not for this machine.
_tool_args = TARGET=$(HOST) MODE=release CC='$(HOSTCC)' CPU= SYSROOT= \
	CPPFLAGS= CFLAGS= CXXFLAGS= LDFLAGS= LDLIBS= \
	MK_OUT=$(MK_HOST_OUT) MK_HOST_OUT=$(MK_HOST_OUT) MK_CWD=$(MK_CWD) MK_PIC= MK_TOOL=1

# Build every product of the plan, in order. The display runs next to it,
# until nobody can write to fd 9 any more: see core/display.mk.
build_plan = mkfifo $(MK_PLAN)/events $(MK_PLAN)/ack || exit 1; \
	$(_display) < $(MK_PLAN)/events 8> $(MK_PLAN)/ack & \
	exec 9> $(MK_PLAN)/events 8< $(MK_PLAN)/ack; ok=1; \
	for l in $$(awk '$$8 != "-" { print $$1 ":" $$8 ":" $$10 ":" $$7 }' $(MK_PLAN)/order); do \
		id=$${l%%:*}; l=$${l\#*:}; unit=$${l%%:*}; l=$${l\#*:}; tool=$${l%%:*}; dir=$${l\#*:}; \
		as=$$id; [ "$$id" != '$(MK_ID)' ] || as=; \
		if [ "$$tool" = 1 ]; then \
			$(MAKE) -C "$$dir" _build $(_tool_args) MK_PLAN=$(MK_PLAN) MK_AS=$$as MK_UNIT=$$unit; \
		else \
			$(MAKE) -C "$$dir" _build $(_args) MK_PLAN=$(MK_PLAN) MK_AS=$$as MK_UNIT=$$unit; \
		fi || { ok=; break; }; \
	done; \
	exec 9>&-; wait; [ -n "$$ok" ]

# The plan for another program, one line per product, deps first:
#   project version target counts files todo origin owner output dir product
# Everything else goes to stderr.
report:
	+@{ $(call walk,$(MK_OUT)/plan.list); } >&2
	@awk -v t=$(TARGET) -v h=$(HOST) 'NR == FNR { from[$$1] = $$3; by[$$1] = $$4; next } \
		{ print $$1, $$2, $$10 == 1 ? h : t, $$3, $$4, $$5, ($$1 in from ? from[$$1] : "base"), \
			($$1 in by ? by[$$1] : "-"), $$6, $$7, $$8 }' $(MK_OUT)/plan.list/locs $(MK_OUT)/plan.list/order

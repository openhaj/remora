# core/api.mk - what every project answers when another one builds it.
#
# The project make is started from is the base. It calls, in the
# directory of each library (and in its own):
#
#   _resolve   find the deps (core/deps.mk), then report this project
#   _build     compile and link it, showing its progress
#
# The reports are the plan, in $(MK_PLAN):
#   order       one line per library, deps before their dependents:
#               name version counts files todo output dir
#               (counts: files per extension, `c:9$(,)S:1`; todo: files
#               to compile, the others are up to date)
#   <name>.mk   flags for the dependents
#   locs        where each dep comes from: name dir origin owner lib url
#
# Variables passed down (never set them by hand):
#   MK_PLAN  plan directory        MK_OUT   output directory
#   MK_AS    name of this dep      MK_CWD   directory of the base
#   MK_PIC   1: build with -fPIC

MK_API := 1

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
	+@if [ -n '$(_prebuilt)' ]; then \
		echo '$(MK_ID) $(VERSION) - 0 0 $(_prebuilt) $(CURDIR)'; \
	else \
		todo=$$($(MAKE) -n _objects MK_COUNT=1 | grep -c '@STEP@'); \
		echo "$(MK_ID) $(VERSION) $(SRC_COUNTS) $(words $(SRC)) $$todo $(or $(firstword $(OUTPUTS)),-) $(CURDIR)"; \
	fi >> $(MK_PLAN)/order

.PHONY: _export report

# ----- Called by the base -----

# Write a new plan. $(1): plan directory, $(2): extra variables.
walk = rm -rf $(1) && mkdir -p $(1) && : > $(1)/locs && : > $(1)/order && \
	$(MAKE) _resolve $(_args) MK_PLAN=$(1) $(2)
_args = TARGET=$(TARGET) MODE=$(MODE) TOOLCHAIN=$(TOOLCHAIN) CPU=$(CPU) \
	MK_OUT=$(MK_OUT) MK_AS= MK_CWD=$(MK_CWD) MK_PIC=$(MK_PIC)

# Build every library of the plan, in order.
build_plan = for l in $$(awk '$$4 > 0 { print $$1 ":" $$7 }' $(MK_PLAN)/order); do \
		id=$${l%%:*}; as=$$id; [ "$$id" != '$(MK_ID)' ] || as=; \
		$(MAKE) -C "$${l\#*:}" _build $(_args) MK_PLAN=$(MK_PLAN) MK_AS=$$as || exit 1; \
	done

# The plan for another program, one line per library, deps first:
#   name version target counts files todo origin owner output dir
# Everything else goes to stderr.
report:
	+@{ $(call walk,$(MK_OUT)/plan.list); } >&2
	@awk -v t=$(TARGET) 'NR == FNR { from[$$1] = $$3; by[$$1] = $$4; next } \
		{ print $$1, $$2, t, $$3, $$4, $$5, ($$1 in from ? from[$$1] : "base"), \
			($$1 in by ? by[$$1] : "-"), $$6, $$7 }' $(MK_OUT)/plan.list/locs $(MK_OUT)/plan.list/order

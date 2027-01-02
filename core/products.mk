# core/products.mk - what the project builds: libraries and programs.
#
# In:  PRODUCTS and <product>_* from config.mk, or TYPE and NAME, which
#      make a single product out of every source file
# Out: PRODUCTS, ACTIVE (the ones built for this target), TOOLS (the ones
#      built for this machine, because the build runs them), and functions
#      that describe one product

SINGLE := $(if $(PRODUCTS),,1)
ifneq ($(SINGLE),)
PRODUCTS		:= $(NAME)
$(NAME)_TYPE	:= $(TYPE)
endif

# ----- Checks -----

_before = $(if $(filter-out $(1),$(firstword $(2))),$(firstword $(2)) $(call _before,$(1),$(wordlist 2,$(words $(2)),$(2))))
_what	= $(if $(SINGLE),TYPE,$(1)_TYPE)

define _check_product
ifeq ($$(or $$(filter exec static shared,$$($(1)_TYPE)),none),none)
$$(call die,$$(call _what,$(1)) must be exec$$(,) static$$(,) shared or "static shared" (got '$$($(1)_TYPE)'))
endif
ifneq ($$(filter-out exec static shared,$$($(1)_TYPE)),)
$$(call die,$$(call _what,$(1)) must be exec$$(,) static$$(,) shared or "static shared" (got '$$($(1)_TYPE)'))
endif
ifneq ($$(and $$(filter exec,$$($(1)_TYPE)),$$(filter static shared,$$($(1)_TYPE))),)
$$(call die,$$(call _what,$(1)): exec cannot be mixed with a library)
endif
ifneq ($$(filter-out $$(call _before,$(1),$$(PRODUCTS)),$$($(1)_USES)),)
$$(call die,$(1)_USES: $$(filter-out $$(call _before,$(1),$$(PRODUCTS)),$$($(1)_USES)) must be in PRODUCTS$$(,) before $(1))
endif
ifneq ($$(filter-out $$(call _before,$(1),$$(PRODUCTS)),$$($(1)_TOOLS)),)
$$(call die,$(1)_TOOLS: $$(filter-out $$(call _before,$(1),$$(PRODUCTS)),$$($(1)_TOOLS)) must be in PRODUCTS$$(,) before $(1))
endif
ifneq ($$(and $$($(1)_ISOLATED),$$($(1)_USES)),)
$$(call die,$(1) is isolated$$(,) $(1)_USES must be empty)
endif
$$(foreach t,$$($(1)_TOOLS),$$(if $$(filter exec,$$($$(t)_TYPE)),,$$(call die,$(1)_TOOLS: $$(t)_TYPE must be exec)))
$$(foreach t,$$($(1)_TOOLS),$$(if $$($$(t)_USES),$$(call die,$$(t) is a tool$$(,) $$(t)_USES must be empty)))
$$(foreach u,$$($(1)_USES),$$(if $$(filter static,$$($$(u)_TYPE)),,$$(call die,$(1) uses $$(u): $$(u)_TYPE must include static)))
endef
$(foreach p,$(PRODUCTS),$(eval $(call _check_product,$(p))))

# Name of the file: lib<name>.a, <name>.
product_name = $(or $(if $(SINGLE),,$($(1)_NAME)),$(1))
_files := $(foreach p,$(PRODUCTS),$(if $(filter exec,$($(p)_TYPE)),,lib)$(call product_name,$(p)))
ifneq ($(words $(_files)),$(words $(sort $(_files))))
$(call die,two products of config.mk make the same file)
endif

# Set if a product is a library.
HAS_LIB := $(strip $(foreach p,$(PRODUCTS),$(filter static shared,$($(p)_TYPE))))

# ----- Products of this target (after core/target.mk) -----

# What a product really makes here. A dep only gives its static
# libraries. Without an OS, there is nothing to load a shared one.
# A program does not run on an OS just because its arch is supported.
product_type = $(strip $(if $(MK_TOOL),exec,$(if $(MK_AS),$(filter static,$($(1)_TYPE)),\
	$(filter static $(if $(OS_HOSTED),shared) \
		$(if $(filter freestanding,$(SUPPORT)),,exec),$($(1)_TYPE)))))

_on_target = $(if $($(1)_TARGETS),$(filter $($(1)_TARGETS),$(TARGET) \
	$(if $(filter freestanding,$(SUPPORT)),$(ARCH)-freestanding)),1)
_available = $(foreach p,$(PRODUCTS),$(if \
	$(call _on_target,$(p)),$(if $(call product_type,$(p)),$(p))))

# ONLY=<product>: nothing else, except what it uses. Without it, the products
# of DEFAULT_PRODUCTS. ONLY=all, or none of them: everything. For the base only.
_only	= $(if $(MK_AS),,$(filter-out all,$(or $(ONLY),$(DEFAULT_PRODUCTS))))
ACTIVE	= $(if $(MK_TOOL),$(MK_UNIT),$(if $(_only),$(filter \
	$(_only) $(foreach p,$(_only),$(call _uses,$(p))),$(_available)),$(_available)))

# <product>_TOOLS: programs of this project that its build runs. They are
# built for this machine, in release mode, with no dependency. When that is
# what is being built anyway, they are ordinary products.
TOOLS = $(if $(MK_TOOL),,$(filter-out $(if $(filter $(MK_HOST_OUT),$(MK_OUT)),$(ACTIVE)),\
	$(filter $(foreach p,$(ACTIVE),$($(p)_TOOLS)),$(PRODUCTS))))
# $(call tool,name): its path, for the rules of project.mk.
tool = $(MK_HOST_OUT)/$(call product_name,$(1))$(if $(filter windows,$(HOST_OS)),.exe)

# ----- Products with their own flags -----
#
# <product>_CPPFLAGS, _CFLAGS and _CXXFLAGS are for one product. Its files
# are then compiled for it alone, in their own directory: another product
# can have the same files. <product>_ISOLATED: it takes no flag, header or
# dependency of the project, as if it came from another one.
_own_vars	= $(1)_CPPFLAGS $(1)_CFLAGS $(1)_CXXFLAGS
has_own		= $(if $(SINGLE),,$(if $(strip $($(1)_ISOLATED) \
	$(foreach v,$(_own_vars),$($(v)) $(call _by,$(v)))),1))

# Every product that $(1) needs, dependents first: the link order.
_reverse		= $(if $(1),$(call _reverse,$(wordlist 2,$(words $(1)),$(1))) $(firstword $(1)))
_uses			= $(foreach u,$($(1)_USES),$(u) $(call _uses,$(u)))
product_uses	= $(call _reverse,$(filter $(call _uses,$(1)),$(PRODUCTS)))

# core/plan.mk - the order in which the plan is built.
#
# A makefile of its own, started by build_plan (core/api.mk), so that one
# make shares the jobs (-j) between all the projects:
#
#   compile.<n>   the files of product <n>, at the same time as the others.
#                 Only waits for the tools of its project: they may write
#                 some of its sources
#   link.<n>      once it is compiled, and after every product before it in
#                 the plan: it may be linked with them. A tool is linked
#                 with nothing, so it waits for nobody
#
# In: MK_PLAN, MK_BASE (name of the base), and in the environment MK_ARGS
#     and MK_TOOL_ARGS, the variables of every project and of the tools

MAKEFLAGS += --no-print-directory

# n:project:product:tool:todo:dir, for each product.
_plan := $(shell awk '$$8 != "-" { print NR ":" $$1 ":" $$8 ":" $$10 ":" $$5 ":" $$7 }' $(MK_PLAN)/order)
_get = $(word $(1),$(subst :, ,$(2)))

.PHONY: all
all: $(foreach p,$(_plan),link.$(call _get,1,$(p)))

# The products before $(1) that it waits for, and the tools of its project.
_previous	= $(if $(filter 1,$(call _get,4,$(1))),,$(call _until,$(1),$(_plan)))
_until		= $(if $(filter-out $(1),$(firstword $(2))),$(firstword $(2)) \
	$(call _until,$(1),$(wordlist 2,$(words $(2)),$(2))))
_tools		= $(foreach t,$(call _until,$(1),$(_plan)),$(if \
	$(and $(filter 1,$(call _get,4,$(t))),$(filter $(call _get,2,$(1)),$(call _get,2,$(t)))),$(t)))

# $(1): entry of _plan, $(2): goal
_make = $(MAKE) -C $(call _get,6,$(1)) $(2) \
	$(if $(filter 1,$(call _get,4,$(1))),$(MK_TOOL_ARGS),$(MK_ARGS)) MK_PLAN=$(MK_PLAN) \
	MK_AS=$(filter-out $(MK_BASE),$(call _get,2,$(1))) \
	MK_UNIT=$(call _get,3,$(1)) MK_LINE=$(call _get,1,$(1))

define _rules
.PHONY: compile.$(2) link.$(2)
link.$(2): compile.$(2) $(foreach q,$(call _previous,$(1)),link.$(call _get,1,$(q)))
	+@$$(call _make,$(1),_build)
compile.$(2): $(foreach t,$(call _tools,$(1)),link.$(call _get,1,$(t)))
	$(if $(filter 0,$(call _get,5,$(1))),@:,+@$$(call _make,$(1),_objects))
endef
$(foreach p,$(_plan),$(eval $(call _rules,$(p),$(call _get,1,$(p)))))

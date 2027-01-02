# core/build.mk - compile and link one project (the base or a dep).
#
# In:  SRC, the products, the flags, and the plan (see core/deps.mk)
# Out: OUTPUTS (EXEC and LIBS) in $(MK_OUT), objects in $(MK_OUT)/obj/<name>/,
#      or obj/<name>.<product>/ for a product with its own flags

.DELETE_ON_ERROR:

OBJDIR	:= $(MK_OUT)/obj/$(MK_ID)
objdir	= $(if $(call has_own,$(1)),$(MK_OUT)/obj/$(MK_ID).$(1),$(OBJDIR))
# $(call objects,product,files)
objects	= $(addprefix $(call objdir,$(1))/,$(addsuffix .o,$(2)))
OBJS	:= $(sort $(foreach p,$(ACTIVE),$(call objects,$(p),$(call product_src,$(p)))))
OWN		:= $(strip $(foreach p,$(ACTIVE),$(if $(call has_own,$(p)),$(p))))

# Path of each kind of file of a product; empty if it is not made here.
_has_type	= $(and $(filter $(1),$(ACTIVE)),$(filter $(2),$(call product_type,$(1))),$(call product_src,$(1)))
_static		= $(if $(call _has_type,$(1),static),$(MK_OUT)/lib$(call product_name,$(1)).a)
_shared		= $(if $(call _has_type,$(1),shared),$(MK_OUT)/lib$(call product_name,$(1)).$(OS_SO))
_exec		= $(if $(call _has_type,$(1),exec),$(MK_OUT)/$(call product_name,$(1))$(OS_EXE))

# Dependents first, as the linker wants them.
STATIC_LIB	:= $(strip $(foreach p,$(call _reverse,$(PRODUCTS)),$(call _static,$(p))))
SHARED_LIB	:= $(strip $(foreach p,$(PRODUCTS),$(call _shared,$(p))))
EXEC		:= $(strip $(foreach p,$(PRODUCTS),$(call _exec,$(p))))
LIBS		:= $(strip $(foreach p,$(PRODUCTS),$(call _static,$(p)) $(call _shared,$(p))))
OUTPUTS		:= $(strip $(LIBS) $(EXEC))

# Files of one product, and the name that is shown for it: libfoo.a, or
# libfoo.{a,so} for both.
unit_outputs	= $(strip $(call _static,$(1)) $(call _shared,$(1)) $(call _exec,$(1)))
_label			= $(if $(word 2,$(1)),$(basename $(firstword $(1))).{a$(,)$(OS_SO)},$(1))
unit_label		= $(or $(call _label,$(notdir $(call unit_outputs,$(1)))),$(MK_ID))

LINKER = $(if $(NEEDS_CXX),$(CXX),$(CC))

# What a product is linked with. A program takes the static libraries of
# the project, so it runs alone; a shared library takes the shared ones,
# so their code is not there twice.
_link_shared	= $(and $(call _shared,$(1)),$(call _shared,$(2)))
_own_libs		= $(foreach u,$(call product_uses,$(1)),$(or $(call _link_shared,$(1),$(u)),$(call _static,$(u))))
_own_flags		= $(foreach u,$(call product_uses,$(1)),$(if $(call _link_shared,$(1),$(u)),\
	-L$(MK_OUT) -l$(call product_name,$(u)),$(call _static,$(u))))
_ldflags		= $(foreach _of,$(1),$(ALL_LDFLAGS) $(call _own,LDFLAGS))
_ldlibs			= $(foreach _of,$(1),$(call _own_flags,$(1)) $(call _own,LDLIBS) $(ALL_LDLIBS))
_dep_libs		= $(if $($(1)_ISOLATED),,$(DEP_LIBS))

# ----- Rebuild when flags or the file list change -----

# $(call _stamp,file,content): rewrite the file only if it differs.
_same	= $(shell [ "$$(cat $(1) 2>/dev/null)" = '$(subst ','\'',$(2))' ] && echo 1)
_stamp	= $(if $(_same),,$(file >$(1),$(2)))

# The color of the messages does not change the object.
ifneq ($(filter _objects _build,$(MAKECMDGOALS)),)
$(shell mkdir -p $(OBJDIR) $(foreach p,$(OWN),$(call objdir,$(p))))
_compile_stamp = $(foreach l,$(SRC_LANGS),$(call _stamp,$(1)/.compile.$(l),$(filter-out \
	$(or $(DIAG),-),$(LANG_$(l)_CMD))))
$(call _compile_stamp,$(OBJDIR))
$(foreach _of,$(OWN),$(call _compile_stamp,$(call objdir,$(_of))))
$(foreach p,$(ACTIVE),$(call _stamp,$(OBJDIR)/.link.$(p),$(strip $(LINKER) $(AR) \
	$(call _ldflags,$(p)) $(call _ldlibs,$(p)) $(call product_src,$(p)))))
-include $(OBJS:.o=.d)
endif

# ----- Compile: one rule per language and directory of objects -----

define _lang_rule
$(2)/%.$(1).o: $$(SRC_DIR)/%.$(1) $(2)/.compile.$(1)
	$$(call step,$$(LANG_$(1)_LABEL),$$(LANG_$(1)_COLOR),$$(LANG_$(1)_CMD))
endef
$(foreach l,$(SRC_LANGS),$(foreach d,$(OBJDIR) $(foreach p,$(OWN),$(call objdir,$(p))),\
	$(eval $(call _lang_rule,$(l),$(d)))))
$(foreach p,$(OWN),$(eval $(call objdir,$(p))/%.o: _of := $(p)))

# ----- Link: the rules of one product -----

define _product_rules
_objs_$(1) := $$(call objects,$(1),$$(call product_src,$(1)))

ifneq ($$(call _static,$(1)),)
$$(call _static,$(1)): $$(_objs_$(1)) $$(OBJDIR)/.link.$(1)
	@rm -f $$@
	$$(call link,AR,$$(AR) rcs $$@ $$(_objs_$(1)))
endif
ifneq ($$(call _shared,$(1)),)
$$(call _shared,$(1)): $$(_objs_$(1)) $$(OBJDIR)/.link.$(1) $$(call _own_libs,$(1)) $$(call _dep_libs,$(1))
	$$(call link,LD,$$(LINKER) -shared $$(call _ldflags,$(1)) $$(_objs_$(1)) $$(call _ldlibs,$(1)) -o $$@)
endif
ifneq ($$(call _exec,$(1)),)
$$(call _exec,$(1)): $$(_objs_$(1)) $$(OBJDIR)/.link.$(1) $$(call _own_libs,$(1)) $$(call _dep_libs,$(1))
	$$(call link,LD,$$(LINKER) $$(call _ldflags,$(1)) $$(_objs_$(1)) $$(call _ldlibs,$(1)) -o $$@)
endif
endef
$(foreach p,$(ACTIVE),$(eval $(call _product_rules,$(p))))

# ----- Entry points, called by the base (core/plan.mk) -----

.PHONY: _objects _build

# MK_UNIT: the product to build. First its objects, then the result.
_objects: $(call objects,$(MK_UNIT),$(call unit_src,$(MK_UNIT)))

_build: $(call unit_outputs,$(MK_UNIT))
	$(call unit_end)

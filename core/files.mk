# core/files.mk - languages and source files.
#
# Each file of lang/ teaches the build one file extension. To add a
# language, add mk/lang/<ext>.mk to the project, with:
#
#   LANG_<ext>_LABEL   word shown in front of the file
#   LANG_<ext>_COLOR   its color (core/color.mk)
#   LANG_<ext>_CMD     command that compiles $< into $@ (use `=`). It should
#                      write the headers it read to $(@:.o=.d), as -MD does
#   LANG_<ext>_CXX     1 if the program must be linked by $(CXX)
#
# Rules, counters and colors all follow from it.
#
# Out: LANGS, SRC (relative to SRC_DIR), SRCS, product_src

_langs	:= $(sort $(basename $(notdir $(call addon_all,lang))))
include $(foreach l,$(_langs),$(call addon,lang/$(l)))
# C and C++ first, in the order of the columns.
LANGS	:= $(filter c,$(_langs)) $(filter cpp,$(_langs)) $(filter-out c cpp,$(_langs))

include sources.mk

# ----- Files for this target -----
#
# Each category gives its common files, then the variants that match the
# target, or its generic files if there are none (see sources.mk). Each
# file is then put in the directory of its category, <GROUP>_DIR.
# SRC and SRC_<arch|os|target>, without a category, work too.

_kinds		:= $(ARCH) $(OS) $(TARGET)
_variants	= $(strip $(foreach k,$(_kinds),$(SRC_$(1)_$(k))))
# $(call _in_dir,group,files). Only a <GROUP>_DIR written in a makefile
# counts, not one that happens to be in the environment.
_group_dir	= $(if $(filter file,$(origin $(1)_DIR)),$(patsubst %/,%,$($(1)_DIR)))
_in_dir		= $(addprefix $(addsuffix /,$(call _group_dir,$(1))),$(2))
group_files	= $(strip $(call _in_dir,$(1),\
	$(SRC_$(1)) $(or $(call _variants,$(1)),$(SRC_$(1)_generic))))

# <NAME>_DIR also exists for the project and for each dep (core/deps.mk).
_reserved := $(filter SRC INC BUILD RELEASE DEPS PROJECT \
	$(if $(DEPS),$(shell echo '$(foreach d,$(DEPS),$(firstword $(subst >=, ,$(d))))' \
		| tr 'a-z.-' 'A-Z__')),$(SRC_GROUPS))
ifneq ($(_reserved),)
$(call die,$(PROJECT_NAME): rename these groups of sources.mk$(,) $(addsuffix _DIR,$(_reserved)) is already used)
endif

# ----- Products -----
#
# With PRODUCTS, only the categories of the products of this target are
# built. A category can be in several products: it is compiled once, except
# for the products with their own flags.

group_users = $(strip $(foreach p,$(PRODUCTS),$(if $(filter $(1),$($(p)_GROUPS)),$(p))))

ifeq ($(SINGLE),)
$(foreach p,$(PRODUCTS),$(if $($(p)_GROUPS),,$(call die,$(p)_GROUPS is empty: give its groups of sources.mk)))
$(foreach p,$(PRODUCTS),$(foreach g,$(filter-out $(SRC_GROUPS),$($(p)_GROUPS)),\
	$(call die,$(p)_GROUPS: $(g) is not in SRC_GROUPS (sources.mk))))
$(foreach g,$(SRC_GROUPS),$(if $(call group_users,$(g)),,$(call die,group $(g) of sources.mk is in no product: add it to a <product>_GROUPS)))
$(foreach p,$(ACTIVE),$(foreach u,$(filter-out $(ACTIVE),$($(p)_USES)),\
	$(call die,$(p) uses $(u)$(,) which is not built for $(TARGET): see $(u)_TARGETS)))
$(foreach p,$(filter-out $(PRODUCTS),$(_only)),$(call die,$(if $(ONLY),ONLY,DEFAULT_PRODUCTS): no product $(p)$(,) there are $(PRODUCTS)))
$(if $(strip $(SRC)),$(call die,with PRODUCTS$(,) put the files of SRC in a group))
endif

ACTIVE_GROUPS := $(if $(SINGLE),$(SRC_GROUPS),$(filter $(foreach p,$(ACTIVE),$($(p)_GROUPS)),$(SRC_GROUPS)))

SRC := $(strip $(SRC) $(foreach k,$(_kinds),$(SRC_$(k))) \
	$(foreach g,$(ACTIVE_GROUPS),$(call group_files,$(g))))

# Files of one product.
product_src = $(if $(SINGLE),$(SRC),$(foreach g,$($(1)_GROUPS),$(call group_files,$(g))))
SRCS := $(addprefix $(SRC_DIR)/,$(SRC))

_missing := $(filter-out $(wildcard $(SRCS)),$(SRCS))
ifneq ($(_missing),)
$(call die,$(PROJECT_NAME): listed in sources.mk but not found: $(_missing))
endif
_unknown := $(filter-out $(addprefix %.,$(LANGS)),$(SRC))
ifneq ($(_unknown),)
$(call die,$(PROJECT_NAME): no lang/ file for: $(_unknown))
endif
ifneq ($(words $(SRC)),$(words $(sort $(SRC))))
$(call die,$(PROJECT_NAME): listed twice in sources.mk: \
$(strip $(foreach f,$(sort $(SRC)),$(if $(word 2,$(filter $(f),$(SRC))),$(f)))))
endif

# ----- Files left out -----

# Every file listed, whatever the target.
_listed		= $(SRC) $(foreach g,$(SRC_GROUPS),$(call _in_dir,$(g),$(foreach v,\
	$(filter SRC_$(g) SRC_$(g)_%,$(.VARIABLES)),$($(v)))))
OTHER_SRC	= $(sort $(filter-out $(SRC),$(_listed)))

# Files of SRC_DIR that no category lists: most often, forgotten ones.
UNLISTED_SRC = $(filter-out $(_listed),$(patsubst $(SRC_DIR)/%,%,$(sort \
	$(shell find $(SRC_DIR) -type f \( $(foreach l,$(LANGS),-name "*.$(l)" -o) -name "" \) 2>/dev/null))))

# ----- Counts -----

# Extensions really used, and how many files of each: c:9$(,)S:1
SRC_LANGS	:= $(strip $(foreach l,$(LANGS),$(if $(filter %.$(l),$(SRC)),$(l))))
_empty		:=
_space		:= $(_empty) $(_empty)
_counts		= $(or $(subst $(_space),$(,),$(strip $(foreach l,$(SRC_LANGS),\
	$(if $(filter %.$(l),$(1)),$(l):$(words $(filter %.$(l),$(1))))))),-)
SRC_COUNTS	:= $(call _counts,$(SRC))

# ----- Units -----
#
# The products are built one by one: each is a unit of the plan, with its
# own line. A file that several products share belongs to the first one.

UNITS		= $(foreach p,$(ACTIVE),$(if $(call product_src,$(p)),$(p)))
unit_src	= $(filter-out $(if $(call has_own,$(1)),,$(foreach q,$(call _before,$(1),$(ACTIVE)),\
	$(if $(call has_own,$(q)),,$(call product_src,$(q))))),$(call product_src,$(1)))

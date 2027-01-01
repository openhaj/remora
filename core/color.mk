# core/color.mk - colors, by role.
#
#   COLOR=auto     colors on a terminal only (default)
#   COLOR=always   always
#   COLOR=never    never (same as setting NO_COLOR)

COLOR	?= auto

ifeq ($(COLOR),always)
_color	:= 1
else ifeq ($(COLOR),auto)
_color	:= $(if $(NO_COLOR)$(filter dumb,$(TERM)),,$(MAKE_TERMOUT))
else
_color	:=
endif

ifneq ($(_color),)
_esc	:= $(shell printf '\033')
C_RESET	:= $(_esc)[0m
C_TITLE	:= $(_esc)[1m
C_DIM	:= $(_esc)[2m
C_NAME	:= $(_esc)[36m
C_CC	:= $(_esc)[34m
C_AS	:= $(_esc)[35m
C_CXX	:= $(_esc)[94m
C_LINK	:= $(_esc)[33m
C_BAR	:= $(_esc)[32m
C_OK	:= $(_esc)[1;32m
C_WARN	:= $(_esc)[1;33m
C_ERR	:= $(_esc)[1;31m
endif

# The two lines at the bottom are redrawn in place on a terminal only.
# UNWIND=1 or SHOW_FLAGS=1: one line per file instead.
LIVE	:= $(if $(filter 1,$(UNWIND) $(SHOW_FLAGS))$(filter dumb,$(TERM)),,$(if $(MAKE_TERMOUT),1))

# $(call section,title)
section	= printf '\n%s\n' '$(C_TITLE)$(1)$(C_RESET)'
# $(call die,make error text)
die		= $(error $(C_ERR)$(1)$(C_RESET))

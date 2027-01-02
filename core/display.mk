# core/display.mk - everything that is printed.
#
# During the build, one process draws: core/display.sh. The jobs send it
# one line each, on fd 9, and never wait for it. On a terminal, it redraws
# in place one line per product, and the total. Elsewhere (file, CI): one
# line per file.

# ----- Started by the base, in build_plan -----

_display = C_RESET='$(C_RESET)' C_TITLE='$(C_TITLE)' C_DIM='$(C_DIM)' \
	C_NAME='$(C_NAME)' C_BAR='$(C_BAR)' C_ERR='$(C_ERR)' \
	sh $(REMORA)/core/display.sh $(MK_PLAN) '$(LIVE)'

# ----- Events, sent by the jobs (the list is in core/display.sh) -----

# $(call _send,event,text), for the product being built.
_send = printf '%s\n' '$(1) $(MK_LINE) $(2)' >&9

# After a failure, do nothing more in the other projects, unless -k.
_go_on = $(if $(findstring k,$(firstword -$(MAKEFLAGS))),,[ ! -e $(MK_PLAN)/failed ] || exit 0;)

# Run $(1). What it says goes to a file, if it says something. On failure,
# wait until it is printed: make prints its own error after. $(2): label.
define _run
if out=$$( { $(1); } 2>&1 9>&- 8<&- ); then ok=1; else ok=; fi; \
	log=$(MK_PLAN)/out.$$$$; \
	if [ -z "$$ok" ]; then \
		: > $(MK_PLAN)/failed; printf '%s\n' "$$out" > $$log; \
		echo "fail $(MK_LINE) $$log "'$(2)' >&9; read -r _ <&8; exit 1; \
	fi; \
	if [ -n "$$out" ]; then printf '%s\n' "$$out" > $$log; echo "out $(MK_LINE) $$log" >&9; fi
endef

_show = $(if $(filter 1,$(SHOW_FLAGS)),printf '%s\n' '$(C_DIM)$(subst ','\'',$(1))$(C_RESET)';)

# ----- Steps, used by core/build.mk -----

ifeq ($(MK_COUNT),1)
step		= @: @STEP@
else
# $(call step,CC,color,command): compile $< into $@ and count it.
define step
@$(_go_on) mkdir -p $(@D); $(call _show,$(3)) $(call _run,$(3),$<); \
	$(call _send,step,$(2)$(1)$(C_RESET) $<)
endef
endif

# Once the product is done.
unit_end	= @$(call _send,end)

# $(call link,AR,command): create $@. Other files may be compiling.
define link
@$(_go_on) $(call _send,link,$(C_LINK)$(1)$(C_RESET) $(@F)); $(call _show,$(2)) \
	$(call _run,$(2),$(1) $(@F))
endef

# ----- Header and summary, printed by the base -----

define show_header
printf '%s\n' '$(C_TITLE)$(PROJECT_NAME)$(C_RESET) $(VERSION)  $(C_NAME)$(TARGET)$(C_RESET)  $(MODE)  $(notdir $(CC)) $(C_DIM)($(if $(CROSS),cross from $(HOST),host)$(if $(CPU),$(,) $(CPU)))$(C_RESET)'
endef

# One column per extension found in the tree.
define show_plan
awk ' \
	BEGIN { $(foreach l,$(LANGS),color["$(l)"] = "$(LANG_$(l)_COLOR)";) } \
	{ name[NR] = $$9; repo[NR] = $$1; unit[NR] = $$8; ver[NR] = $$2; files[NR] = $$4; todo[NR] = $$5; out[NR] = $$6; \
	  F += $$4; T += $$5; \
	  if (length($$9) > w) w = length($$9); if (length($$1) > r) r = length($$1); if (length($$2) > v) v = length($$2); \
	  n = split($$3 == "-" ? "" : $$3, part, ","); \
	  for (i = 1; i <= n; i++) { \
		split(part[i], p, ":"); \
		if (!(p[1] in sum)) ext[++E] = p[1]; \
		sum[p[1]] += p[2]; count[NR, p[1]] = p[2] } } \
	function line(c, i, n, in_, ver, f, t, note,   e, k) { \
		printf "  %s%-" w "s%s  %-" v "s  %4d file%s", c, n, "$(C_RESET)", ver, f, f == 1 ? " " : "s"; \
		printf "  %-" (r + 3) "s", in_ == "" ? "" : "in " in_; \
		for (e = 1; e <= E; e++) { \
			k = i ? count[i, ext[e]] + 0 : sum[ext[e]]; \
			printf "  %s%4s .%s%s", k ? color[ext[e]] : "$(C_DIM)", k ? k : "-", ext[e], "$(C_RESET)" } \
		if (note != "") printf "  %s\n", note; \
		else if (!t) printf "  $(C_DIM)up to date$(C_RESET)\n"; \
		else if (t == f) printf "  %4d to build\n", t; \
		else printf "  %4d to build  $(C_DIM)(%d cached)$(C_RESET)\n", t, f - t } \
	END { \
		if (w < 5) w = 5; \
		for (i = 1; i <= NR; i++) \
			line("$(C_NAME)", i, name[i], repo[i], ver[i], files[i], todo[i], \
				files[i] || unit[i] != "-" ? "" : out[i] == "-" ? "headers only" : "prebuilt"); \
		line("$(C_TITLE)", 0, "total", "", "", F, T, "") }' $(MK_PLAN)/order
endef

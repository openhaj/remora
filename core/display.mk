# core/display.mk - everything the build prints.
#
# On a terminal, two lines are redrawn in place: the library being
# built and the total. Elsewhere (file, CI): one line per file.

# ----- Numbers of this library, read from the plan -----

# width of the names, then for this library: files to compile, files to
# compile before it, in total; files up to date here, in total
ifneq ($(filter _build,$(MAKECMDGOALS)),)
_nums := $(shell awk -v n='$(MK_ID)' ' \
	length($$1) > w { w = length($$1) } \
	$$1 == n { base = total; todo = $$5; old = $$4 - $$5 } \
	{ total += $$5; olds += $$4 - $$5 } \
	END { print (w < 5 ? 5 : w), todo + 0, base + 0, total + 0, old + 0, olds + 0 }' \
	$(MK_PLAN)/order)
endif

_done	:= $(MK_PLAN)/done.$(MK_ID)
_failed	:= $(MK_PLAN)/failed

# ----- Shell helpers -----
#
# row <name> <color> <done> <total> <cached> <text>   one line, no newline
# draw <done> <text>                         the two live lines
# lock, unlock                               one job at a time may count
#                                            and print (mkdir is atomic)
#
# Files that are up to date are not part of the progress: they are shown
# apart, in parentheses, and only if there are any.
define _sh
set -- $(_nums); w=$$1; todo=$$2; base=$$3; all=$$4; old=$$5; olds=$$6; \
	row() { \
		printf '  %s%-'$$w's%s  ' "$$2" "$$1" '$(C_RESET)'; \
		if [ $$4 -gt 0 ]; then \
			f=$$(($$3 * 20 / $$4)); \
			printf "[%s%.$${f}s%s%.$$((20 - f))s] %3d%%  %$${#all}d/%-$${#all}d" \
				'$(C_BAR)' '####################' '$(C_RESET)' \
				'--------------------' $$(($$3 * 100 / $$4)) $$3 $$4; \
		else printf '%s%-'$$((30 + 2 * $${#all}))'s%s' '$(C_DIM)' 'up to date' '$(C_RESET)'; fi; \
		if [ $$olds -gt 0 ]; then \
			c=; [ $$5 = 0 ] || c="($$5 cached)"; \
			printf '  %s%-'$$(($${#olds} + 9))'s%s' '$(C_DIM)' "$$c" '$(C_RESET)'; \
		fi; \
		printf '  %s' "$$6"; \
	}; \
	draw() { \
		a=$$(row '$(MK_ID)' '$(C_NAME)' $$1 $$todo $$old "$$2"); \
		b=$$(row total '$(C_TITLE)' $$((base + $$1)) $$all $$olds ''); \
		printf '\033[?7l%s\n%s\033[?7h' "$$a" "$$b"; \
	}; \
	count() { set -- $(_done)/*; [ -e "$$1" ] && n=$$# || n=0; }; \
	lock() { while ! mkdir $(MK_PLAN)/lock 2>/dev/null; do [ -d $(MK_PLAN) ] || exit 1; done; }; \
	unlock() { rmdir $(MK_PLAN)/lock; }
endef

# Move back over the two live lines and erase them.
_erase = printf '\r\033[A\033[J'

# Run $(1), then take the lock. On failure, print what the command said
# and stop; once a job has failed, the others finish silently.
# $(2): label.
define _run
if out=$$( { $(1); } 2>&1 ); then ok=1; else ok=0; fi; \
	lock; \
	if [ $$ok = 0 ]; then \
		if [ ! -e $(_failed) ]; then : > $(_failed); $(if $(LIVE),$(_erase);) fi; \
		printf '%s\n' "$$out" '  $(C_ERR)FAILED$(C_RESET)  $(C_NAME)$(MK_ID)$(C_RESET)  $(2)'; \
		unlock; exit 1; \
	fi; \
	[ ! -e $(_failed) ] || { unlock; exit 0; }
endef

_show = $(if $(filter 1,$(SHOW_FLAGS)),printf '%s\n' '$(C_DIM)$(subst ','\'',$(1))$(C_RESET)';)

# ----- Steps, used by core/build.mk -----

# $(call step,CC,color,command): compile $< into $@ and count it.
ifeq ($(MK_COUNT),1)
step		= @: @STEP@
lib_start	=
else
define step
@mkdir -p $(@D); $(call _show,$(3)) $(_sh); \
	$(call _run,$(3),$<); \
	count; n=$$((n + 1)); : > $(_done)/$$n; \
	$(if $(LIVE),$(_erase); [ -z "$$out" ] || printf '%s\n' "$$out"; \
		draw $$n '$(2)$(1)$(C_RESET) $<',\
	[ -z "$$out" ] || printf '%s\n' "$$out"; \
		printf "  [%$${#all}d/%d] %3d%%  %s%-$${w}s%s  %s%s%s %s\n" $$((base + n)) $$all \
			$$(((base + n) * 100 / all)) '$(C_NAME)' '$(MK_ID)' '$(C_RESET)' '$(2)' '$(1)' '$(C_RESET)' '$<'); \
	unlock
endef

# Before the first file of a library.
lib_start	= @mkdir -p $(_done); $(_sh); $(if $(LIVE),printf '\r\033[J'; draw 0 '',:)
endif

# $(call link,AR,command): create $@. Other files may be compiling.
define link
@: > $(_done).linked; $(call _show,$(2)) $(_sh); \
	$(if $(LIVE),lock; [ -e $(_failed) ] || { count; $(_erase); draw $$n '$(C_LINK)$(1)$(C_RESET) $(@F)'; }; unlock;) \
	$(call _run,$(2),$(1) $(@F)); \
	$(if $(LIVE),[ -z "$$out" ] || { count; $(_erase); printf '%s\n' "$$out"; draw $$n ''; },\
	[ -z "$$out" ] || printf '%s\n' "$$out"); \
	unlock
endef

# After the last one: the line of the library stays on screen.
define lib_end
@$(_sh); count; \
	text='$(C_OK)$(notdir $(OUTPUTS))$(C_RESET)'; \
	if [ $$todo = 0 ] && [ -e $(_done).linked ]; then text="$$text $(C_DIM)(linked again)$(C_RESET)"; fi; \
	$(if $(LIVE),$(_erase); draw $$n "$$text",row '$(MK_ID)' '$(C_NAME)' $$n $$todo $$old "$$text"; echo)
endef

# ----- Header and summary, printed by the base -----

define show_header
printf '%s\n' '$(C_TITLE)$(PROJECT_NAME)$(C_RESET) $(VERSION)  $(C_NAME)$(TARGET)$(C_RESET)  $(MODE)  $(notdir $(CC)) $(C_DIM)($(if $(CROSS),cross from $(HOST),host)$(if $(CPU),$(,) $(CPU)))$(C_RESET)'
endef

# One column per extension found in the tree.
define show_plan
awk ' \
	BEGIN { $(foreach l,$(LANGS),color["$(l)"] = "$(LANG_$(l)_COLOR)";) } \
	{ name[NR] = $$1; ver[NR] = $$2; files[NR] = $$4; todo[NR] = $$5; out[NR] = $$6; \
	  F += $$4; T += $$5; \
	  if (length($$1) > w) w = length($$1); if (length($$2) > v) v = length($$2); \
	  n = split($$3 == "-" ? "" : $$3, part, ","); \
	  for (i = 1; i <= n; i++) { \
		split(part[i], p, ":"); \
		if (!(p[1] in sum)) ext[++E] = p[1]; \
		sum[p[1]] += p[2]; count[NR, p[1]] = p[2] } } \
	function line(c, i, n, ver, f, t, note,   e, k) { \
		printf "  %s%-" w "s%s  %-" v "s  %4d file%s", c, n, "$(C_RESET)", ver, f, f == 1 ? " " : "s"; \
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
			line("$(C_NAME)", i, name[i], ver[i], files[i], todo[i], \
				files[i] ? "" : out[i] == "-" ? "headers only" : "prebuilt"); \
		line("$(C_TITLE)", 0, "total", "", F, T, "") }' $(MK_PLAN)/order
endef

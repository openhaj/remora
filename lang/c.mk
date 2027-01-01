# lang/c.mk - C.

LANG_c_LABEL	:= CC
LANG_c_COLOR	:= $(C_CC)
LANG_c_CMD		= $(CC) $(ALL_CPPFLAGS) $(ALL_CFLAGS) $(DIAG) -MD -MP -c $< -o $@

# lang/S.mk - assembly, through the C preprocessor.

LANG_S_LABEL	:= AS
LANG_S_COLOR	:= $(C_AS)
LANG_S_CMD		= $(CC) $(ALL_CPPFLAGS) $(ALL_CFLAGS) $(DIAG) -MD -MP -c $< -o $@

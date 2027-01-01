# lang/cpp.mk - C++. Flags: CXXSTD and PROJECT_CXXFLAGS in config.mk.

LANG_cpp_LABEL	:= CXX
LANG_cpp_COLOR	:= $(C_CXX)
LANG_cpp_CMD	= $(CXX) $(ALL_CPPFLAGS) $(ALL_CXXFLAGS) $(DIAG) -MD -MP -c $< -o $@
# A program with C++ in it, or in one of its deps, is linked by $(CXX).
LANG_cpp_CXX	:= 1

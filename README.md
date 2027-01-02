# remora

Build engine for C, C++ and assembly projects, in plain GNU make. A remora
is the fish that travels attached to a shark: this repository is a submodule
of each project, so they all share one engine.

Needs GNU make 4.0+, a POSIX shell with awk, clang (or gcc), and git.

- [Add it to a project](#add-it-to-a-project), [update it](#update-it)
- [Commands](#commands), [options](#options), [output](#output)
- [`config.mk`](#configmk), [`sources.mk`](#sourcesmk), [`project.mk`](#projectmk)
- [Several libraries or programs](#several-libraries-or-programs), [tools](#tools)
- [Targets](#targets), [add a target](#add-a-target), [languages](#languages)
- [Dependencies](#dependencies), [release](#release), [license headers](#license-headers)
- [Inside remora](#inside-remora), [license](#license)

## Add it to a project

The easy way is to start from
[Blahaj-C-Template](https://github.com/openhaj/Blahaj-C-Template). To add it
to an existing project:

```sh
git submodule add https://github.com/openhaj/remora.git remora
```

Then copy `Makefile`, `config.mk` and `sources.mk` from the template, fill
the last two, and run `make init` to enable the git hooks.

| In the project | Role | |
| --- | --- | --- |
| `Makefile` | Pulls remora if it is missing, includes `remora/remora.mk` | never changes |
| `config.mk` | What to build | needed |
| `sources.mk` | Source files | needed |
| `project.mk` | Rules that only this project has | optional |
| `mk/arch/`, `mk/os/`, `mk/lang/` | Archs, OSes and languages that remora lacks | optional |

remora only writes in the build and release directories. Everything else
belongs to the project.

## Update it

```sh
git submodule update --remote remora
git add remora && git commit -m "build: update remora"
```

Each project pins its own version. If two of them cannot work together, the
build says so.

To work on remora itself, make every project use one copy of it, without
any commit: `export REMORA=/absolute/path/to/remora`.

## Commands

| Command | Description |
| --- | --- |
| `make` / `make debug` / `make asan` | Build (release / `-O0 -g3` / ASan + UBSan) |
| `make all-targets` | Build for every target of `TARGETS` |
| `make run ARGS="..."` | Build and run a program (`RUN=<name>` if there are several) |
| `make dist` | Build and copy to `release/`, as `<name>-<version>-<target>` |
| `make package` | Build every file of a [release](#release) |
| `make install PREFIX=... DESTDIR=...` | Install; also `uninstall` |
| `make clean` / `fclean` / `re` | Remove the build / the release too / rebuild |
| `make targets` / `sources` / `deps` | List the targets / the files of a target / the dependencies |
| `make deps-init` | Pull the missing dependencies, without building |
| `make report` | Dependencies and file counts, for programs |
| `make print-<VARIABLE>` | Value of a variable, for scripts |
| `make compdb` / `tidy` / `format` | `compile_commands.json` (bear) / clang-tidy / clang-format |
| `make init` | Enable the git hooks |
| `make headers-add` / `headers-check` | [License headers](#license-headers) |

Add `-j` to compile in parallel.

## Options

| Option | Description |
| --- | --- |
| `TARGET=<arch>-<os>` | Target, or `host`. See [targets](#targets) |
| `MODE=` | `release`, `debug` or `asan` |
| `TOOLCHAIN=` | `clang` (default if installed) or `gcc` |
| `HOSTCC=` | Compiler of this machine, for the [tools](#tools) |
| `CC=` `CXX=` `AR=` `CPU=` `SYSROOT=` | Force a tool, a CPU, the headers of a hosted cross target |
| `CPPFLAGS=` `CFLAGS=` `CXXFLAGS=` `LDFLAGS=` `LDLIBS=` | Added last |
| `<NAME>_DIR=` `<NAME>_LIB=` | Use this copy of a [dependency](#dependencies) |
| `OFFLINE=1` | Never pull |
| `ONLY=<product>` | Build one of the [products](#several-libraries-or-programs), with what it uses, or `all` |
| `WERROR=1` | Warnings are errors |
| `SHOW_FLAGS=1` `UNWIND=1` `COLOR=` | Print the commands / one line per file / `auto`, `always`, `never` |

## Output

Files go to `build/<target>/<mode>/`, dependencies included. Each line is
something to build, and the project it comes from. Only the files that need
compiling count in the progress, the others are shown apart. With `-j`, every
project is compiled at the same time; only the links wait for each other.

```text
  libhajc.a    up to date                        (34 cached)  in hajlibc
  dancingbits  [####################] 100%  1/1               in fisheye
```

## `config.mk`

| Variable | Description |
| --- | --- |
| `PROJECT_NAME` `VERSION` `LICENSE_SPDX` | The name is the one other projects put in `DEPS` |
| `STD` `CXXSTD` | C and C++ standards |
| `TYPE` | `exec`, `static`, `shared` or `static shared`. A dependency must have `static` |
| `NAME` | Name of the result: `<NAME>`, `lib<NAME>.a`, `lib<NAME>.so` |
| `PRODUCTS` | Instead of `TYPE` and `NAME`: [several results](#several-libraries-or-programs) |
| `TARGETS` | Supported [targets](#targets), `%` is a wildcard |
| `TARGETS_UNTESTED` | Accepted with a warning, left out of `all-targets` and `package` |
| `DEFAULT_TARGET` | Target of a plain `make`. Empty: the host |
| `DEPS` `DEPS_DIR` | [Dependencies](#dependencies), and where their submodules are |
| `PROJECT_CPPFLAGS` `_CFLAGS` `_CXXFLAGS` `_LDFLAGS` `_LDLIBS` | Flags of this project |
| `EXPORT_CPPFLAGS` `_CFLAGS` `_LDFLAGS` `_LDLIBS` | Flags of this project and of those that depend on it |
| `WARNINGS` | Replaces the default warnings |
| `CPU_<arch>` | CPU of a target. Also `CPU_<os>`, `CPU_<target>` |
| `VARIANT` | Builds several versions of a target side by side, one per board for example: `build/<target>/<variant>/<mode>/` |
| `PACKAGE_FILES` | Files added to the archives of a [release](#release) |
| `SRC_DIR` `INC_DIR` `BUILD_DIR` `RELEASE_DIR` | Directories |

Flags also exist per arch, OS, target or mode: `PROJECT_CFLAGS_x86_64`,
`EXPORT_CPPFLAGS_linux`, `PROJECT_CFLAGS_debug`...

## `sources.mk`

Every file is listed, by category, relative to `SRC_DIR`. A file that only
works on some targets goes in a variant of its category:

```make
SRC_GROUPS := CORE STRING

CORE_DIR           := core
SRC_CORE           := init.c list.c

STRING_DIR         := string
SRC_STRING         := strlen.c
SRC_STRING_x86_64  := x86_64/memcpy.S
SRC_STRING_generic := generic/memcpy.c
```

`<GROUP>_DIR` is put in front of every file of the category. Without it, the
paths start from `SRC_DIR`.

A variant is an arch, an OS or a whole target. `generic` is used when the
category has no variant for the target. The build warns about the files of
`SRC_DIR` that are not listed, and `make sources` shows them.

## `project.mk`

What no other project has. It is read last, so every variable of the engine
is known (`MK_OUT`, `OBJDIR`, `OUTPUTS`, `EXEC`, `STATIC_LIB`, `TARGET`...).

| Variable | Description |
| --- | --- |
| `PROJECT_TARGETS` | Names of the commands it adds. `install` here replaces the one of remora |
| `PROJECT_HELP` | Their lines in `make help`: `'name' 'description' ...` |
| `EXTRA_OUTPUTS` | Files made from the result, such as a boot image |

It can also give flags to one file:

```make
$(OBJDIR)/fast/mul.c.o: CFLAGS += -O3
```

## Several libraries or programs

`TYPE` and `NAME` describe a project with one result. For more, list them in
`PRODUCTS` and give each one its categories of `sources.mk`:

```make
PRODUCTS := crypto ssl tool

crypto_TYPE   := static shared
crypto_GROUPS := HASH CIPHER

ssl_TYPE      := static shared
ssl_GROUPS    := TLS
ssl_USES      := crypto

tool_TYPE     := exec
tool_GROUPS   := APPS
tool_USES     := ssl
tool_NAME     := ft_ssl
tool_TARGETS  := %-linux
tool_LDLIBS   := -lreadline
```

`<product>_USES` links it with products listed before it, and with what they
use. Programs take the static libraries, shared libraries take the shared
ones. Shared libraries are only made for targets with an OS.

`_NAME`, `_TARGETS`, `_LDFLAGS`, `_LDLIBS` and [`_TOOLS`](#tools) are
optional.

`make` builds them all, or only those of `DEFAULT_PRODUCTS` if it is set.
`make ONLY=ssl` builds one product, with what it uses, and `make ONLY=all`
everything. `make all-targets` and `make package` always build everything.

### Flags of one product

The files are compiled once, with the flags of the project, even if several
products have them. A product with `_CPPFLAGS`, `_CFLAGS` or `_CXXFLAGS` adds
its own, and its files are then compiled for it alone. For example, the same
code as a library and as a plugin:

```make
PRODUCTS := foo plugin

foo_TYPE        := static
foo_GROUPS      := CORE

plugin_TYPE     := shared
plugin_GROUPS   := CORE PLUGIN
plugin_CPPFLAGS := -DFOO_PLUGIN
```

With `plugin_ISOLATED := 1`, it takes nothing else from the project:
no `PROJECT_*` or `EXPORT_*` flags, no `INC_DIR` and no `DEPS`. Only `STD`,
`WARNINGS`, the flags of the target and of the mode, and its own remain.

### Tools

A build sometimes runs a program of its own project: an encoder, a code
generator. `<product>_TOOLS` lists them:

```make
PRODUCTS := encoder kernel

encoder_TYPE   := exec
encoder_GROUPS := TOOLS

kernel_TYPE    := exec
kernel_GROUPS  := KERNEL
kernel_TOOLS   := encoder
```

A tool is built before the product, like a dependency, but for this machine
and in release mode, whatever `TARGET` and `MODE` are. `$(call tool,encoder)`
is its path, for the rules of `project.mk`:

```make
$(IMAGE): $(EXEC) $(call tool,encoder)
```

It cannot use the other products nor `DEPS`, and this machine needs its arch
and OS files. Set `encoder_TARGETS` if it is not a product of every target.

## Targets

A target is `<arch>-<os>`. remora has `x86_64`, `linux` and `freestanding`
(no OS, no libc).

A plain `make` builds for the host, and fails if `TARGETS` does not have it.
A library that lists `<arch>-freestanding` needs no OS, so it is accepted on
every OS of that arch. clang cross-compiles by itself; a hosted OS also needs
its headers: `SYSROOT=<path>`, or `SYSROOT_<arch>=<path>` for the commands that
build several targets.

### Add a target

1. Copy `remora/arch/x86_64.mk` to `mk/arch/<arch>.mk`, or
   `remora/os/linux.mk` to `mk/os/<os>.mk`. They explain each field.
2. Add `<arch>-<os>` to `TARGETS`.
3. Add its files to `sources.mk`, in variants.

An OS close to another one can start from it:

```make
include $(REMORA)/os/freestanding.mk

OS_DESC     := My kernel
OS_CPPFLAGS := -D__mykernel__
```

Each project, libraries included, lists every target it supports and has the
files that remora lacks: it can then be built and tested alone. When it is
built as a dependency, the files of the project `make` is started from come
first, so everything is compiled with the same flags. Files are searched in
that project, then in the library, then in remora.

An arch or an OS enters remora when several unrelated projects need it.

## Languages

C, C++ and assembly (`.c`, `.cpp`, `.S`). For another extension, add
`mk/lang/<ext>.mk` to the project: `core/files.mk` says what to put in it.

## Dependencies

```make
DEPS := hajlibc>=0.5.0 kelpfs
```

Each one is a submodule in `lib/<name>`, and uses remora too. The project
`make` is started from is the base. For each dependency, in order:

1. a project above already has it: that copy is **shared**;
2. the caller gives `HAJLIBC_DIR=<path>`: it is **provided** (with
   `HAJLIBC_LIB=<file.a>` too, the archive is linked without rebuilding);
3. otherwise the project that needs it uses its own **submodule**, and pulls
   it if it is empty.

A library is never built twice, and all files are counted before the first
compile. A project that depends on another one gets all its static libraries,
never its programs.

## Release

1. Set `VERSION` and write its section in `CHANGELOG.md`.
2. Commit, then `git tag -a v0.2.0 -m "Release 0.2.0"`.
3. `make package`, or `make package ARGS=--snapshot` to try without a tag.

Everything is compiled again for each target of `TARGETS`, and goes to
`release/v0.2.0/`:

| File | Content |
| --- | --- |
| `<name>-0.2.0.tar.gz` | Sources, with the submodules |
| `<name>-0.2.0-<target>.tar.gz` | `bin/`, `lib/` and `include/`, license, docs |
| `SHA256SUMS` | Checksums |

Nothing is pushed. The archive of a static library does not contain its
dependencies.

## License headers

| Script | Description |
| --- | --- |
| `remora/scripts/header.sh <file>` | Add a header |
| `remora/scripts/header-update.sh <file>...` | Add it, or refresh `@Updated`. Made to run on save |
| `remora/scripts/header-check.sh [file\|dir]...` | Check them. The commit hook runs it on staged files |

They use the name and license of the project **the file belongs to**: in a
submodule, those of its own `config.mk`. Without `PROJECT_NAME` and
`LICENSE_SPDX` there, the file is left alone.

The author is `AUTHOR_NAME` and `AUTHOR_EMAIL` from the environment, else
`header.author.name` and `header.author.email` from git, else the git user.

## Inside remora

| Path | Content |
| --- | --- |
| `remora.mk` | Entry point, commands, and an overview of how a build goes |
| `core/target.mk` `toolchain.mk` `flags.mk` | Target, compiler, flags |
| `core/products.mk` `files.mk` | What to build, from which files |
| `core/deps.mk` `api.mk` | Find the dependencies, and how projects talk to each other |
| `core/plan.mk` `build.mk` | In which order everything is built, compile and link |
| `core/display.mk` `display.sh` `color.mk` | What is printed: one process draws, the jobs send it events |
| `arch/` `os/` `lang/` | One file per arch, OS and language |
| `scripts/` `hooks/` | Headers, release, git hooks |

Increase `MK_API` in `core/api.mk` when a change would break a project that
still has an older remora.

## License

[0BSD](LICENSE): do anything with it, no credit needed. It does not affect the
license of the projects that use remora.

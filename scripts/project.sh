#!/bin/sh
# scripts/project.sh - shared project settings for the other scripts.
#
# Source it, then load the project a file belongs to:
#   . "$(dirname "$0")/project.sh"
#   project_load "$file" || echo "not ours"
#
# project_load defines:
#   REPO_ROOT, PROJECT_NAME, LICENSE_SPDX, AUTHOR_NAME, AUTHOR_EMAIL
#
# The project is the git repository the file is in. So a file in a
# submodule gets the settings of the submodule, from its own config.mk.
# If that file does not give PROJECT_NAME and LICENSE_SPDX, the
# repository does not use this system: project_load fails, the file must
# be left alone.
#
# PROJECT_NAME and LICENSE_SPDX from the environment win over config.mk.
#
# Author info is read from (in order of priority):
#   1. Environment variables AUTHOR_NAME / AUTHOR_EMAIL
#   2. git config header.author.name / header.author.email
#   3. git config user.name / user.email

_env_name=${PROJECT_NAME:-}
_env_license=${LICENSE_SPDX:-}
_env_author=${AUTHOR_NAME:-}
_env_email=${AUTHOR_EMAIL:-}
_loaded_dir=

# git in directory $1. In a hook, git sets GIT_DIR and others: they would
# make every directory look like the repository of the hook.
git_in() (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX
    cd "$1" && shift && git "$@" 2>/dev/null
)

# Read `VAR := value` (or =, ?=) from the config.mk of REPO_ROOT.
config_get() {
    [ -f "$REPO_ROOT/config.mk" ] || return 0
    sed -n "s/^$1[[:space:]]*[:?]*=[[:space:]]*//p" "$REPO_ROOT/config.mk" \
        | sed 's/[[:space:]]*#.*$//; s/[[:space:]]*$//' | head -1
}

# project_load <file>
project_load() {
    _dir=$(cd "$(dirname "$1")" && pwd -P) || return 1

    # Same directory as the last file: same answer.
    [ "$_dir" != "$_loaded_dir" ] || return "$_loaded_status"
    _loaded_dir=$_dir
    _loaded_status=0

    REPO_ROOT=$(git_in "$_dir" rev-parse --show-toplevel) || REPO_ROOT=$(pwd -P)

    PROJECT_NAME=${_env_name:-$(config_get PROJECT_NAME)}
    LICENSE_SPDX=${_env_license:-$(config_get LICENSE_SPDX)}
    if [ -z "$PROJECT_NAME" ] || [ -z "$LICENSE_SPDX" ]; then
        _loaded_status=1
        return 1
    fi

    AUTHOR_NAME=${_env_author:-$(git_in "$REPO_ROOT" config header.author.name \
        || git_in "$REPO_ROOT" config user.name || echo 'Unknown')}
    AUTHOR_EMAIL=${_env_email:-$(git_in "$REPO_ROOT" config header.author.email \
        || git_in "$REPO_ROOT" config user.email || echo 'unknown@example.com')}
}

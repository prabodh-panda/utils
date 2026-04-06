#!/usr/bin/env bash
# clean-dev.sh — free disk space in Rails/React projects
#
# For each project directly under PARENT_DIR, removes:
#   node_modules/    JavaScript dependencies (regenerate with yarn/npm install)
#   tmp/             Rails cache, pids, sockets
#   log/*.log        Rails log files
#   .cache/          Build caches (webpack, vite, etc.)

set -uo pipefail

DRY_RUN=0
PARENT_DIR="$HOME/dev/neeto-products"
EXCLUDES=()

show_help() {
    cat <<EOF
clean-dev.sh — free disk space in Rails/React projects

Usage: $(basename "$0") [OPTIONS] [PARENT_DIR]

For each project directly under PARENT_DIR, removes:
  node_modules/     JavaScript dependencies
  tmp/              Rails cache, pids, sockets
  log/*.log         Rails log files
  .cache/           Build caches (webpack, vite, etc.)

Options:
  -e, --exclude DIR   Exclude a project directory (can be repeated)
  -n, --dry-run       Show what would be removed without deleting
  -h, --help          Show this message

Examples:
  $(basename "$0")                         # clean default ($PARENT_DIR)
  $(basename "$0") --dry-run               # preview what would be freed
  $(basename "$0") ~/dev/my-other-stuff    # clean a different directory
  $(basename "$0") -n ~/dev                # preview for a different dir
  $(basename "$0") -e project-a -e project-b  # skip specific projects

PARENT_DIR defaults to: $PARENT_DIR
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -e|--exclude) EXCLUDES+=("$2"); shift 2 ;;
        -n|--dry-run) DRY_RUN=1; shift ;;
        -h|--help) show_help; exit 0 ;;
        -*) echo "Unknown option: $1" >&2; show_help >&2; exit 1 ;;
        *) PARENT_DIR="${1/#\~/$HOME}"; shift ;;
    esac
done

if [[ ! -d "$PARENT_DIR" ]]; then
    echo "Error: directory not found: $PARENT_DIR" >&2
    exit 1
fi

echo "Scanning: $PARENT_DIR"
[[ "$DRY_RUN" == "1" ]] && echo "(DRY RUN — nothing will be deleted)"
echo

total_kb=0
projects_cleaned=0

printf "%-45s %10s  %s\n" "PROJECT" "SIZE" "TARGETS"
printf -- "------------------------------------------------------------------------\n"

for project in "$PARENT_DIR"/*/; do
    [[ -d "$project" ]] || continue
    project="${project%/}"
    project_name=$(basename "$project")

    # Skip excluded directories
    for exc in "${EXCLUDES[@]+"${EXCLUDES[@]}"}"; do
        [[ "$project_name" == "$exc" ]] && continue 2
    done

    project_kb=0
    targets=""

    # Directory targets (top-level within each project only)
    for dir in node_modules tmp .cache; do
        target="$project/$dir"
        if [[ -d "$target" ]]; then
            size_kb=$(du -sk "$target" 2>/dev/null | awk '{print $1}')
            if [[ "${size_kb:-0}" -gt 0 ]]; then
                project_kb=$((project_kb + size_kb))
                targets="$targets $dir/"
                [[ "$DRY_RUN" != "1" ]] && rm -rf "$target"
            fi
        fi
    done

    # Rails log files
    if [[ -d "$project/log" ]]; then
        log_size_kb=$(find "$project/log" -maxdepth 2 -name "*.log" -type f -exec du -sk {} + 2>/dev/null | awk '{sum+=$1} END {print sum+0}')
        if [[ "${log_size_kb:-0}" -gt 0 ]]; then
            project_kb=$((project_kb + log_size_kb))
            targets="$targets log/*.log"
            [[ "$DRY_RUN" != "1" ]] && find "$project/log" -maxdepth 2 -name "*.log" -type f -delete 2>/dev/null
        fi
    fi

    if [[ $project_kb -gt 0 ]]; then
        project_mb=$((project_kb / 1024))
        printf "%-45s %7d MB  %s\n" "$project_name" "$project_mb" "${targets# }"
        total_kb=$((total_kb + project_kb))
        projects_cleaned=$((projects_cleaned + 1))
    fi
done

echo
total_mb=$((total_kb / 1024))
total_gb=$(awk -v kb="$total_kb" 'BEGIN {printf "%.2f", kb/1024/1024}')

if [[ "$DRY_RUN" == "1" ]]; then
    echo "Would free: ${total_mb} MB (${total_gb} GB) from ${projects_cleaned} project(s)"
    echo "Run without --dry-run to actually delete."
else
    echo "Freed: ${total_mb} MB (${total_gb} GB) from ${projects_cleaned} project(s)"
fi

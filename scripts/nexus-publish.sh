#!/bin/sh
# nexus-publish.sh — Modular NeXuS Publication Manager
# Detects or creates Fossil + Git repos, commits, and publishes
#
# Usage: nexus-publish.sh [directory]
#
# Created by the NeXuS Team
# Designed by HackenStacks | Coded by Claude (Lead Dev)
# Contact: hackenstacks@protonmail.com
#
# NeXuS: Sane • Simple • Secure • Stealthy • Beautiful

set -e

# ── Colors ────────────────────────────────────────────────────────────────────
R='\033[0m'; BOLD='\033[1m'
CYN='\033[38;5;51m'; GRN='\033[38;5;82m'; YLW='\033[38;5;226m'
RED='\033[38;5;196m'; MAG='\033[38;5;177m'; WHT='\033[38;5;255m'
GRY='\033[38;5;240m'

MUSEUM="${HOME}/museum"
GH_USER="hackenstacks"

# ── Helpers ───────────────────────────────────────────────────────────────────
say()  { printf "  ${CYN}→${R} $1\n"; }
ok()   { printf "  ${GRN}✓${R} $1\n"; }
warn() { printf "  ${YLW}!${R} $1\n"; }
err()  { printf "  ${RED}✗${R} $1\n"; }
ask()  { printf "  ${MAG}?${R} $1 "; }

header() {
    clear
    printf "\n  ${MAG}${BOLD}⬡  NeXuS Publisher${R}\n"
    printf "  ${GRY}────────────────────────────────────────────────${R}\n"
    printf "  ${GRY}Fossil • Git • IPFS • Keybase • Nostr${R}\n\n"
}

confirm() {
    ask "$1 [y/N]:"
    read -r ans
    case "$ans" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# ── Step 1: Select Directory ──────────────────────────────────────────────────
select_dir() {
    if [ -n "$1" ] && [ -d "$1" ]; then
        TARGET="$(cd "$1" && pwd)"
    else
        ask "Directory to publish:"
        read -r input
        input="$(echo "$input" | sed "s|^~|$HOME|")"
        if [ ! -d "$input" ]; then
            err "Directory not found: $input"
            exit 1
        fi
        TARGET="$(cd "$input" && pwd)"
    fi
    PROJECT="$(basename "$TARGET")"
    say "Target: ${WHT}$TARGET"
    say "Project: ${WHT}$PROJECT"
    echo
}

# ── Step 2: Fossil ────────────────────────────────────────────────────────────
handle_fossil() {
    FOSSIL_FILE="$MUSEUM/${PROJECT}.fossil"
    FSLCKOUT="$TARGET/.fslckout"

    # Already checked out?
    if [ -f "$FSLCKOUT" ]; then
        ok "Fossil checkout detected"
        FOSSIL_READY=1
        return
    fi

    # Repo exists in museum but not opened?
    if [ -f "$FOSSIL_FILE" ]; then
        say "Fossil repo found in museum — opening..."
        (cd "$TARGET" && fossil open "$FOSSIL_FILE" --keep)
        ok "Fossil opened"
        FOSSIL_READY=1
        return
    fi

    # No repo at all
    warn "No Fossil repo found for ${PROJECT}"
    if confirm "Create new Fossil repo in museum?"; then
        fossil init "$FOSSIL_FILE"
        (cd "$TARGET" && fossil open "$FOSSIL_FILE" --keep)
        ok "Fossil repo created: $FOSSIL_FILE"
        FOSSIL_READY=1
    else
        warn "Skipping Fossil"
        FOSSIL_READY=0
    fi
}

fossil_commit() {
    [ "$FOSSIL_READY" = "0" ] && return
    say "Fossil: staging changes..."
    (cd "$TARGET" && fossil add . && \
        fossil commit -m "$COMMIT_MSG" --no-prompt) && \
        ok "Fossil committed" || warn "Fossil: nothing new to commit"
}

# ── Step 3: Git ───────────────────────────────────────────────────────────────
handle_git() {
    GIT_DIR="$TARGET/.git"

    # Already a git repo?
    if [ -d "$GIT_DIR" ]; then
        ok "Git repo detected"
        # Check remote
        REMOTE=$(cd "$TARGET" && git remote get-url origin 2>/dev/null || true)
        if [ -z "$REMOTE" ]; then
            warn "No remote set"
            if confirm "Create GitHub repo and set remote?"; then
                create_github_remote
            fi
        else
            ok "Remote: $REMOTE"
        fi
        GIT_READY=1
        return
    fi

    # No git repo
    warn "No Git repo found for ${PROJECT}"
    if confirm "Initialize Git repo + create GitHub remote?"; then
        (cd "$TARGET" && \
            git init && \
            git checkout -b dev)
        ok "Git initialized on branch dev"
        create_github_remote
        GIT_READY=1
    else
        warn "Skipping Git"
        GIT_READY=0
    fi
}

create_github_remote() {
    say "Creating GitHub repo: ${GH_USER}/${PROJECT}..."
    ask "Description:"
    read -r desc
    gh repo create "$PROJECT" --public --description "$desc" 2>/dev/null && \
        ok "GitHub repo created" || warn "Repo may already exist — continuing"
    (cd "$TARGET" && \
        git remote remove origin 2>/dev/null || true && \
        git remote add origin "git@github.com:${GH_USER}/${PROJECT}.git")
    ok "Remote set: git@github.com:${GH_USER}/${PROJECT}.git"
}

git_commit_push() {
    [ "$GIT_READY" = "0" ] && return
    say "Git: staging changes..."
    # Build .gitignore if missing
    if [ ! -f "$TARGET/.gitignore" ]; then
        printf ".fslckout\n*.bak\n__pycache__/\n*.pyc\n" > "$TARGET/.gitignore"
        (cd "$TARGET" && git add .gitignore)
    fi
    (cd "$TARGET" && \
        git add . && \
        git diff --cached --quiet && { warn "Git: nothing new to commit"; return; } || true && \
        git commit -m "$COMMIT_MSG

Created by the NeXuS Team
Designed by HackenStacks | Coded by Claude (Lead Dev)
Contact: hackenstacks@protonmail.com

Co-Authored-By: Claude Sonnet 4.6 <noreply@anthropic.com>" && \
        git push -u origin "$(git branch --show-current)") && \
        ok "Git committed and pushed" || warn "Git push failed — check remote"
}

# ── Step 4: Extended Pipeline (Phase 1 stubs) ─────────────────────────────────
publish_ipfs() {
    command -v ipfs >/dev/null 2>&1 || { warn "IPFS not running — skipping"; return; }
    say "IPFS: adding directory..."
    HASH=$(ipfs add -rQ "$TARGET" 2>/dev/null)
    if [ -n "$HASH" ]; then
        ipfs pin add "$HASH" >/dev/null 2>&1
        ok "IPFS pinned: $HASH"
        IPFS_HASH="$HASH"
    else
        warn "IPFS add failed"
    fi
}

publish_keybase() {
    command -v keybase >/dev/null 2>&1 || { warn "Keybase not running — skipping"; return; }
    KBFS_PATH="/keybase/public/${GH_USER}/nexus/$(basename "$TARGET")"
    say "KBFS: copying to $KBFS_PATH..."
    mkdir -p "$KBFS_PATH" 2>/dev/null && \
        rsync -a --exclude='.fslckout' --exclude='.git' "$TARGET/" "$KBFS_PATH/" && \
        ok "KBFS: published" || warn "KBFS: copy failed"
}

publish_summary() {
    printf "\n  ${GRN}${BOLD}Publication complete!${R}\n"
    printf "  ${GRY}────────────────────────────────────────────────${R}\n"
    [ -n "$IPFS_HASH" ]  && printf "  ${CYN}IPFS${R}    ipfs://${IPFS_HASH}\n"
    [ -d "$TARGET/.git" ] && {
        REMOTE=$(cd "$TARGET" && git remote get-url origin 2>/dev/null || true)
        [ -n "$REMOTE" ] && printf "  ${CYN}GitHub${R}  ${REMOTE}\n"
    }
    [ -f "$MUSEUM/${PROJECT}.fossil" ] && \
        printf "  ${CYN}Fossil${R}  ${MUSEUM}/${PROJECT}.fossil\n"
    printf "\n"
}

# ── Main ──────────────────────────────────────────────────────────────────────
main() {
    header
    select_dir "$1"

    ask "Commit message:"
    read -r COMMIT_MSG
    [ -z "$COMMIT_MSG" ] && COMMIT_MSG="chore: publish via nexus-publish.sh"
    echo

    say "Checking Fossil..."
    handle_fossil
    echo

    say "Checking Git..."
    handle_git
    echo

    say "Committing..."
    fossil_commit
    git_commit_push
    echo

    if confirm "Publish to IPFS?"; then
        publish_ipfs
    fi

    if confirm "Publish to Keybase KBFS?"; then
        publish_keybase
    fi

    publish_summary
}

main "$@"

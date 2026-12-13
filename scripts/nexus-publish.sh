#!/bin/sh
# nexus-publish.sh — Modular NeXuS Publication Manager, behind GhostGate's publish gate
# Detects or creates Fossil + Git repos, commits, and publishes — nothing leaves without a clean gate check.
#
# Usage: nexus-publish.sh [directory]                 the full pipeline (Fossil → Git/GitHub → IPFS / Keybase)
#        nexus-publish.sh check PATH...               run the gate on files/folders
#        nexus-publish.sh scrub IN [OUT]              masked copy of a file (e.g. a session export)
#        nexus-publish.sh gist FILE [--public] [--transcript]   gate → new gist (secret unless --public)
#        nexus-publish.sh gist-add GIST_ID FILE [--transcript]  gate → add a file to an existing gist
#   --transcript = the file is a session export you have read and scrubbed (the gate blocks transcripts otherwise)
#
# Publishing protocol (2026-12-13): private by default · the gate checks everything that leaves (git hooks,
# gists, IPFS, Keybase) · public only after a clean check and your yes · IPFS is permanent.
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

# ── Settings (env overrides; no hard-coded paths) ─────────────────────────────
NEXUS_HOME="${NEXUS_HOME:-$HOME/NeXuS}"
MUSEUM="${NEXUS_MUSEUM:-$HOME/museum}"
GH_USER="${NEXUS_GH_USER:-hackenstacks}"
GATE="${NEXUS_GHOSTGATE_PUBLISH:-$NEXUS_HOME/scripts/nexus-ghostgate-publish.py}"

# ── Helpers ───────────────────────────────────────────────────────────────────
say()  { printf "  ${CYN}→${R} $1\n"; }
ok()   { printf "  ${GRN}✓${R} $1\n"; }
warn() { printf "  ${YLW}!${R} $1\n"; }
err()  { printf "  ${RED}✗${R} $1\n"; }
ask()  { printf "  ${MAG}?${R} $1 "; }

header() {
    clear
    printf "\n  ${MAG}${BOLD}⬡  NeXuS Publisher${R}  ${GRY}(GhostGate publish gate)${R}\n"
    printf "  ${GRY}────────────────────────────────────────────────${R}\n"
    printf "  ${GRY}Fossil • Git • IPFS • Keybase • Nostr${R}\n\n"
}

confirm() {
    ask "$1 [y/N]:"
    read -r ans
    case "$ans" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# gate PATH... — GhostGate publish gate; anything but a clean pass stops the publish
gate() {
    [ -f "$GATE" ] || { err "GhostGate publish gate missing: $GATE — nothing published"; exit 1; }
    python3 -I "$GATE" check "$@" || { err "GhostGate blocked it — nothing published"; exit 1; }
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
    for no in "$HOME" "$NEXUS_HOME" "$HOME/.config" "/"; do
        if [ "$(cd "$no" 2>/dev/null && pwd -P)" = "$(cd "$TARGET" && pwd -P)" ]; then
            err "Refusing to publish $TARGET — publish a project folder, never a home / NeXuS / config root"
            exit 1
        fi
    done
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
    say "Fossil: files that would be added or committed:"
    _list=$(mktemp)
    (cd "$TARGET" && { fossil extras; fossil changes | grep -vE '^(DELETED|MISSING)' | sed 's/^[A-Z_]* *//'; }) | sort -u > "$_list"
    if [ -s "$_list" ]; then
        sed 's/^/      /' "$_list" | head -40
        # the gate checks exactly these files (a key in Fossil history needs `shun` to remove)
        (cd "$TARGET" && tr '\n' '\0' < "$_list" | xargs -0 python3 -I "$GATE" check) || {
            rm -f "$_list"; err "GhostGate blocked the Fossil commit — nothing committed"; exit 1; }
    fi
    rm -f "$_list"
    confirm "Commit these to Fossil?" || { warn "Fossil commit skipped"; return; }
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
            if confirm "Create GitHub repo (private) and set remote?"; then
                create_github_remote
            fi
        else
            ok "Remote: $REMOTE"
        fi
        GIT_READY=1
        return
    fi

    # No git repo — protocol: .gitignore first, then init, then dev
    warn "No Git repo found for ${PROJECT}"
    if confirm "Initialize Git repo + create GitHub remote (private)?"; then
        write_gitignore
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

write_gitignore() {
    [ -f "$TARGET/.gitignore" ] && return
    cat > "$TARGET/.gitignore" <<'EOF'
# NeXuS — never commit these (GhostGate blocks them anyway)
.fslckout
_FOSSIL_
*.fossil
org-*
*/org-*
*.bak
*.bak-*
*~
*.swp
__pycache__/
*.pyc
node_modules/
# secrets / keys / vaults
.env
.env.*
!.env.example
*.env
secrets/
*.kdbx
*.keyx
*.key
*.pem
id_rsa*
id_ed25519*
# AI session exports and shell history
*session*.txt
*.jsonl
.zhistory
.zsh_history
.bash_history
EOF
    ok ".gitignore written (secrets block included)"
}

create_github_remote() {
    say "Creating GitHub repo: ${GH_USER}/${PROJECT} (private)..."
    ask "Description:"
    read -r desc
    gh repo create "$PROJECT" --private --description "$desc" 2>/dev/null && \
        ok "GitHub repo created (private)" || warn "Repo may already exist — continuing"
    # GitHub's own guard: secret scanning + push protection (refuses pushes that carry known token formats)
    printf '%s' '{"security_and_analysis":{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"}}}' | \
        gh api -X PATCH "repos/${GH_USER}/${PROJECT}" --input - >/dev/null 2>&1 && \
        ok "Secret scanning + push protection on" || warn "Could not enable push protection (do it in the repo settings)"
    (cd "$TARGET" && \
        git remote remove origin 2>/dev/null || true && \
        git remote add origin "git@github.com:${GH_USER}/${PROJECT}.git")
    ok "Remote set: git@github.com:${GH_USER}/${PROJECT}.git"
}

git_commit_push() {
    [ "$GIT_READY" = "0" ] && return
    write_gitignore
    say "Git status (what would be staged):"
    (cd "$TARGET" && git status --short | sed 's/^/      /' | head -40)
    confirm "Stage all of these and commit? (the GhostGate commit hook checks them)" || { warn "Git commit skipped"; return; }
    (cd "$TARGET" && git add -A)
    if (cd "$TARGET" && git diff --cached --quiet); then
        warn "Git: nothing new to commit"
    else
        (cd "$TARGET" && git commit -m "$COMMIT_MSG

Created by the NeXuS Team
Designed by HackenStacks | Coded by Claude (Lead Dev)
Contact: hackenstacks@protonmail.com") || { err "Commit refused (GhostGate or git) — nothing pushed"; return; }
        ok "Git committed"
    fi
    confirm "Push to $(cd "$TARGET" && git remote get-url origin 2>/dev/null)? (the GhostGate push hook checks it)" || { warn "Push skipped"; return; }
    (cd "$TARGET" && git push -u origin "$(git branch --show-current)") && \
        ok "Git pushed" || warn "Git push failed or was blocked — check above"
    make_public_offer
}

make_public_offer() {
    _vis=$(gh repo view "${GH_USER}/${PROJECT}" --json visibility -q .visibility 2>/dev/null || true)
    [ "$_vis" = "PRIVATE" ] || return 0
    confirm "Repo is private. Make it PUBLIC? (gate re-checks every tracked file first)" || return 0
    (cd "$TARGET" && git ls-files -z | xargs -0 python3 -I "$GATE" check) || { err "GhostGate blocked going public"; return; }
    gh repo edit "${GH_USER}/${PROJECT}" --visibility public --accept-visibility-change-consequences && ok "Now public"
}

# ── Step 4: Extended Pipeline — publishes ONLY the committed tree, gate-checked ─
stage_committed_tree() {
    [ -d "$TARGET/.git" ] || { warn "No git repo — IPFS/Keybase publish only a committed, gate-checked tree"; return 1; }
    STAGE=$(mktemp -d)
    (cd "$TARGET" && git archive HEAD) | tar -x -C "$STAGE"
    python3 -I "$GATE" check "$STAGE" || { rm -rf "$STAGE"; err "GhostGate blocked it — nothing published"; return 1; }
}

publish_ipfs() {
    command -v ipfs >/dev/null 2>&1 || { warn "IPFS not running — skipping"; return; }
    warn "IPFS is PERMANENT — once others pin it, it can never be taken back."
    confirm "Publish the committed tree to IPFS?" || return 0
    stage_committed_tree || return 0
    say "IPFS: adding the committed tree..."
    HASH=$(ipfs add -rQ "$STAGE" 2>/dev/null)
    rm -rf "$STAGE"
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
    stage_committed_tree || return 0
    KBFS_PATH="/keybase/public/${GH_USER}/nexus/$(basename "$TARGET")"
    say "KBFS: copying the committed tree to $KBFS_PATH..."
    mkdir -p "$KBFS_PATH" 2>/dev/null && \
        rsync -a "$STAGE/" "$KBFS_PATH/" && \
        ok "KBFS: published" || warn "KBFS: copy failed"
    rm -rf "$STAGE"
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

# ── Gist / scrub / check ──────────────────────────────────────────────────────
cmd_gist() {
    _f="$1"; shift; _pub=""; _tr=""
    for a in "$@"; do case "$a" in --public) _pub=1 ;; --transcript) _tr="--allow-transcript" ;; esac; done
    [ -f "$_f" ] || { err "No such file: $_f"; exit 1; }
    gate $_tr "$_f"
    warn "Every gist edit stays readable as a revision — the only undo is deleting the whole gist."
    confirm "Create a ${_pub:+PUBLIC }${_pub:-secret }gist from $(basename "$_f")?" || exit 0
    if [ -n "$_pub" ]; then gh gist create --public "$_f"; else gh gist create "$_f"; fi
}

cmd_gist_add() {
    _id="$1"; _f="$2"; shift 2 || true; _tr=""
    for a in "$@"; do case "$a" in --transcript) _tr="--allow-transcript" ;; esac; done
    [ -n "$_id" ] && [ -f "$_f" ] || { err "usage: nexus-publish.sh gist-add GIST_ID FILE [--transcript]"; exit 1; }
    gate $_tr "$_f"
    _pubg=$(gh api "gists/$_id" -q '.public' 2>/dev/null || echo "?")
    warn "Gist $_id is $( [ "$_pubg" = true ] && echo PUBLIC || echo "secret/unknown" ). The added file becomes a permanent revision."
    confirm "Add $(basename "$_f") to gist $_id?" || exit 0
    gh gist edit "$_id" -a "$_f" && ok "Added"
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

case "$1" in
    check)    shift; gate "$@" ;;
    scrub)    shift; [ -f "$1" ] || { err "usage: nexus-publish.sh scrub IN [OUT]"; exit 1; }
              python3 -I "$GATE" scrub "$1" "${2:-$(dirname "$1")/scrubbed-$(basename "$1")}" ;;
    gist)     shift; cmd_gist "$@" ;;
    gist-add) shift; cmd_gist_add "$@" ;;
    *)        main "$@" ;;
esac

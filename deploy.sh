#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

# Deploy paths relative to the repository, preserving their directory structure.
deploy() {
    local mode=$1 root=$2 src dest
    shift 2

    for src in "$@"; do
        dest="$root/$src"

        if [[ ! -e "$src" ]]; then
            echo "Missing source: $src" >&2
            continue
        elif [[ "$src" -ef "$dest" ]]; then
            continue
        elif [[ -L "$dest" && "$mode" == link ]]; then
            echo "Conflict: $dest -> $(readlink "$dest") (expected $PWD/$src)" >&2
            continue
        elif [[ -e "$dest" || -L "$dest" ]]; then
            echo "Skipped: $dest already exists"
            continue
        fi

        mkdir -p -- "${dest%/*}"
        case "$mode" in
            link) ln -s -- "$PWD/$src" "$dest" ;;
            copy) cp -R -- "$src" "$dest" ;;
            *) echo "Unknown deployment mode: $mode" >&2; return 1 ;;
        esac
        echo "[$mode] $src -> $dest"
    done
}

deploy link "$HOME" .zshrc .p10k.zsh .tmux.conf
deploy copy "$HOME" .gitconfig
deploy link "$HOME/.config" nvim
deploy link "$HOME/.local" bin/*

if [[ ${1:-} == gui ]]; then
    deploy link "$HOME/.config" niri umbriel ghostty noctalia/config.toml
    deploy link "$HOME/.local/share" noctalia/plugins/*
    deploy copy "$HOME" .face
fi

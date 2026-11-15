#!/usr/bin/env bash
# Instala as regras globais para Claude Code e Codex via symlinks.
# Uso: git clone <este repo> ~/.ai-agent-rules && ~/.ai-agent-rules/install.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$HOME/.ai-agent-rules"
STAMP="$(date +%Y%m%d%H%M%S)"

# Os prompts referenciam ~/.ai-agent-rules; garante que esse caminho exista.
if [ "$REPO_DIR" != "$TARGET" ]; then
  if [ -e "$TARGET" ] && [ "$(readlink -f "$TARGET")" != "$REPO_DIR" ]; then
    echo "ERRO: $TARGET já existe e não aponta para $REPO_DIR" >&2; exit 1
  fi
  ln -sfn "$REPO_DIR" "$TARGET"
fi

link() { # link <origem> <destino>
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$(readlink -f "$src")" ]; then
    echo "ok      $dst"; return
  fi
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    mv "$dst" "$dst.bak-$STAMP"
    echo "backup  $dst -> $dst.bak-$STAMP  (mescle o conteúdo antigo se necessário)"
  fi
  ln -s "$src" "$dst"
  echo "linked  $dst -> $src"
}

# Claude Code
link "$TARGET/rules/AGENTS.md"                 "$HOME/.claude/CLAUDE.md"
link "$TARGET/claude/agents/quality-reviewer.md" "$HOME/.claude/agents/quality-reviewer.md"

# Codex (respeita CODEX_HOME se definido)
link "$TARGET/rules/AGENTS.md" "${CODEX_HOME:-$HOME/.codex}/AGENTS.md"

echo
echo "Pronto. Para atualizar as regras depois: cd $TARGET && git pull"

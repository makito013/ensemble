#!/usr/bin/env bash
# rewrite-pipeline-paths.sh — turns references to pipeline files written as
# project-relative paths into the fixed global location. Single definition of
# the mapping, used both on the templates and on the full local copies kept by
# migrate-project.sh:
#
#   .agents/<NAME>.md            -> ~/agentes-pipeline/agentes/<NAME>.md
#                                   (NAME exists in agentes/; project data
#                                   files such as CONTEXTO.md never do)
#   .agents/scripts/<file>       -> ~/agentes-pipeline/agentes/scripts/<file>
#                                   (file exists there; --check flags them all)
#   .claude/commands/<name>.md   -> ~/agentes-pipeline/commands/<name>.md
#                                   (name exists in commands/)
#
# A leading ./ is absorbed. Paths under another root ($PROJ/.agents/...) and
# every other .agents/ path (project data) are left alone. Line endings are
# preserved and the rewrite is idempotent.
#
# Usage:
#   rewrite-pipeline-paths.sh <file|dir>...          rewrite in place
#   rewrite-pipeline-paths.sh --check <file|dir>...  list file:line, exit 1 if any
# Directories are walked for text templates; *.test.* files are skipped.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
CHECK=0
if [[ "${1:-}" == --check ]]; then CHECK=1; shift; fi
[[ $# -gt 0 ]] || { echo "usage: $0 [--check] <file|dir>..." >&2; exit 2; }

names_of() {
  local f out=""
  for f in "$1"/*.md; do
    f="$(basename "$f" .md)"
    out+="${out:+|}$f"
  done
  printf '%s' "$out"
}
export PERSONAS COMMANDS SCRIPTS CHECK
PERSONAS="$(names_of "$ROOT/agentes")"
COMMANDS="$(names_of "$ROOT/commands")"
SCRIPTS="$(cd "$ROOT/agentes/scripts" 2>/dev/null && printf '%s\n' * | sed 's/[^A-Za-z0-9_-]/\\&/g' | paste -sd '|' - || true)"

files=()
for arg in "$@"; do
  if [[ -d "$arg" ]]; then
    while IFS= read -r f; do files+=("$f"); done < <(
      find "$arg" -type f \( -name '*.md' -o -name '*.sh' -o -name '*.mjs' -o -name '*.html' \) \
        ! -name '*.test.*' | LC_ALL=C sort)
  elif [[ -f "$arg" ]]; then
    files+=("$arg")
  else
    echo "not found: $arg" >&2; exit 2
  fi
done
[[ ${#files[@]} -gt 0 ]] || exit 0

perl -e '
  use strict; use warnings;
  my ($p, $c, $s, $check) = @ENV{qw(PERSONAS COMMANDS SCRIPTS CHECK)};
  # A project may keep scripts of its own in .agents/scripts/.
  my $own = $check ? qr{} : qr{(?=(?:$s)(?![\w.-]*\w)|[^\w.-]|$)};
  my $g = "~/agentes-pipeline";
  my $start = qr{(?<![\w/.\-\}])(?:\./)?};
  my $found = 0;
  for my $file (@ARGV) {
    open(my $in, "<:raw", $file) or die "$file: $!\n";
    my @lines = <$in>;
    close $in;
    my ($n, $changed) = (0, 0);
    for my $line (@lines) {
      $n++;
      my $hits = 0;
      $hits += $line =~ s{$start\.agents/($p)\.md\b}{$g/agentes/$1.md}g;
      $hits += $line =~ s{$start\.agents/scripts/$own}{$g/agentes/scripts/}g;
      $hits += $line =~ s{$start\.claude/commands/($c)\.md\b}{$g/commands/$1.md}g;
      next unless $hits;
      $changed = 1;
      if ($check) { $found = 1; print "$file:$n\n"; }
    }
    next if $check || !$changed;
    open(my $out, ">:raw", $file) or die "$file: $!\n";
    print {$out} @lines;
    close $out or die "$file: $!\n";
  }
  exit($found ? 1 : 0);
' "${files[@]}"

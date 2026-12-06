#!/usr/bin/env bash

# Local skill registry — resolves a skill name to its SKILL.md path.

declare -A SKILLS=(
  [verification-driven-design]="skills/verification-driven-design/SKILL.md"
)

if [[ $# -eq 0 ]]; then
  echo "Usage: source ./skill.sh <skill-name>"
  echo "Available skills: ${!SKILLS[@]}"
else
  echo "${SKILLS[$1]}"
fi

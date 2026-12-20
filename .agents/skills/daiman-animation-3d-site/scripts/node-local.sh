#!/bin/sh
# Portable Node.js for a project that has no suitable runtime.
set -eu
fail() { printf '%s\n' "$*" >&2; exit 1; }
case "$(uname -s)" in
  Darwin) os=darwin ;;
  Linux) os=linux; if command -v ldd >/dev/null && ldd --version 2>&1 | grep -qi musl; then fail "Нужна сборка Node для musl"; fi ;;
  *) fail "Для Windows используй node-local.ps1" ;;
esac
case "$(uname -m)" in
  arm64|aarch64) cpu=arm64 ;;
  x86_64|amd64) cpu=x64 ;;
  *) fail "Архитектура не поддерживается автоматической загрузкой" ;;
esac
case "$PWD" in /|"$HOME") fail "Сначала перейди в папку проекта" ;; esac
for dir in .daiman .daiman/tools .daiman/tools/node24; do
  [ ! -L "$dir" ] || fail "Путь $dir является ссылкой"
done
target="$PWD/.daiman/tools/node24"
if [ -x "$target/bin/node" ] && [ -x "$target/bin/npm" ]; then
  "$target/bin/node" --version
  exit
fi
[ ! -e "$target" ] || fail "Папка Node занята, проверь её содержимое"
for tool in curl tar awk mktemp; do command -v "$tool" >/dev/null || fail "Не найден $tool"; done
mkdir -p .daiman/tools
tmp=$(mktemp -d "$PWD/.daiman/tools/download.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
fetch() { curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 300 --retry 2 -o "$2" "$1"; }
fetch https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt sums
name=$(awk -v suffix="-$os-$cpu.tar.gz" '$2 ~ /^node-v24\.[0-9]+\.[0-9]+-/ && substr($2,length($2)-length(suffix)+1)==suffix {print $2; exit}' sums)
printf '%s\n' "$name" | grep -Eq "^node-v24[.][0-9]+[.][0-9]+-$os-$cpu[.]tar[.]gz$" || fail "Нет подходящего архива"
ver=$(printf '%s' "$name" | cut -d- -f2)
fetch "https://nodejs.org/dist/$ver/$name" node.tar.gz
expected=$(awk -v file="$name" '$2==file {print $1; exit}' sums)
if command -v shasum >/dev/null; then hash=$(shasum -a 256 node.tar.gz)
else hash=$(sha256sum node.tar.gz); fi
[ "${hash%% *}" = "$expected" ] || fail "Контрольная сумма Node не совпала"
mkdir extracted
tar -xzf node.tar.gz --strip-components=1 -C extracted
[ "$(extracted/bin/node --version)" = "$ver" ] && [ -x extracted/bin/npm ] || fail "Не удалось запустить Node"
mv extracted "$target"
printf '%s\n' "$target/bin"

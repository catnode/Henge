#!/bin/zsh
# Build Henge.ipa on your own Mac, the same steps as .github/workflows/build-henge.yml.
# Needs: an Apple Silicon Mac, Xcode 27 (from the App Store, opened once), Homebrew.
# Run from Terminal:
#   curl -fsSL https://raw.githubusercontent.com/catnode/Henge/claude/project-thread-1wjp4q/build_on_mac.sh | zsh
# The finished Henge.ipa lands on your Desktop.
set -euo pipefail

WORK="$HOME/HengeBuild"
BRANCH="claude/project-thread-1wjp4q"
mkdir -p "$WORK"
cd "$WORK"

say() { print -P "\n%F{green}==> $1%f"; }

if ! xcode-select -p >/dev/null 2>&1 || ! xcodebuild -version >/dev/null 2>&1; then
  print "Xcode is missing or was never opened. Install Xcode from the App Store, open it once, then run this again."
  exit 1
fi
if ! command -v brew >/dev/null 2>&1; then
  say "Installing Homebrew"
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

say "Installing build tools"
brew install xcodegen meson ninja pkg-config git
if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
  source "$HOME/.cargo/env"
fi
rustup target add aarch64-apple-ios

say "Getting the source code"
if [ -d Henge/.git ]; then
  git -C Henge fetch origin "$BRANCH" && git -C Henge checkout -B "$BRANCH" FETCH_HEAD
else
  git clone --branch "$BRANCH" https://github.com/catnode/Henge.git Henge
fi
[ -d Husk/.git ] || git clone --depth 1 https://github.com/Leviidev/Husk.git Husk
export HUSK="$WORK/Husk"
export IOS_DEPS="$WORK/Husk/build/ios-arm64/sysroot"

if [ ! -f Husk/build/.henge-deps-done ]; then
  say "Building the libraries (first time only, can take 20-40 minutes)"
  (cd Husk && bash scripts/fetch_sources.sh)
  (cd Husk && bash scripts/build_ios.sh libffi glib libslirp)
  (cd Husk && bash scripts/build_rppairing_ios.sh)
  touch Husk/build/.henge-deps-done
fi

cd Henge
say "Copying the libraries into Henge"
zsh ios/scripts/fetch_deps.sh
say "Building the restore tools"
zsh tools/build_ios_restore.sh
say "Building the engine"
make ios-lib
say "Packaging Henge.ipa"
zsh ios/scripts/package_ipa.sh

say "Done: $HOME/Desktop/Henge.ipa"
open -R "$HOME/Desktop/Henge.ipa" || true

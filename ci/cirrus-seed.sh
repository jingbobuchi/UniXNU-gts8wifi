#!/bin/bash
# Cirrus CI macOS arm64 (ghcr.io/cirruslabs/macos-tahoe-base): builds the macOS 27.3 (26C5035r) Data seed
# for gts8pwifi (SM-X800) and encrypts it with ARTIFACT_KEY, like the "Make the Data seed" step of macos-roots.yml.
# Repository environment variable required in Cirrus: ARTIFACT_KEY (the same key as the GitHub Actions secret).
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
: "${ARTIFACT_KEY:?set ARTIFACT_KEY in the Cirrus repository environment variables}"
DEVICE=$(cd "$(dirname "$0")/.." && pwd)
UNIXNU_REF=${UNIXNU_REF:-4765758}
DATA_GIB=${DATA_GIB:-56}
DATA_VOLUME_UUID=${DATA_VOLUME_UUID:-0EFFA492-888C-46B3-948D-B32709E450DE}
export ACCOUNT_NAME=${ACCOUNT_NAME:-admin}
export FULL_NAME=${FULL_NAME:-admin}
export ACCOUNT_PASSWORD=${ACCOUNT_PASSWORD:-admin}
SEED_LANGUAGE=${SEED_LANGUAGE:-zh-Hans}
SEED_REGION=${SEED_REGION:-zh_CN}

echo "== host: $(sw_vers -productVersion) $(uname -m); xcode: $(xcodebuild -version 2>/dev/null | head -1 || true)"
brew install zstd mtools dtc blacktop/tap/ipsw python@3.13
PY=$(brew --prefix python@3.13)/bin/python3.13
echo "== python $PY ($("$PY" --version))"

cd "$DEVICE"
rm -rf UniXNU uefi-sheng
git clone -q --filter=blob:none https://github.com/UniXNU/UniXNU.git UniXNU
git -C UniXNU checkout -q "$UNIXNU_REF"
git -C UniXNU submodule update --init --recursive --depth 1 --jobs 8
git clone -q --depth 1 https://github.com/UniXNU/uefi-sheng.git uefi-sheng
cd UniXNU
for patch in ../patches/unixnu-gts8/*.patch; do
  echo "== applying $(basename "$patch")"
  git apply "$patch"
done

"$PY" ./unixnu defconfig gts8pwifi_macos_defconfig -D .. --os macos-27
"$PY" ./unixnu fetch -D .. --os macos-27

os_image=$("$PY" - <<'PY'
import sys
sys.path.insert(0, 'scripts')
from unixnu.cli import parser
from unixnu.config import Context
from unixnu.ipsw import Ipsw
ctx = Context(parser().parse_args(['build', 'kernel', '-D', '..', '--os', 'macos-27']))
print('OS-IMAGE=' + str(Ipsw(ctx).disk_image('OS')))
PY
)
os_image=$(printf '%s\n' "$os_image" | sed -n 's/^OS-IMAGE=//p' | tail -1)
echo "== OS image: $os_image"

mkdir -p "$DEVICE/seed"
python3 -c 'import json, os; print(json.dumps({"name": os.environ["ACCOUNT_NAME"], "password": os.environ["ACCOUNT_PASSWORD"], "real_name": os.environ["FULL_NAME"]}))' \
  | sudo "$PY" ../scripts/make-gts8-data-seed.py "$os_image" "$DEVICE/seed/data.dbr" --gib "$DATA_GIB" --skip-setup --user-stdin \
      --volume-uuid "$DATA_VOLUME_UUID" --idle-minutes 0 --lock-screen --language "$SEED_LANGUAGE" --region "$SEED_REGION"
sudo chown -R "$(id -u)" "$DEVICE/seed"
ls -la "$DEVICE/seed"
(cd "$DEVICE/seed" && shasum -a 256 data.dbr | tee data.dbr.sha256)
tar -C "$DEVICE/seed" -czf - . \
  | openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:ARTIFACT_KEY -out "$DEVICE/seed/data-seed.tgz.enc"
rm -f "$DEVICE/seed/data.dbr"
ls -la "$DEVICE/seed"

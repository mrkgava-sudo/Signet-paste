#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_REPO="https://github.com/FrizzleM/SideInstaller.git"
UPSTREAM_COMMIT="73688730de0b11aaaeb6920a41a8105ef8e3edef"
WORK="${RUNNER_TEMP:-/tmp}/signet-paste-build"
SOURCE="$WORK/SideInstaller"

rm -rf "$WORK"
mkdir -p "$WORK"

echo "==> Fetching the pinned SideInstaller source"
git clone --filter=blob:none --no-checkout "$UPSTREAM_REPO" "$SOURCE"
git -C "$SOURCE" checkout --detach "$UPSTREAM_COMMIT"

echo "==> Adding the existing Signet signer to the upstream app"
mkdir -p "$SOURCE/ios-app/SignetPaste"
cp "$ROOT/Signet/SignetView.swift" "$SOURCE/ios-app/SignetPaste/"
cp "$ROOT/Signet/SignetSigningEngine.swift" "$SOURCE/ios-app/SignetPaste/"
cp "$ROOT/Signet/GitHubCatalog.swift" "$SOURCE/ios-app/SignetPaste/"

python3 - "$SOURCE/project.yml" "$SOURCE/ios-app/RootView.swift" "$SOURCE/ios-app/Info.plist" <<'PY'
from pathlib import Path
import sys

project_path, root_view_path, plist_path = map(Path, sys.argv[1:])
project = project_path.read_text()
root_view = root_view_path.read_text()
plist = plist_path.read_text()

def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"Expected exactly one {label} anchor, found {count}")
    return source.replace(old, new, 1)

project = replace_once(
    project,
    "targets:\n  SideInstaller:\n",
    "packages:\n"
    "  RorkSign:\n"
    "    url: https://github.com/rorkai/rork-sign.git\n"
    "    from: 0.6.6\n\n"
    "targets:\n  SideInstaller:\n",
    "XcodeGen targets block"
)
project = replace_once(
    project,
    "      - target: SideInstallerLiveActivity\n",
    "      - target: SideInstallerLiveActivity\n"
    "      - package: RorkSign\n"
    "        product: RorkSign\n",
    "SideInstaller app dependencies"
)
project = replace_once(
    project,
    "        PRODUCT_BUNDLE_IDENTIFIER: com.frizzle.sideinstaller\n",
    "        PRODUCT_BUNDLE_IDENTIFIER: com.signetpaste.ios\n",
    "app bundle identifier"
)
project = replace_once(
    project,
    "        PRODUCT_BUNDLE_IDENTIFIER: com.frizzle.sideinstaller.tests\n",
    "        PRODUCT_BUNDLE_IDENTIFIER: com.signetpaste.ios.tests\n",
    "unit test bundle identifier"
)
project = replace_once(
    project,
    "        PRODUCT_BUNDLE_IDENTIFIER: com.frizzle.sideinstaller.LiveActivity\n",
    "        PRODUCT_BUNDLE_IDENTIFIER: com.signetpaste.ios.LiveActivity\n",
    "Live Activity extension bundle identifier"
)

root_view = replace_once(
    root_view,
    "        case install, tools, about\n",
    "        case install, tools, about, signet\n",
    "RootView page enum"
)
root_view = replace_once(
    root_view,
    "            AboutView()\n"
    "                .tabItem { Label(L(\"About\"), systemImage: \"info.circle\") }\n"
    "                .tag(Page.about)\n",
    "            AboutView()\n"
    "                .tabItem { Label(L(\"About\"), systemImage: \"info.circle\") }\n"
    "                .tag(Page.about)\n"
    "            SignetView()\n"
    "                .tabItem { Label(\"Signet\", systemImage: \"signature\") }\n"
    "                .tag(Page.signet)\n",
    "RootView tab list"
)

plist = replace_once(
    plist,
    "<key>CFBundleDisplayName</key>\n\t<string>SideInstaller</string>",
    "<key>CFBundleDisplayName</key>\n\t<string>Signet Paste</string>",
    "display name"
)

project_path.write_text(project)
root_view_path.write_text(root_view)
plist_path.write_text(plist)
PY

echo "==> Building the integrated Signet Paste app"
cd "$SOURCE"
BUNDLE_ID="com.signetpaste.ios" \
OUTPUT="$WORK/Signet-Paste-unsigned.ipa" \
DERIVED_DATA="$WORK/DerivedData" \
REBUILD_RUST=1 \
MIN_IOS_SDK=27.1 \
bash scripts/build-ipa.sh

test -s "$WORK/Signet-Paste-unsigned.ipa"
unzip -t "$WORK/Signet-Paste-unsigned.ipa"
echo "==> Built: $WORK/Signet-Paste-unsigned.ipa"

#!/usr/bin/env bash
# 維護者用：建置判定工具的 macOS 執行檔，簽章、公證，並把版本與 SHA-256 寫進 scripts/replication。
#
#   DEVELOPER_ID=<憑證> NOTARY_PROFILE=<keychain 裡的名稱> scripts/release.sh <版本>
#
# 不發布。最後印出發布用的指令，由維護者執行。順序是先發布 release 並驗過，再合併這個改動：
# 合併到 main 就等於上架，執行檔要先在那裡。
set -euo pipefail
unset CDPATH  # 設了的話，cd 會多印一行路徑

version=${1:?用法：scripts/release.sh <版本>，例如 0.1.0}
: "${DEVELOPER_ID:?要設定 DEVELOPER_ID}" "${NOTARY_PROFILE:?要設定 NOTARY_PROFILE}"
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "版本要寫成 0.1.0 的樣子" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
source="$here/../ReplicationKit"
# 使用者的電腦用這個條件核對簽章，所以發布前先用同一個條件核對。
signer=$(sed -n "s/^SIGNER='\(.*\)'$/\1/p" "$here/replication")
[ -n "$signer" ] || { echo "在 scripts/replication 找不到 SIGNER" >&2; exit 1; }
[ -z "$(git -C "$source" status --porcelain .)" ] || { echo "ReplicationKit 有還沒 commit 的改動" >&2; exit 1; }

out=$(mktemp -d)
build=(swift build -c release --arch arm64 --arch x86_64 --product replication --package-path "$source" --scratch-path "$out/build")
"${build[@]}"
binary="$out/replication-macos"
cp "$("${build[@]}" --show-bin-path)/replication" "$binary"
# 一次查一種：有的版本的 lipo 一次給兩種會報錯。
for arch in arm64 x86_64; do lipo "$binary" -verify_arch "$arch" || { echo "執行檔沒有 $arch" >&2; exit 1; }; done

codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$binary"
ditto -c -k "$binary" "$binary.zip"
xcrun notarytool submit "$binary.zip" --keychain-profile "$NOTARY_PROFILE" --wait
codesign --verify --strict --check-notarization -R='notarized' "$binary"
codesign --verify --strict -R="$signer" "$binary" || { echo "簽章不符合 scripts/replication 的條件：DEVELOPER_ID 是不是別的團隊的？" >&2; exit 1; }

sha=$(shasum -a 256 "$binary" | cut -d' ' -f1)
sed -i '' -e "s/^VERSION=.*/VERSION=$version/" -e "s/^SHA256=.*/SHA256=$sha/" "$here/replication"

cat <<EOF

執行檔：$binary
SHA-256：$sha
scripts/replication 已更新。commit 並推送分支之後，發布：

  gh release create replication-v$version "$binary" --repo Academic-Toolkit/research-workflow \\
    --target <分支最新的 commit> --title "replication $version"
EOF

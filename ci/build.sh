#!/usr/bin/env bash
set -euo pipefail
root=$PWD
work=$(mktemp -d)
mkdir -p "$root/out"
out=$root/out
cd "$work"
sdk_url=https://downloads.immortalwrt.org/snapshots/targets/qualcommax/ipq60xx
get() { curl -fsSL --retry 4 --retry-all-errors --connect-timeout 20 --max-time 420 "$1" -o "$2"; }
get "$sdk_url/sha256sums" sums
read -r hash sdk < <(awk '/immortalwrt-sdk-qualcommax-ipq60xx_.*Linux-x86_64.tar.zst$/ {sub(/^\*/,"",$2); print $1,$2;exit}' sums)
[[ $sdk =~ ^immortalwrt-sdk-qualcommax-ipq60xx_[A-Za-z0-9._-]+\.tar\.zst$ && $hash =~ ^[a-f0-9]{64}$ ]]
echo "$hash  $sdk" > sdk.sum
cat > feeds.list <<'EOF'
packages immortalwrt/packages master
luci immortalwrt/luci master
vantage anothaDev/luci-theme-vantage HEAD
clashoo kenzok8/openwrt-clashoo HEAD
mosdns sbwml/luci-app-mosdns v5
EOF
while read -r name repo branch; do
  url=https://github.com/$repo.git
  rev=$(git ls-remote "$url" "$branch" | awk 'NR==1{print $1}')
  [[ $rev =~ ^[0-9a-f]{40}$ ]]
  echo "$name $repo $rev" >> "$out/sources.txt"
done < feeds.list
cat "$out/sources.txt"
if [[ "$FORCE" == false ]] && cmp -s "$root/state/sources.txt" "$out/sources.txt"; then
  echo 'No source changes' >> "$GITHUB_STEP_SUMMARY"
  exit 0
fi
echo 'changed=yes' >> "$GITHUB_OUTPUT"
echo "Downloading $sdk"
get "$sdk_url/$sdk" "$sdk"
sha256sum -c sdk.sum
cp sdk.sum "$out/"
mkdir sdk
tar --zstd -xf "$sdk" -C sdk --strip-components=1
cd sdk
mkdir -p feeds
grep -E '^src-git .*base ' feeds.conf.default > feeds.conf
cat feeds.conf
runbase=$(awk 'NR==1{print $NF}' feeds.conf)
[[ $runbase == *^* ]] || { echo "SDK base is not pinned"; exit 1; }
base_rev=${runbase##*^}
[[ $base_rev =~ ^[0-9a-f]{40}$ ]]
git init -q feeds/base
git -C feeds/base fetch -q --depth=1 https://github.com/immortalwrt/immortalwrt.git "$base_rev"
git -C feeds/base checkout -q --detach FETCH_HEAD
# Build the real CS-07 library, including headers, from the firmware recipe.
get 'https://raw.githubusercontent.com/pengyuw96/immortalwrt-jdcloud-cs-07/e4c16c8c787efb2fa81a46d8c510949e80204dd4/package/libs/libubox/Makefile' "$work/libubox.mk"
test "$(git hash-object "$work/libubox.mk")" = 7dbd5769882d0b58a9778a1831a374cabc0f90e5
cp "$work/libubox.mk" feeds/base/package/libs/libubox/Makefile
while read -r name repo rev; do
  echo "Fetching $repo at $rev"
  url=https://github.com/$repo.git
  git init -q "feeds/$name"
  git -C "feeds/$name" fetch -q --depth=1 "$url" "$rev"
  git -C "feeds/$name" checkout -q --detach FETCH_HEAD
  echo "src-git $name $url^$rev" >> feeds.conf
done < "$out/sources.txt"
pkgdir=feeds/packages/net/nlbwmon
test "$(awk -F:= '/^PKG_SOURCE_VERSION:=/{print $2}' "$pkgdir/Makefile")" = 29236be687927b0c81ee6e2642e7caa8787c4ad3
grep -qx 'PKG_RELEASE:=2' "$pkgdir/Makefile"
mkdir -p "$pkgdir/patches"
cp "$root/ci/101-account-missing-new.patch" "$pkgdir/patches/"
sed -i 's/^PKG_RELEASE:=2$/PKG_RELEASE:=3/' "$pkgdir/Makefile"
run() {
  echo "+ $*"
  "$@" > "$work/log" 2>&1 || { grep -iE 'error:|failed|no such file|not found|\*\*\*' "$work/log" | tail -30 || true; tail -20 "$work/log"; exit 1; }
}
run ./scripts/feeds update -i
run ./scripts/feeds install -p luci luci-base
while read -r feed pkg; do
  run ./scripts/feeds install -p "$feed" "$pkg"
  test -f "package/feeds/$feed/$pkg/Makefile"
done < "$root/ci/packages.txt"
cat > .config <<'EOF'
CONFIG_USE_APK=y
CONFIG_LUCI_LANG_zh_Hans=y
# CONFIG_LUCI_CSSTIDY is not set
# CONFIG_LUCI_SRCDIET is not set
# CONFIG_LUCI_UTMIN is not set
# CONFIG_ALL is not set
# CONFIG_ALL_NONSHARED is not set
# CONFIG_ALL_KMODS is not set
# CONFIG_AUTOREMOVE is not set
# CONFIG_SIGNED_PACKAGES is not set
# CONFIG_SIGN_EACH_PACKAGE is not set
EOF
while read -r feed pkg; do echo "CONFIG_PACKAGE_$pkg=m" >> .config;done < "$root/ci/packages.txt"
run make defconfig
grep -E 'CONFIG_(TARGET_ARCH_PACKAGES|USE_APK|LUCI_LANG_zh_Hans)=' .config
grep -qx 'CONFIG_TARGET_ARCH_PACKAGES="aarch64_cortex-a53"' .config
grep -qx 'CONFIG_USE_APK=y' .config
run make -j3 package/feeds/luci/luci-base/host/compile V=s NO_DEPS=1
while read -r feed pkg; do
  if [[ $pkg == luci-* ]]; then
    run make -j3 "package/feeds/$feed/$pkg/compile" V=s NO_DEPS=1 CONFIG_LUCI_CSSTIDY= CONFIG_LUCI_SRCDIET= CONFIG_LUCI_UTMIN=
  else
    # The target router already supplies kmod-nf-conntrack-netlink.
    # Build the user-space headers and libraries, not the SDK kernel.
    for lib in libubox libnl-tiny zlib; do
      run make -j3 "package/feeds/base/$lib/compile" V=s
    done
    run make -j3 "package/feeds/$feed/$pkg/compile" V=s NO_DEPS=1
  fi
  find bin/packages -type f -name "$pkg-[0-9]*.apk" -print -quit | grep .
done < "$root/ci/packages.txt"
find bin/packages -type f \( -name 'luci-app-*.apk' -o -name 'luci-theme-*.apk' -o -name 'luci-i18n-*-zh-cn-*.apk' -o -name 'nlbwmon-[0-9]*.apk' -o -name 'luci-lib-chartjs-*.apk' \) -exec cp -t "$out/" {} +
staging_dir/host/bin/apk adbdump --allow-untrusted "$out"/nlbwmon-*.apk > "$work/nlbwmon.meta"
head -22 "$work/nlbwmon.meta"
grep -qx '  arch: aarch64_cortex-a53' "$work/nlbwmon.meta"
for dep in libubox20261127 libnl-tiny1 kmod-nf-conntrack-netlink; do
  grep -qx "    - $dep" "$work/nlbwmon.meta"
done
cd "$out"
sha256sum *.apk > SHA256SUMS
cat SHA256SUMS

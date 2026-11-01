#!/usr/bin/env bash
# 合并两个上游 CN 域名集 → dist/cn-domain-max.mrs
#   1) MetaCubeX geosite cn           （cn_domain_full 原先用的那套，约 110k，缺 snssdk.com）
#   2) felixonmars dnsmasq-china-list （约 109k，独有 ~2.2k，含 snssdk.com / ctobsnssdk.com /
#                                      pangolin-dsp-toutiao* / panplayable-toutiao* / toutiaopage.com）
# 两套体量同级、交集 ~107k，没有哪一家单独更全，所以取并集去重（约 112k）。
#
# 用法: bash scripts/build-cn-domain-max.sh [mihomo 可执行文件路径]   # 默认 ./mihomo
# 产物: dist/cn-domain-max.mrs   （behavior: domain，行格式 +.<域> = 后缀匹配）
#
# 只合并域名集，不引入 ibytedtos.com / ipstatp.com —— 这两条与 TikTok 共用，
# 上游三家（geosite cn / ChinaMax / felixonmars）都故意不收，收进来会误伤 TikTok。
set -euo pipefail

MIHOMO=${1:-./mihomo}
OUT="dist/cn-domain-max.mrs"
TMP=".tmp/cn-domain-max"

GEOSITE_CN="https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/geosite/cn.list"
FELIX="https://raw.githubusercontent.com/felixonmars/dnsmasq-china-list/master/accelerated-domains.china.conf"

mkdir -p "$(dirname "$TMP")" "$(dirname "$OUT")"
trap 'rm -rf "$(dirname "$TMP")"' EXIT

echo "==== 下载上游 ===="
curl -fsSL "$GEOSITE_CN" -o "$TMP.geosite"
curl -fsSL "$FELIX"      -o "$TMP.felix"

# geosite cn.list：每行 "+.example.com"（无 keyword/属性条目；上游若改格式这里会静默丢行，靠下面条数校验兜底）
sed -n 's/^+\.\([A-Za-z0-9._-]\{1,\}\)$/\1/p'  "$TMP.geosite" >  "$TMP.txt"
G=$(wc -l < "$TMP.txt")

# felixonmars：每行 "server=/example.com/114.114.114.114"
sed -n 's#^server=/\([^/]\{1,\}\)/.*#\1#p'     "$TMP.felix"  >> "$TMP.txt"
F=$(( $(wc -l < "$TMP.txt") - G ))

# 归一化：转小写、去空白、去行尾点、丢非法行，然后去重排序，统一写成 "+.<域>" 后缀语义
tr 'A-Z' 'a-z' < "$TMP.txt" \
  | sed -e 's/[[:space:]]//g' -e 's/\.\{1,\}$//' \
  | grep -E '^[a-z0-9_-]+(\.[a-z0-9_-]+)*$' \
  | sort -u | sed 's/^/+./' > "$TMP.list"
N=$(wc -l < "$TMP.list")

echo "geosite cn: $G 条 / felixonmars: $F 条 / 合并去重: $N 条"

# 上游格式变了就早失败，别把空集/残集发出去
if [ "$G" -lt 90000 ] || [ "$F" -lt 90000 ] || [ "$N" -lt 105000 ]; then
  echo "ERROR: 条数异常（geosite=$G felix=$F merged=$N），上游可能改格式，中止" >&2
  exit 1
fi
grep -qx '+\.snssdk.com' "$TMP.list" || { echo "ERROR: 合并结果缺 +.snssdk.com" >&2; exit 1; }

"$MIHOMO" convert-ruleset domain text "$TMP.list" "$OUT"
echo "产物: $OUT  $(stat -c %s "$OUT") bytes / $N 条"

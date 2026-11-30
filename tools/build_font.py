#!/usr/bin/env python3
"""中文字型子集化：只把「遊戲真的用到的字」從 Noto Sans TC 抽出來，打包成一個小字型檔。

為什麼：完整的 Noto Sans TC 一個字重就 17 MB，網頁版載入會慢很多；介面只用到一兩百個字。
代價：之後在介面加了新的中文字，要重跑這支程式，不然新字會顯示成方框。

用法（在專案根目錄）：
    python3 tools/build_font.py            重新產生 assets/fonts/NotoSansTC-Bold-subset.otf
    python3 tools/build_font.py --check    只檢查現有子集有沒有缺字（CI 與交付前跑這個）
    python3 tools/build_font.py --list     列出目前會收進去的字

需要：pip install fonttools
來源字型：Noto Sans CJK TC Bold（SIL Open Font License 1.1，可商用、可內嵌、可子集化）。
預設從 GitHub 下載到 ~/.cache/plpl-fonts/；也可以用 --source 指定本機檔案。

會掃哪些字：scripts/*.gd 的字串常值（註解不算）＋ scenes/*.tscn 全部內容，取其中的非 ASCII 字，
再加上一小組常用全形標點（改文案時換個標點不用重跑）。英文與數字用 Godot 內建字型，不在這裡。
"""
import argparse
import glob
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "fonts", "NotoSansTC-Bold-subset.otf")
SOURCE_URL = ("https://raw.githubusercontent.com/notofonts/noto-cjk/main/"
              "Sans/OTF/TraditionalChinese/NotoSansCJKtc-Bold.otf")
CACHE = os.path.join(os.path.expanduser("~"), ".cache", "plpl-fonts", "NotoSansCJKtc-Bold.otf")

# 常用全形標點與符號：就算目前文案沒用到也先收，換標點不必重跑
EXTRA = "，。、；：！？「」『』（）《》〈〉…—–·％＋－×÷→←↑↓～"


def gd_strings(src):
    """抽出 GDScript 原始碼裡所有字串常值的內容（跳過 # 註解）。"""
    out = []
    i, n = 0, len(src)
    while i < n:
        ch = src[i]
        if ch == "#":
            j = src.find("\n", i)
            i = n if j < 0 else j
            continue
        if ch in "\"'":
            quote = ch * 3 if src.startswith(ch * 3, i) else ch
            i += len(quote)
            buf = []
            while i < n and not src.startswith(quote, i):
                if src[i] == "\\" and i + 1 < n:
                    buf.append(src[i:i + 2])
                    i += 2
                    continue
                buf.append(src[i])
                i += 1
            i += len(quote)
            out.append("".join(buf))
            continue
        i += 1
    return out


def needed_chars():
    """回傳 {字: 第一次出現的檔案}，只含非 ASCII、非空白、非控制字元。"""
    found = {}

    def add(text, where):
        for c in text:
            if ord(c) < 0x80 or c.isspace() or ord(c) == 0xFEFF:
                continue
            found.setdefault(c, where)

    for path in sorted(glob.glob(os.path.join(ROOT, "scripts", "*.gd"))):
        with open(path, encoding="utf-8") as f:
            for s in gd_strings(f.read()):
                add(s, os.path.relpath(path, ROOT))
    for path in sorted(glob.glob(os.path.join(ROOT, "scenes", "*.tscn"))):
        with open(path, encoding="utf-8") as f:
            add(f.read(), os.path.relpath(path, ROOT))
    add(EXTRA, "(常用標點)")
    return found


def source_font(path):
    if path:
        return path
    if not os.path.exists(CACHE):
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        print("下載來源字型 …", SOURCE_URL)
        urllib.request.urlretrieve(SOURCE_URL, CACHE)
    return CACHE


def covered(font_path):
    from fontTools.ttLib import TTFont
    font = TTFont(font_path, lazy=True)
    return set(font.getBestCmap().keys())


def check():
    need = needed_chars()
    if not os.path.exists(OUT):
        print("缺字型檔：", os.path.relpath(OUT, ROOT), "→ 請執行 python3 tools/build_font.py")
        return 1
    have = covered(OUT)
    missing = {c: w for c, w in need.items() if ord(c) not in have}
    if missing:
        print("字型缺字（會顯示成方框）：")
        for c, w in sorted(missing.items()):
            print("  %s  U+%04X  出現在 %s" % (c, ord(c), w))
        print("→ 請執行 python3 tools/build_font.py 重新產生字型，再把 assets/fonts/ 一起 commit")
        return 1
    print("字型檢查通過：介面用到 %d 個非 ASCII 字，子集字型全部都有（共 %d 字，%.0f KB）"
          % (len(need), len(have), os.path.getsize(OUT) / 1024.0))
    return 0


def build(src):
    from fontTools import subset
    need = needed_chars()
    src = source_font(src)
    src_have = covered(src)
    absent = sorted(c for c in need if ord(c) not in src_have)
    if absent:
        print("來源字型本身就沒有這些字（請換字或換字型）：", " ".join(absent))
        return 1
    opts = subset.Options()
    opts.layout_features = []            # 介面不需要 OpenType 排版特性（直排、異體字…）
    opts.hinting = False
    opts.desubroutinize = True
    opts.notdef_outline = True
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6, 7, 13, 14]   # 保留版權、商標與授權聲明（OFL 要求）
    opts.name_languages = [0x409]
    opts.drop_tables += ["vhea", "vmtx", "VORG", "BASE", "DSIG"]
    from fontTools.ttLib import TTFont
    font = TTFont(src)
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=[ord(c) for c in need])
    sub.subset(font)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    font.save(OUT)
    print("已產生 %s：%d 個字，%.0f KB" % (os.path.relpath(OUT, ROOT), len(need), os.path.getsize(OUT) / 1024.0))
    return check()


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--check", action="store_true", help="只檢查有沒有缺字，不產生檔案")
    ap.add_argument("--list", action="store_true", help="列出會收進去的字")
    ap.add_argument("--source", default="", help="來源字型檔（預設自動下載 Noto Sans CJK TC Bold）")
    args = ap.parse_args()
    if args.list:
        need = needed_chars()
        print("".join(sorted(need)))
        print("共 %d 字" % len(need))
        return 0
    if args.check:
        return check()
    return build(args.source)


if __name__ == "__main__":
    sys.exit(main())

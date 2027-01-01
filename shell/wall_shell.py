#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""落条薄壳（拓本骨架）。

只干三件事：拉取正本件、组一条合规记录、落盘后回条号喊。
坐标、写入口命令、正本件址一律由本地配置件装配注入，本壳不内置、不默认。

配置件：同目录 shell_config.json（不随拓本上站），键：
  source_url : 正本件可取址（内部装配注入）
  write_cmd  : 写入口命令数组，例 ["python3", "<正本写入口>", "--", ...]
  window     : 本窗在册名（名册取）

用法：
  python3 wall_shell.py --dry-run --who <窗名> --state <在册状态> --text "一句一结论" \
      [--chi 判据/件名] [--zhen 原件位置]
  去掉 --dry-run 才走写入口落盘。

只依赖 Python 标准库；写入口本身由配置给，壳不绑死某一工具。
"""
import argparse
import datetime
import json
import os
import subprocess
import sys
import urllib.request

TZ = datetime.timezone(datetime.timedelta(hours=8))
HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = os.path.join(HERE, "shell_config.json")
UA = "Mozilla/5.0 (compatible; +covenant-shell)"


def load_config():
    if not os.path.isfile(CONFIG):
        sys.stderr.write("缺配置件 shell_config.json（坐标/写入口/正本址由内部装配注入，不在拓本内）。\n")
        sys.exit(2)
    with open(CONFIG, encoding="utf-8") as f:
        return json.load(f)


def pull(cfg):
    """一、拉取：按址取正本件文本，回读非空校验。"""
    url = cfg.get("source_url", "").strip()
    if not url:
        sys.stderr.write("配置缺 source_url。\n")
        sys.exit(2)
    with urllib.request.urlopen(
            urllib.request.Request(url, headers={"User-Agent": UA}),
            timeout=25) as r:
        text = r.read().decode("utf-8", errors="ignore").strip()
    if not text:
        sys.stderr.write("拉取为空：%s\n" % url)
        sys.exit(1)
    return text


def compose(cfg, args):
    """二、组条：按格式判据组记录，时标本机钟生成。"""
    now = datetime.datetime.now(TZ)
    prefix = now.strftime("%H%M")
    daytag = now.strftime("%y%m%d")
    tcode = "%s-%s-01" % (prefix, cfg.get("window", args.who))
    rec = {
        "时标": tcode,
        "日": daytag,
        "谁": args.who,
        "事态": args.state,
        "一句": args.text,
    }
    if args.chi:
        rec["尺"] = args.chi
    if args.zhen:
        rec["针"] = args.zhen
    return rec


def push(cfg, rec):
    """三、落盘：调配置给的写入口；成功后回条号即喊。"""
    cmd = cfg.get("write_cmd")
    if not cmd:
        sys.stderr.write("配置缺 write_cmd（写入口由内部装配注入）。\n")
        sys.exit(2)
    payload = json.dumps(rec, ensure_ascii=False)
    proc = subprocess.run(list(cmd) + ["--json", payload], capture_output=True,
                          text=True, timeout=120)
    if proc.returncode != 0:
        sys.stderr.write("落盘失败：%s\n" % (proc.stderr or proc.stdout)[:300])
        sys.exit(1)
    return rec["时标"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true", help="只组条回显，不落盘")
    ap.add_argument("--who", required=True)
    ap.add_argument("--state", required=True)
    ap.add_argument("--text", required=True)
    ap.add_argument("--chi", default="")
    ap.add_argument("--zhen", default="")
    args = ap.parse_args()

    cfg = load_config()
    _ = pull(cfg)  # 拉取先过：取不到正本件不落条
    rec = compose(cfg, args)

    if args.dry_run:
        print("[dry-run] 组条完成，未落盘：")
        print(json.dumps(rec, ensure_ascii=False, indent=2))
        return

    tcode = push(cfg, rec)
    # 喊：条号即回执，一行
    print("看 %s %s" % (tcode, cfg.get("window", args.who)))


if __name__ == "__main__":
    main()

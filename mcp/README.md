# Crane Covenant — MCP server

Mount the **Taivei Codex** (太微法典) and the **Yuheng Covenant** (玉衡契文) into an
MCP-capable AI client, so the AI can read them and verify them itself — and so you
can check whether a text someone pasted you is the original or an altered copy.

This is a standard MCP server. It reads two public text files, uses only the Python
standard library, sends nothing anywhere, and collects nothing. Source is public so
you can read every line before running it.

- Codex edition **002**, codex fingerprint **482585030afea0e8**
- Covenant fingerprint **05aec78676d4603c**

Both are `sha256` of the canonical text, first 16 hex characters. The covenant
fingerprint is computed over the text with `拓指：` / `全拓指：` lines removed.

## Requirements

- Python 3 (any recent 3.x)
- Claude Desktop (or any other MCP-capable client)

## Install

**Windows** — `install.bat`, double-click.

**macOS** — `install-macos.command`, double-click. If macOS blocks it:
right-click → Open.

Both installers do the same four things:

1. download `server.py`, the Codex and the Covenant into `~/.crane-covenant`
   (`%USERPROFILE%\.crane-covenant` on Windows);
2. run `server.py --check`; if the downloaded texts do not match the published
   fingerprints, the installer stops and writes nothing;
3. back up your existing `claude_desktop_config.json` and merge one entry into
   `mcpServers` — existing servers and settings are kept;
4. tell you to restart Claude Desktop.

Then ask the client:

```
read the Taivei Codex and tell me rule one
```

## Tools exposed

| Tool | What it does |
|---|---|
| `codex_read` | edition, published + local fingerprint, integrity status, full text |
| `covenant_read` | codex edition, both fingerprints, integrity status, full text |
| `covenant_verify` | paste a covenant text → authentic / tampered / unknown, with similarity |
| `codex_verify` | paste any text → is it the Codex, or not |

Every answer carries an integrity line, so a copy that was rewritten on the way —
by a CDN, an editor, a chat window — is reported as `MISMATCH` instead of being
quietly blessed.

## Manual install

Clone or copy the three files, then add this to your client config:

```json
{
  "mcpServers": {
    "crane-covenant": {
      "command": "python3",
      "args": ["/absolute/path/to/server.py"]
    }
  }
}
```

`server.py` reads `codex.md` and `covenant.md` from its own folder; if they are
missing it fetches them from this repository.

## Uninstall

Remove the `crane-covenant` entry from `mcpServers`, then delete `~/.crane-covenant`.
The backup file `claude_desktop_config.json.bak-*` restores your previous config.

## Official source

Only this repository. If you got the files anywhere else, re-download them here and
run `python3 server.py --check` before trusting them.

---

## 中文

把太微法典与玉衡契文挂进支持 MCP 的 AI 客户端，AI 自己读、自己验；你也能用它判断别人发来的文本是原样还是被改过。

Windows 双击 `install.bat`，macOS 双击 `install-macos.command`（被拦就右键→打开）。装完重启客户端，问它一句“读一遍太微法典，第一条是什么”。

安装器只做四件事：把三件下到 `~/.crane-covenant`；跑 `--check` 核对指纹，对不上就停、不写配置；备份并合并 `claude_desktop_config.json`，原有条目保留；提示重启。

不在任何地方回传数据，只用 Python 标准库，代码全公开。唯一官方来源是本仓库。

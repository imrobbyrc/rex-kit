# rex-kit

Semua plugin [Rex](https://rex.ec) di satu file Lua. Install ulang laptop = 3 langkah.

| Key | Fungsi |
|---|---|
| `→` | Terima saran command dari history (+ snippet polos). Gak match / bukan shell → lolos normal (vim/fzf aman). Jalan juga di pane **ssh** (sumber = history lokal Mac). |
| `alt+h` | Picker 200 command terakhir dari history, diketik ke pane fokus. |
| `ctrl+alt+s` | SSH picker — host dari `~/.ssh/config`, session per host, window idempotent. |
| `ctrl+alt+f` | SFTP picker — sama, buka `sftp <host>` numpang session host. |
| `ctrl+alt+p` | Snippet picker — paste command dari `snippets.lua`; `{var}` = placeholder ditanya sekali, disuntik ke semua tempat. |

`snippets.lua` = library per-stack (Django + gunicorn + caddy + crowdsec + grafana + uv venv), dibaca ulang tiap picker dibuka — edit kapan saja tanpa reload.

## Install

```bash
# 1. file
cp kit.lua ~/.config/rex/
cp snippets.lua ~/.config/rex/

# 2. ~/.config/rex/init.lua
echo 'require("kit")' >> ~/.config/rex/init.lua

# 3. ~/.zshrc (preview abu-abu + history live)
cat >> ~/.zshrc <<'EOF'
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'
setopt INC_APPEND_HISTORY SHARE_HISTORY
EOF
```

Linux (server gak perlu apa-apa — kit jalan dari Mac; zsh lokal di Linux: `git clone https://github.com/zsh-users/zsh-autosuggestions ~/.zsh/zsh-autosuggestions` + source path-nya).

## Catatan

- Preview abu-abu itu kerja plugin zsh (shell level); kit nyumbang accept-on-right + picker di level terminal.
- Lua 5.1 quirk dipegang di dalam kit: `io.read("*a")`, `rex.call` butuh `args` nested, `rex.ui.pick` jangan dibungkus pcall.

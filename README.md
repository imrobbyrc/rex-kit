# rex-kit

Semua plugin [Rex](https://rex.ec) di satu file Lua. Install ulang laptop = 3 langkah.

| Key | Fungsi |
|---|---|
| `→` | Terima saran command dari history (+ snippet polos). Gak match / bukan shell → lolos normal (vim/fzf aman). Jalan juga di pane **ssh** (sumber = history lokal Mac). |
| `alt+h` | Picker 200 command terakhir dari history, diketik ke pane fokus. |
| `ctrl+alt+s` | SSH picker — host dari `~/.ssh/config`, session per host, window idempotent. Item paling atas = **＋ Tambah host baru**: tanya alias/hostname/user/port → append ke config → langsung bisa dikonek (ssh & sftp sama-sama dapat). |
| `ctrl+alt+f` | SFTP picker — sama, buka `sftp <host>` numpang session host. |
| `ctrl+alt+p` | Snippet picker — paste command dari `snippets.lua`; `{var}` = placeholder ditanya sekali, disuntik ke semua tempat. |
| `ctrl+alt+n` | Simpan command terakhir di history jadi snippet baru (judul ditanya, duplikat di-skip). |
| `ctrl+alt+x` | **Debug triage** — pick host yang bermasalah → 4 window sekaligus: `htop`, `journalctl -u gunicorn -f`, `journalctl -u caddy -f`, `systemctl status gunicorn caddy`. Checklist server down sekali tombol; command read-only, di-tik otomatis abis ssh konek. |
| `ctrl+alt+o` | Project launcher — pick repo git di `~/Development`, buka window shell `cwd` ke project-nya. Session per project, idempotent. |

`snippets.lua` = library per-stack (Django + gunicorn + caddy + crowdsec + grafana + uv venv), dibaca ulang tiap picker dibuka — edit kapan saja tanpa reload.

Safety: picker/insert gak jalan pas TUI fullscreen kebuka (vim/fzf/less — dideteksi dari mode terminal `cursor_keys`/`1049`), jadi teks gak nyelip ke aplikasi lain. Host SSH/SFTP yang sering dipake otomatis nongol paling atas (recents, maks 20, `~/.config/rex/ssh_recents.txt`).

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

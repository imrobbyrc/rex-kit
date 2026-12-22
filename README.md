## Install

```bash
git clone https://github.com/imrobbyrc/rex-kit.git
cd rex-kit
bash install.sh        # copy kit.lua + snippets.lua ke ~/.config/rex
```

Restart Rex. Update = `git pull` + `bash install.sh` lagi.

Catatan dev: repo ini sendiri tinggal di `~/Development/macOS/rex-kit`;
`~/.config/rex/kit.lua` & `snippets.lua` = symlink ke sini (edit langsung
di repo, gak perlu install ulang).

# rex-kit

Semua plugin [Rex](https://rex.ec) di satu file Lua. Install ulang laptop = 3 langkah.

| Key | Fungsi |
|---|---|
| `→` | Terima saran command dari history (+ snippet polos). Gak match / bukan shell → lolos normal (vim/fzf aman). Jalan juga di pane **ssh** (sumber = history lokal Mac). |
| `alt+h` | Picker 200 command terakhir dari history, diketik ke pane fokus. |
| `ctrl+alt+l` | SSH picker — host dari `~/.ssh/config`, session per host, window idempotent. Item paling atas = **🔍 Cari log** — journalctl gunicorn+caddy dengan pola (500, 502, Traceback) + rentang jam (`--since`/`--until`), hasil 100 baris terakhir di window sendiri. Lalu **SFTP: pilih host…** (satu picker buat semua — cari log, sftp, tambah host) lalu **＋ Tambah host baru**: tanya alias/hostname/user/port → append ke config → langsung bisa dikonek (ssh & sftp sama-sama dapat). |
| `ctrl+alt+d` | **🐞 Debug server…** — host → kelompok command (🐍 Django/Gunicorn, 🌐 Caddy, 🥊 Crowdsec, 📊 Vitals, 🩺 semua), picker bisa difilter. |
| `ctrl+alt+p` | Snippet picker — paste command dari `snippets.lua`; `{var}` = placeholder ditanya sekali, disuntik ke semua tempat. |
| `ctrl+alt+n` | Simpan command terakhir di history jadi snippet baru (judul ditanya, duplikat di-skip). |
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

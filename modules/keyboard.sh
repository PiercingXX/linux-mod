# shellcheck shell=bash
# GitHub.com/PiercingXX
# Keyboard layout: asked first thing, applied system-wide (TTY + X11 default),
# live in the running session when one is detectable, and written into the
# piercing-dots WM configs after apply_dots (they ship hard-coded Colemak).
#
# Piercing Num comes from github.com/PiercingXX/piercing-keyboard-layout. Its
# system-wide route is keyd (evdev remap: TTY, login screen, every session),
# so the sessions themselves stay on plain us. Without keyd it falls back to
# the xkb layout in each desktop and the TTY stays QWERTY.

PIERCING_KEYBOARD_REPO="https://github.com/PiercingXX/piercing-keyboard-layout.git"

# label|xkb layout|xkb variant|tty keymap (blank: work it out from the layout)
KB_TOP=(
    "Colemak|us|colemak|colemak"
    "Piercing Num|piercing-num||us"
    "Norman|us|norman|"
    "Dvorak|us|dvorak|dvorak"
    "QWERTY|us||us"
)

# Used only when the xkb registry is missing and can't be installed
KB_FALLBACK=(
    "English (Colemak-DH)|us|colemak_dh|colemak"
    "English (UK)|gb||uk"
    "English (UK, Colemak)|gb|colemak|"
    "English (UK, Dvorak)|gb|dvorak|dvorak-uk"
    "English (US, intl., with dead keys)|us|intl|"
    "English (programmer Dvorak)|us|dvp|dvorak-programmer"
    "French|fr||fr"
    "German|de||de"
    "Italian|it||it"
    "Portuguese|pt||pt-latin1"
    "Portuguese (Brazil)|br||br-abnt2"
    "Spanish|es||es"
    "Spanish (Latin American)|latam||la-latin1"
    "Swedish|se||sv-latin1"
)

KB_CHOSEN=0          # 1 once a layout is picked (prompt or --keyboard)
KB_LABEL=""
KB_LAYOUT=""         # what was picked
KB_VARIANT=""
KB_KEYMAP=""
KB_SESSION_LAYOUT="" # what the WM configs / live session get (us when keyd remaps)
KB_SESSION_VARIANT=""

declare -A _KB_ROWS=()
_KB_LABELS=()

_kb_add_row() {
    local label="$1" rest="$2" l v
    # Two registry entries can share a description; the codes tell them apart
    if [ -n "${_KB_ROWS[$label]+x}" ]; then
        IFS='|' read -r l v _ <<< "$rest"
        label="$label [$l${v:+:$v}]"
    fi
    _KB_ROWS[$label]="$rest"
    _KB_LABELS+=("$label")
}

_kb_registry() {
    local f
    for f in /usr/share/X11/xkb/rules/evdev.lst /usr/share/X11/xkb/rules/base.lst; do
        [ -r "$f" ] && { echo "$f"; return 0; }
    done
    return 1
}

# Every layout and variant the system knows, as "label|layout|variant|",
# minus the five pinned to the top, sorted by label
_kb_registry_rows() {
    local lst="$1"
    awk '
        /^! layout/  { s = "l"; next }
        /^! variant/ { s = "v"; next }
        /^!/         { s = ""; next }
        s == "l" && NF >= 2 {
            code = $1; sub(/^[ \t]*[^ \t]+[ \t]+/, "")
            if (code == "us" || code == "custom") next
            print $0 "|" code "||"
        }
        s == "v" && NF >= 3 {
            var = $1; lay = $2; sub(/:$/, "", lay)
            sub(/^[ \t]*[^ \t]+[ \t]+[^ \t]+[ \t]+/, "")
            if (lay == "us" && (var == "colemak" || var == "norman" || var == "dvorak")) next
            print $0 "|" lay "|" var "|"
        }
    ' "$lst" | LC_ALL=C sort -f -t'|' -k1,1
}

keyboard_catalog() {
    _KB_ROWS=()
    _KB_LABELS=()
    local row lst
    for row in "${KB_TOP[@]}"; do _kb_add_row "${row%%|*}" "${row#*|}"; done

    if ! lst=$(_kb_registry) && [ "${DRY_RUN:-0}" -eq 0 ]; then
        pkg_install_quiet xkeyboard-config || pkg_install_quiet xkb-data || true
        lst=$(_kb_registry) || lst=""
    fi
    if [ -n "$lst" ]; then
        while IFS= read -r row; do
            [ -n "$row" ] && _kb_add_row "${row%%|*}" "${row#*|}"
        done < <(_kb_registry_rows "$lst")
    else
        for row in "${KB_FALLBACK[@]}"; do _kb_add_row "${row%%|*}" "${row#*|}"; done
    fi
}

_kb_select() {
    local label="$1" rest
    rest="${_KB_ROWS[$label]-}"
    [ -n "$rest" ] || return 1
    KB_LABEL="$label"
    IFS='|' read -r KB_LAYOUT KB_VARIANT KB_KEYMAP <<< "$rest"
    KB_CHOSEN=1
}

# The very first question. Esc keeps whatever the system has (and the old
# behavior: piercing-dots applies Colemak).
keyboard_prompt() {
    keyboard_catalog
    ui_screen "keyboard layout first · everything after this types in it"
    local pick
    pick=$(ui_choose_filter "keyboard layout  ·  enter keeps Colemak  ·  type to filter" "${_KB_LABELS[@]}") || pick=""
    if [ -z "$pick" ] || ! _kb_select "$pick"; then
        say "No layout picked; leaving the keyboard as it is."
        return 1
    fi
    ok "Keyboard layout: $KB_LABEL"
}

# --keyboard colemak | piercing-num | norman | dvorak | qwerty | layout[:variant]
keyboard_from_flag() {
    local raw layout variant row
    raw=$(echo "$1" | tr '[:upper:]' '[:lower:]')
    case "$raw" in
        colemak)                         _kb_select_top "Colemak" ;;
        piercing|piercing-num|piercingnum|piercing_num) _kb_select_top "Piercing Num" ;;
        norman)                          _kb_select_top "Norman" ;;
        dvorak)                          _kb_select_top "Dvorak" ;;
        qwerty|us)                       _kb_select_top "QWERTY" ;;
        *)
            layout="${raw%%[:+(]*}"
            variant=""
            [[ "$raw" == *[:+]* ]] && variant="${raw#*[:+]}"
            if ! [[ "$layout" =~ ^[a-z][a-z0-9_-]{1,23}$ ]] || { [ -n "$variant" ] && ! [[ "$variant" =~ ^[a-z0-9_-]+$ ]]; }; then
                warn "Unknown --keyboard value: $1 (leaving the keyboard alone)"
                return 1
            fi
            for row in "${KB_TOP[@]}"; do
                if [ "$(cut -d'|' -f2,3 <<< "$row")" = "$layout|$variant" ]; then
                    _kb_select_top "${row%%|*}"; return
                fi
            done
            KB_LABEL="$layout${variant:+ ($variant)}"
            KB_LAYOUT="$layout"; KB_VARIANT="$variant"; KB_KEYMAP=""
            KB_CHOSEN=1 ;;
    esac
}

_kb_select_top() {
    local row
    for row in "${KB_TOP[@]}"; do
        [ "${row%%|*}" = "$1" ] || continue
        KB_LABEL="$1"
        IFS='|' read -r _ KB_LAYOUT KB_VARIANT KB_KEYMAP <<< "$row"
        KB_CHOSEN=1
        return 0
    done
    return 1
}

# ---------------------------------------------------------------------------
# TTY keymap
# ---------------------------------------------------------------------------
_kb_keymap_exists() {
    [ -n "$1" ] || return 1
    if command_exists localectl && [ "$INIT" = systemd ] \
        && localectl list-keymaps 2>/dev/null | grep -qx "$1"; then
        return 0
    fi
    find /usr/share/kbd/keymaps /usr/lib/kbd/keymaps /lib/kbd/keymaps /usr/share/keymaps \
        -name "$1.map*" 2>/dev/null | grep -q .
}

# Best console keymap for an xkb layout/variant; us when nothing matches
_kb_tty_keymap() {
    local layout="$1" variant="$2" given="$3" km base="$1"
    [ "$layout" = gb ] && base="uk"
    for km in "$given" ${variant:+"$base-$variant"} ${variant:+"$variant-$base"}; do
        _kb_keymap_exists "$km" && { echo "$km"; return 0; }
    done
    if [ "$layout" = us ] && [ -n "$variant" ] && _kb_keymap_exists "$variant"; then
        echo "$variant"; return 0
    fi
    # A variant without its own console map still gets the base layout
    _kb_keymap_exists "$base" && { echo "$base"; return 0; }
    echo "us"
}

# ---------------------------------------------------------------------------
# System default: TTY + X11, across systemd / Debian / Void / OpenRC / runit
# ---------------------------------------------------------------------------
_kb_set_kv() { # _kb_set_kv file key value [quote]
    local file="$1" key="$2" value="$3" q="${4:-}"
    if [ -f "$file" ] && grep -qE "^${key}=" "$file"; then
        sudo sed -i "s|^${key}=.*|${key}=${q}${value}${q}|" "$file"
    else
        echo "${key}=${q}${value}${q}" | sudo tee -a "$file" >/dev/null
    fi
}

keyboard_set_system() {
    local layout="$1" variant="$2" keymap="$3" persisted=0

    say "System keyboard: TTY=$keymap, X11=$layout${variant:+/$variant}"

    # Live console, only when actually sitting on a VT
    if command_exists loadkeys && [[ "$(tty 2>/dev/null)" == /dev/tty[0-9]* ]]; then
        sudo loadkeys "$keymap" >/dev/null 2>&1 || say "loadkeys could not apply $keymap right now."
    fi

    if command_exists localectl && [ "$INIT" = systemd ]; then
        if _kb_keymap_exists "$keymap"; then
            sudo localectl --no-convert set-keymap "$keymap" && persisted=1
        fi
        sudo localectl --no-convert set-x11-keymap "$layout" "" "$variant" \
            || warn "localectl could not set the X11 keymap to $layout${variant:+ $variant}."
    elif [ -d /etc/X11 ]; then
        sudo mkdir -p /etc/X11/xorg.conf.d
        sudo tee /etc/X11/xorg.conf.d/00-keyboard.conf >/dev/null <<EOF
# Written by linux-mod
Section "InputClass"
        Identifier "system-keyboard"
        MatchIsKeyboard "on"
        Option "XkbLayout" "$layout"
        Option "XkbVariant" "$variant"
EndSection
EOF
    fi

    # Debian/Ubuntu: console-setup builds the console map from these too
    if [ -f /etc/default/keyboard ]; then
        _kb_set_kv /etc/default/keyboard XKBLAYOUT "$layout" '"'
        _kb_set_kv /etc/default/keyboard XKBVARIANT "$variant" '"'
        persisted=1
        command_exists setupcon && { sudo setupcon >/dev/null 2>&1 || true; }
    fi
    if [ "$DISTRO" = void ] && [ -f /etc/rc.conf ]; then
        _kb_set_kv /etc/rc.conf KEYMAP "$keymap"
        persisted=1
    fi
    if [ -f /etc/conf.d/keymaps ]; then
        _kb_set_kv /etc/conf.d/keymaps keymap "$keymap" '"'
        persisted=1
    fi
    # Keep vconsole.conf in sync; create it only when nothing else stuck
    if [ -f /etc/vconsole.conf ] || [ "$persisted" -eq 0 ]; then
        _kb_set_kv /etc/vconsole.conf KEYMAP "$keymap"
    fi
}

# A Piercing keyd remap left behind would sit under any other layout
_kb_retire_piercing_keyd() {
    [ -f /etc/keyd/default.conf ] && grep -qi '^# Piercing' /etc/keyd/default.conf || return 0
    say "Turning off the Piercing keyd remap (kept as /etc/keyd/default.conf.off)."
    sudo mv -f /etc/keyd/default.conf /etc/keyd/default.conf.off
    sudo keyd reload >/dev/null 2>&1 || sudo keyd.rvaiya reload >/dev/null 2>&1 || true
}

# ---------------------------------------------------------------------------
# Piercing Num: xkb files for the user, keyd for the whole system
# ---------------------------------------------------------------------------
_kb_have_keyd() { command_exists keyd || command_exists keyd.rvaiya; }

_kb_piercing_setup() {
    local layout="$1" tmp src
    if [ "$DRY_RUN" -eq 1 ]; then
        dry "install $layout (piercing-keyboard-layout) to ~/.config/xkb"
        dry "install keyd + /etc/keyd/default.conf ($layout system-wide); sessions stay on plain us"
        KB_SESSION_LAYOUT="us"; KB_SESSION_VARIANT=""
        return 0
    fi

    tmp=$(mktemp -d)
    if ! with_spin "Fetching piercing-keyboard-layout..." \
        git clone --depth 1 -q "$PIERCING_KEYBOARD_REPO" "$tmp/kb"; then
        command rm -rf "$tmp"
        warn "Could not clone piercing-keyboard-layout; keyboard left as it was."
        return 1
    fi
    src="$tmp/kb/$layout/linux"

    # User-level xkb copy: lets the settings menu switch to it later
    bash "$src/install.sh" >/dev/null 2>&1 || warn "$layout xkb install reported errors."

    _kb_have_keyd || pkg_install_quiet keyd || true
    if _kb_have_keyd; then
        svc_enable keyd >/dev/null 2>&1 || true
        if bash "$src/keyd/install.sh" >/dev/null 2>&1; then
            ok "keyd maps $layout system-wide (TTY, login screen, every session)."
            KB_SESSION_LAYOUT="us"; KB_SESSION_VARIANT=""
            command rm -rf "$tmp"
            return 0
        fi
        # Half-installed keyd config would remap on top of the xkb fallback
        [ -f /etc/keyd/default.conf ] && sudo mv -f /etc/keyd/default.conf /etc/keyd/default.conf.off
        warn "keyd setup for $layout failed; using the xkb layout instead."
    else
        warn "keyd isn't available here; $layout runs as an xkb layout in each desktop and the TTY stays QWERTY."
    fi

    # xkb fallback: a system copy of the symbols means plain setxkbmap,
    # localectl, GNOME and the compositors all find it without -I
    if [ -d /usr/share/X11/xkb/symbols ]; then
        sudo install -m 644 "$src/xkb/symbols/$layout" "/usr/share/X11/xkb/symbols/$layout"
    fi
    KB_SESSION_LAYOUT="$layout"; KB_SESSION_VARIANT=""
    command rm -rf "$tmp"
}

# ---------------------------------------------------------------------------
# Live session (best effort; the configs below make it stick)
# ---------------------------------------------------------------------------
_kb_apply_live() {
    local layout="$1" variant="$2"
    if [ "$DRY_RUN" -eq 1 ]; then
        dry "switch the running session to $layout${variant:+ ($variant)} if one is detectable"
        return 0
    fi
    if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command_exists hyprctl; then
        hyprctl keyword input:kb_layout "$layout" >/dev/null 2>&1
        hyprctl keyword input:kb_variant "$variant" >/dev/null 2>&1
    elif [ -n "${SWAYSOCK:-}" ] && command_exists swaymsg; then
        swaymsg "input type:keyboard xkb_layout $layout" >/dev/null 2>&1
        swaymsg "input type:keyboard xkb_variant \"$variant\"" >/dev/null 2>&1
    elif [[ "${XDG_CURRENT_DESKTOP:-}" == *GNOME* ]] && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command_exists gsettings; then
        gsettings set org.gnome.desktop.input-sources sources "[('xkb', '$layout${variant:++$variant}')]" 2>/dev/null
    elif [ -n "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ] && command_exists setxkbmap; then
        setxkbmap -layout "$layout" ${variant:+-variant "$variant"} 2>/dev/null
    fi
    return 0
}

# ---------------------------------------------------------------------------
# piercing-dots WM configs ship us/colemak; rewrite them to the pick.
# Runs after every apply_dots so a rice update doesn't put Colemak back.
# ---------------------------------------------------------------------------
keyboard_patch_dots() {
    [ "$KB_CHOSEN" -eq 1 ] || return 0
    local L="$KB_SESSION_LAYOUT" V="$KB_SESSION_VARIANT" c="$HOME/.config" f setx
    if [ "$DRY_RUN" -eq 1 ]; then
        dry "set keyboard to $L${V:+ ($V)} in the Hyprland/Sway/i3/bspwm/herbst/awesome/qtile/dwm configs"
        return 0
    fi
    setx="setxkbmap -layout $L${V:+ -variant $V}"

    # Hyprland (lua) and qtile (python): kb_layout = "..." / kb_variant="..."
    for f in "$c/hypr/hyprland/general.lua" "$c/qtile/config.py"; do
        [ -f "$f" ] || continue
        sed -i -E \
            -e "s/(kb_layout[[:space:]]*=[[:space:]]*)\"[^\"]*\"/\1\"$L\"/" \
            -e "s/(kb_variant[[:space:]]*=[[:space:]]*)\"[^\"]*\"/\1\"$V\"/" "$f"
    done
    if [ -f "$c/sway/config" ]; then
        sed -i -E \
            -e "s/^([[:space:]]*xkb_layout)[[:space:]].*/\1 $L/" \
            -e "s/^([[:space:]]*xkb_variant)[[:space:]].*/\1 ${V:-\"\"}/" "$c/sway/config"
    fi
    if [ -f "$c/awesome/rc.lua" ]; then
        sed -i -E "s/\{ layout = \"[^\"]*\", variant = \"[^\"]*\" \}/{ layout = \"$L\", variant = \"$V\" }/" "$c/awesome/rc.lua"
    fi
    # Every setxkbmap call the X11 WMs make at startup
    for f in "$c/i3/config" "$c/bspwm/bspwmrc" "$c/herbstluftwm/autostart" \
             "$c/dwm/autostart.sh" "$c/awesome/rc.lua" "$c/qtile/config.py"; do
        [ -f "$f" ] || continue
        sed -i -E "s/setxkbmap -layout [^ \"')]+( -variant [^ \"')]+)?/$setx/" "$f"
    done
    ok "WM configs now use $KB_LABEL."
}

# ---------------------------------------------------------------------------
# Apply the pick right away; the rest of the install then runs in it
# ---------------------------------------------------------------------------
keyboard_apply() {
    [ "$KB_CHOSEN" -eq 1 ] || return 0
    # linux-mod owns the layout now: keep piercing-dots from resetting Colemak
    export PIERCINGXX_KEYMAP=skip

    KB_SESSION_LAYOUT="$KB_LAYOUT"; KB_SESSION_VARIANT="$KB_VARIANT"
    if [[ "$KB_LAYOUT" == piercing-* ]]; then
        _kb_piercing_setup "$KB_LAYOUT" || { KB_CHOSEN=0; unset PIERCINGXX_KEYMAP; return 1; }
        # keyd (or the xkb layout) does the remap; console stays plain us
        keyboard_set_system us "" us
    else
        [ "$DRY_RUN" -eq 1 ] || _kb_retire_piercing_keyd
        local keymap
        keymap=$(_kb_tty_keymap "$KB_LAYOUT" "$KB_VARIANT" "$KB_KEYMAP")
        [ "$keymap" = us ] && [ "$KB_LAYOUT$KB_VARIANT" != us ] \
            && say "No console keymap for $KB_LABEL; the TTY uses us (desktops get $KB_LABEL)."
        keyboard_set_system "$KB_LAYOUT" "$KB_VARIANT" "$keymap"
    fi
    _kb_apply_live "$KB_SESSION_LAYOUT" "$KB_SESSION_VARIANT"
    keyboard_patch_dots
    ok "Keyboard set to $KB_LABEL."
}

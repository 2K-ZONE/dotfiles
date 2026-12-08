# Weekly update of git clones in $ZSH_CUSTOM (plugins/themes), which omz's
# own auto update leaves alone. The omz core itself stays with ':omz:update'.
#
# Settings (set before sourcing):
#   zstyle ':omz-custom-update' mode prompt     # prompt | auto | disabled
#   zstyle ':omz-custom-update' frequency 7     # days between checks
# Only fast-forwards are pulled; a diverged repo is reported, not merged.
# Run `omz-custom-update` to check right now.

_omz_custom_update_stamp=${XDG_CACHE_HOME:-$HOME/.cache}/omz-custom-update.stamp

omz-custom-update() {
    local mode=$1 custom=${ZSH_CUSTOM:-${ZSH:-$HOME/.oh-my-zsh}/custom}
    local repo name behind ahead old
    local -a pending
    [[ -n $mode ]] || zstyle -s ':omz-custom-update' mode mode || mode=prompt

    for repo in $custom/{plugins,themes}/*/.git(N:h); do
        name=${repo#$custom/}
        # Never hang the shell start-up on a credential or host key prompt.
        GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=5" \
            git -C $repo fetch --quiet 2>/dev/null || {
            print -u2 "[omz-custom] $name: fetch failed, skipping"
            continue
        }
        behind=$(git -C $repo rev-list --count HEAD..@{upstream} 2>/dev/null) || continue
        ahead=$(git -C $repo rev-list --count @{upstream}..HEAD 2>/dev/null) || continue
        (( behind )) || continue
        if (( ahead )); then
            print -u2 "[omz-custom] $name: diverged ($ahead local, $behind remote commits), pull manually"
            continue
        fi
        pending+=("$repo")
        print "[omz-custom] $name: $behind new commit(s)"
    done

    (( $#pending )) || return 0

    if [[ $mode == prompt ]]; then
        print -n "[omz-custom] Update now? [Y/n] "
        read -r -k 1 REPLY
        [[ $REPLY == $'\n' ]] || print
        [[ $REPLY == [nN] ]] && return 0
    fi

    for repo in $pending; do
        name=${repo#$custom/}
        old=$(git -C $repo rev-parse HEAD)
        if git -C $repo pull --ff-only --quiet; then
            print "[omz-custom] $name updated:"
            git -C $repo --no-pager log --oneline $old..HEAD
        else
            print -u2 "[omz-custom] $name: pull failed"
        fi
    done
    print "[omz-custom] Run 'exec zsh' to load the updated plugins"
}

# Weekly check on interactive shell start-up.
() {
    local mode days
    zstyle -s ':omz-custom-update' mode mode || mode=prompt
    zstyle -s ':omz-custom-update' frequency days || days=7
    [[ $mode == disabled || ! -o interactive || ! -t 0 ]] && return

    zmodload -F zsh/datetime p:EPOCHSECONDS
    local last=0
    [[ -r $_omz_custom_update_stamp ]] && last=$(<$_omz_custom_update_stamp)
    (( EPOCHSECONDS - last >= days * 86400 )) || return

    # Write the stamp first so parallel shells don't all check at once.
    mkdir -p ${_omz_custom_update_stamp:h}
    print $EPOCHSECONDS > $_omz_custom_update_stamp
    omz-custom-update $mode
}

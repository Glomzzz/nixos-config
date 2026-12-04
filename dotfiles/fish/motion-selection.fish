# Selection state and kitty's paste routing for the shared motion keys (keys.json).
# fish's selection lasts for one readline call, so __motion_selecting resets with each prompt.
# kitty reads the fish_state user variable to decide whether Ctrl+V goes to fish (kitty.conf).

set -g __motion_state_prompt (printf %s prompt | base64)
set -g __motion_state_command (printf %s command | base64)

function __motion_reset_selection --on-event fish_prompt
    if set -q __motion_selecting
        set -e __motion_selecting
    end
    printf '\e]1337;SetUserVar=fish_state=%s\a' $__motion_state_prompt
end

function __motion_command_state --on-event fish_preexec
    printf '\e]1337;SetUserVar=fish_state=%s\a' $__motion_state_command
end

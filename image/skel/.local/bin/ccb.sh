#!/usr/bin/env bash
# ccb - switch Claude Code between its default backend and a local LM Studio server.
#
# This file must be SOURCED (it changes environment variables in your shell):
#     . ~/.local/bin/ccb.sh        # add this line to ~/.bashrc
#
# Usage:
#     ccb list             list models on the LM Studio server and their loaded context
#     ccb switch <model>   point Claude Code at LM Studio using <model>
#     ccb default          return to the Claude Code defaults
#     ccb                  show the current backend
#
# Requires LMSTUDIO_API_KEY in the environment. Applies to `claude` sessions
# started from this shell after the switch.

CCB_URL="${CCB_URL:-http://server:1234}"

_CCB_VARS="ANTHROPIC_BASE_URL ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY ANTHROPIC_MODEL
ANTHROPIC_DEFAULT_OPUS_MODEL ANTHROPIC_DEFAULT_SONNET_MODEL ANTHROPIC_DEFAULT_HAIKU_MODEL
CLAUDE_CODE_SUBAGENT_MODEL CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC CLAUDE_CODE_MAX_CONTEXT_TOKENS"

# Claude Code's first request alone is tens of thousands of tokens.
CCB_MIN_CTX=32768

_ccb_models() {
    if [ -z "$LMSTUDIO_API_KEY" ]; then
        echo "ccb: LMSTUDIO_API_KEY is not set" >&2
        return 1
    fi
    local json
    json=$(curl -fsS -m 10 -H "Authorization: Bearer $LMSTUDIO_API_KEY" "$CCB_URL/api/v0/models") || {
        echo "ccb: could not reach $CCB_URL" >&2
        return 1
    }
    # One line per model: "<id><TAB><loaded context length, or - if not loaded>"
    printf '%s' "$json" | jq -r '.data[] | select(.type != "embeddings")
        | "\(.id)\t\(if .state == "loaded" then .loaded_context_length else "-" end)"'
}

ccb() {
    local v models id ctx
    case "${1:-status}" in
    list)
        models=$(_ccb_models) || return 1
        while IFS=$'\t' read -r id ctx; do
            v=" "
            [ -n "$_CCB_ACTIVE" ] && [ "$id" = "$ANTHROPIC_MODEL" ] && v="*"
            [ "$ctx" = "-" ] && ctx="not loaded" || ctx="context $ctx"
            printf '%s %-28s %s\n' "$v" "$id" "$ctx"
        done <<<"$models"
        ;;
    switch)
        if [ -z "$2" ]; then
            echo "usage: ccb switch <model>   (see: ccb list)" >&2
            return 1
        fi
        models=$(_ccb_models) || return 1
        ctx=$(awk -F'\t' -v m="$2" '$1 == m { print $2 }' <<<"$models")
        if [ -z "$ctx" ]; then
            echo "ccb: no model '$2' on $CCB_URL. Available:" >&2
            cut -f1 <<<"$models" | sed 's/^/  /' >&2
            return 1
        fi
        # Save the original values once, so repeated switches don't lose them.
        if [ -z "$_CCB_ACTIVE" ]; then
            for v in $_CCB_VARS; do
                eval "[ -n \"\${$v+x}\" ] && _CCB_SAVED_$v=\"\${$v}\""
            done
            _CCB_ACTIVE=1
        fi
        export ANTHROPIC_BASE_URL="$CCB_URL"
        export ANTHROPIC_AUTH_TOKEN="$LMSTUDIO_API_KEY"
        unset ANTHROPIC_API_KEY
        export ANTHROPIC_MODEL="$2"
        export ANTHROPIC_DEFAULT_OPUS_MODEL="$2"
        export ANTHROPIC_DEFAULT_SONNET_MODEL="$2"
        export ANTHROPIC_DEFAULT_HAIKU_MODEL="$2"
        export CLAUDE_CODE_SUBAGENT_MODEL="$2"
        export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
        # Tell Claude Code the real context window so it compacts in time.
        unset CLAUDE_CODE_MAX_CONTEXT_TOKENS
        if [ "$ctx" = "-" ]; then
            echo "ccb: warning: '$2' is not loaded; load it in LM Studio with a context length of at least $CCB_MIN_CTX, then switch again" >&2
        else
            export CLAUDE_CODE_MAX_CONTEXT_TOKENS="$ctx"
            [ "$ctx" -lt "$CCB_MIN_CTX" ] && echo "ccb: warning: '$2' is loaded with a $ctx-token context, too small for Claude Code; reload it with at least $CCB_MIN_CTX, then switch again" >&2
        fi
        echo "Claude Code -> LM Studio at $CCB_URL ($2)"
        ;;
    default)
        if [ -z "$_CCB_ACTIVE" ]; then
            echo "Claude Code is already on its defaults"
            return 0
        fi
        for v in $_CCB_VARS; do
            unset "$v"
            eval "[ -n \"\${_CCB_SAVED_$v+x}\" ] && export $v=\"\${_CCB_SAVED_$v}\""
            unset "_CCB_SAVED_$v"
        done
        unset _CCB_ACTIVE
        echo "Claude Code -> defaults"
        ;;
    status)
        if [ -n "$_CCB_ACTIVE" ]; then
            echo "Claude Code -> LM Studio at $ANTHROPIC_BASE_URL ($ANTHROPIC_MODEL)"
        else
            echo "Claude Code -> defaults"
        fi
        ;;
    *)
        echo "usage: ccb {list | switch <model> | default}" >&2
        return 1
        ;;
    esac
}

# Running this file directly cannot change your shell's environment.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    echo "ccb: source this file instead of running it:  . ${BASH_SOURCE[0]}" >&2
    exit 1
fi

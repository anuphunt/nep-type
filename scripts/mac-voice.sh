# Voice typing in the Mac builds. Sourced by build.sh, build-input-source.sh and package-mac.sh.

# Oldest macOS that voice typing is offered on. Raise it above 13.0 only after the built input
# method was seen to start and type on macOS 13.
neptype_voice_minimum=13.0
# Off on Intel Macs until a real one has been tested (openspec, mac-voice-typing). Adding x86_64
# turns it on there and puts its runtime library in the bundle.
neptype_voice_architectures="arm64"

# NEPTYPE_VOICE is 1 or 0; $1 is what it means when it is not set.
neptype_voice_choose() {
    export NEPTYPE_VOICE="${NEPTYPE_VOICE:-$1}"
    case "$NEPTYPE_VOICE" in
        1) echo 'Voice typing: in this build';;
        0) echo 'Voice typing: left out of this build';;
        *) echo "NEPTYPE_VOICE is 1 (with voice typing) or 0 (without), not '$NEPTYPE_VOICE'." >&2; return 1;;
    esac
}

# The library that NepTypeInput links. The crate's own .a must not be linked beside the engine.
neptype_voice_library() {
    [ "$NEPTYPE_VOICE" = 1 ] && [ -z "${NEPTYPE_VOICE_LIBRARY:-}" ] || return 0
    bash scripts/build-apple-voice.sh macosx
    export NEPTYPE_VOICE_LIBRARY="$PWD/build/voice-apple/macosx/libneptype_voice.a"
}

neptype_voice_host_architecture() { [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] && echo arm64 || echo x86_64; }
neptype_voice_runs_intel() { arch -x86_64 /usr/bin/true 2>/dev/null; }
# A release with voice typing runs the model check in both slices before it is notarized.
neptype_voice_check_host() {
    [ "$NEPTYPE_VOICE" = 1 ] || return 0
    [ "$(neptype_voice_host_architecture)" = arm64 ] && neptype_voice_runs_intel && return 0
    echo 'Mac releases with voice typing need an Apple silicon Mac with Rosetta installed. NEPTYPE_VOICE=0 leaves it out.' >&2
    return 1
}

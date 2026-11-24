{ inputs, system }:

# Zig toolchain used by this project, pinned through zignix.
#
# The project tracks the Zig 0.17 RELEASE line as its single toolchain:
# zignix's `zig-0_17`, which follows each 0.17 patch release, at the revision
# flake.lock pins. `minimum_zig_version` in build.zig.zon names the release
# that revision resolves to, and the devshell, package, and check all use that
# same binary. Bump with `nix flake update zignix`, then raise
# `minimum_zig_version` to match `zig version`.
#
# A release, not `zig-master`: ziglang.org deletes old master builds, so a
# lock that names one expires. The nightly this file used to resolve,
# 0.17.0-dev.2015+3fdcbc03d, went 404 upstream around 2026-10-09, after which
# the devshell, package, and check could no longer fetch a compiler. A release
# tarball stays downloadable. ref, the kit's main consumer, moved to the
# release for the same reason and builds the kit with it, so the two share one
# compiler again.
inputs.zignix.packages.${system}.zig-0_17

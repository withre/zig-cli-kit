//! A fuller zig-cli-kit example: a fictional artifact store, `depot`.
//!
//! Where `../hello` shows the smallest possible wiring, this one exercises
//! the parts an application actually reaches for:
//!
//! - nested subcommands (`depot remote add`, `depot pin set`) and aliases
//! - required flags, mutually exclusive flags, negatable booleans
//! - env binding with `flag > env > default` priority
//! - required, optional and variadic positionals
//! - `--` rest-argument capture (`depot run -- <cmd> <args>`)
//! - grouped help sections plus a custom `help_layout`
//!
//! Try:
//!
//!     zig build run -- --help
//!     zig build run -- remote --help
//!     zig build run -- remote add origin https://example.invalid/depot
//!     zig build run -- pull pkg-a pkg-b --parallel 4
//!     DEPOT_STORE=/tmp/depot zig build run -- status
//!     zig build run -- run -- echo hello
//!     zig build run -- remot list          # did-you-mean suggestion
//!
//! See `../../README.org` for the library's shape.

const std = @import("std");
const cli = @import("zig-cli-kit");

// ── Handlers ───────────────────────────────────────────────────────────
//
// Handlers take the allocator explicitly and read everything else off the
// context. None of them touch process stdio: `ctx.stdout` is the writer
// `main` handed to `App.run`.

fn handleStatus(allocator: std.mem.Allocator, ctx: *cli.Context) !void {
    _ = allocator;
    // `--store` has a default and an env binding, so this is never empty:
    // the flag wins, then $DEPOT_STORE, then the default.
    try ctx.stdout.print("store:   {s}\n", .{ctx.flag("store")});
    try ctx.stdout.print("profile: {s}\n", .{ctx.flag("profile")});
    if (ctx.flagBool("verbose")) try ctx.stdout.writeAll("verbose: on\n");
}

fn handlePull(allocator: std.mem.Allocator, ctx: *cli.Context) !void {
    _ = allocator;
    const parallel = try ctx.flagInt(u8, "parallel");
    // `packages` is variadic: `ctx.args` gives every value, `ctx.arg`
    // just the first. The `...` in the declaration is display sugar and
    // is not part of the name.
    const packages = ctx.args("packages");
    try ctx.stdout.print("pull {d} package(s) (parallel={d}, verify={}):\n", .{
        packages.len, parallel, !ctx.flagBool("no-verify"),
    });
    for (packages) |pkg| try ctx.stdout.print("  {s}\n", .{pkg});
}

fn handleRemoteList(allocator: std.mem.Allocator, ctx: *cli.Context) !void {
    _ = allocator;
    try ctx.stdout.print("remotes in {s}:\n  origin\n", .{ctx.flag("store")});
}

fn handleRemoteAdd(allocator: std.mem.Allocator, ctx: *cli.Context) !void {
    _ = allocator;
    // `ctx.command_path` is the resolved path, e.g. "remote add".
    try ctx.stdout.print("[{s}] {s} -> {s}\n", .{
        ctx.command_path, ctx.arg("name"), ctx.arg("url"),
    });
}

fn handleRemoteRemove(allocator: std.mem.Allocator, ctx: *cli.Context) !void {
    _ = allocator;
    try ctx.stdout.print("removed remote {s}\n", .{ctx.arg("name")});
}

fn handlePinSet(allocator: std.mem.Allocator, ctx: *cli.Context) !void {
    _ = allocator;
    try ctx.stdout.print("pinned {s} at {s}\n", .{ ctx.arg("package"), ctx.arg("version") });
}

fn handlePinClear(allocator: std.mem.Allocator, ctx: *cli.Context) !void {
    _ = allocator;
    // `--all` and a positional are mutually exclusive in spirit; the
    // parser enforces the flag-to-flag case, the handler the rest.
    if (ctx.flagBool("all")) {
        try ctx.stdout.writeAll("cleared every pin\n");
        return;
    }
    const pkg = ctx.arg("package");
    if (pkg.len == 0) {
        try ctx.stderr.writeAll("error: name a package or pass --all\n");
        return error.MissingPackage;
    }
    try ctx.stdout.print("cleared pin on {s}\n", .{pkg});
}

fn handleRun(allocator: std.mem.Allocator, ctx: *cli.Context) !void {
    _ = allocator;
    const argv = ctx.rest();
    if (argv.len == 0) {
        try ctx.stderr.writeAll("error: nothing after `--`\n");
        return error.NothingToRun;
    }
    try ctx.stdout.print("would run ({d} tokens):", .{argv.len});
    for (argv) |a| try ctx.stdout.print(" {s}", .{a});
    try ctx.stdout.writeAll("\n");
}

// ── Shared definitions ─────────────────────────────────────────────────

const packages_arg: cli.ArgDef = .{
    .name = "packages...",
    .required = true,
    .description = "One or more package names",
};

// ── Command tree ───────────────────────────────────────────────────────

const remote_cmd: cli.Command = .{
    .name = "remote",
    .description = "Inspect and edit configured remotes",
    .aliases = &.{"rmt"},
    .subcommands = &.{
        .{
            .name = "list",
            .description = "List configured remotes",
            .aliases = &.{"ls"},
            .run = handleRemoteList,
        },
        .{
            .name = "add",
            .description = "Add a remote by name and URL",
            .args = &.{
                .{ .name = "name", .required = true, .description = "Short name for the remote" },
                .{ .name = "url", .required = true, .description = "Base URL to fetch from" },
            },
            .flags = &.{
                .{ .name = "token", .env = "DEPOT_TOKEN", .value_name = "TOKEN", .description = "Auth token for this remote" },
            },
            .run = handleRemoteAdd,
        },
        .{
            .name = "remove",
            .description = "Forget a remote",
            .aliases = &.{ "rm", "delete" },
            .args = &.{.{ .name = "name", .required = true, .description = "Remote to forget" }},
            .run = handleRemoteRemove,
        },
    },
};

const pin_cmd: cli.Command = .{
    .name = "pin",
    .description = "Hold packages at a chosen version",
    .subcommands = &.{
        .{
            .name = "set",
            .description = "Pin a package to a version",
            .args = &.{
                .{ .name = "package", .required = true, .description = "Package to pin" },
                .{ .name = "version", .required = true, .description = "Version to hold it at" },
            },
            .run = handlePinSet,
        },
        .{
            .name = "clear",
            .description = "Release a pin",
            .args = &.{.{ .name = "package", .description = "Package to unpin (omit with --all)" }},
            .flags = &.{
                .{ .name = "all", .takes_value = false, .description = "Release every pin" },
            },
            .run = handlePinClear,
        },
    },
};

const app: cli.App = .{
    .name = "depot",
    .description = "a small artifact store",
    .global_flags = &.{
        .{
            .name = "store",
            .short = 's',
            .env = "DEPOT_STORE",
            .default = "~/.depot",
            .value_name = "DIR",
            .description = "Where artifacts live",
        },
        .{
            .name = "profile",
            .short = 'p',
            .default = "default",
            .description = "Configuration profile to read",
        },
        .{
            .name = "verbose",
            .short = 'v',
            .takes_value = false,
            .negatable = true,
            .description = "Explain each step",
        },
    },
    .commands = &.{
        .{
            .name = "status",
            .description = "Show what the store currently holds",
            .aliases = &.{"st"},
            .run = handleStatus,
        },
        .{
            .name = "pull",
            .description = "Fetch packages from the configured remotes",
            .args = &.{packages_arg},
            .flags = &.{
                .{
                    .name = "parallel",
                    .short = 'j',
                    .default = "1",
                    .value_name = "N",
                    .description = "How many fetches to run at once",
                },
                .{
                    .name = "no-verify",
                    .takes_value = false,
                    .description = "Skip signature checks",
                    .conflicts = &.{"strict"},
                },
                .{
                    .name = "strict",
                    .takes_value = false,
                    .description = "Fail on any signature warning",
                    .conflicts = &.{"no-verify"},
                },
            },
            .run = handlePull,
        },
        remote_cmd,
        pin_cmd,
        .{
            .name = "run",
            .description = "Run a command with the store on PATH",
            .takes_rest = true,
            .run = handleRun,
        },
    },
    // Group the commands rather than listing all five flat. `.commands`
    // here names entries of `.commands` above; the args column is derived
    // from their ArgDefs, so these rows cannot drift from the parser.
    .help_sections = &.{
        .{
            .title = "Working with packages",
            .commands = &.{ "status", "pull", "run" },
        },
        .{
            .title = "Configuration",
            .commands = &.{ "remote", "pin" },
        },
        .{
            .title = "Environment",
            .entries = &.{
                .{ .label = "DEPOT_STORE", .description = "Default for --store" },
                .{ .label = "DEPOT_TOKEN", .description = "Default for `remote add --token`" },
            },
        },
    },
    // Put the environment table after the global flags it explains,
    // rather than with the command groups.
    .help_layout = .{
        .root = &.{ .commands, .global_flags, .{ .section = "Environment" }, .hint },
    },
};

// A typo in a `.section` title would otherwise be skipped silently at
// render time; this turns it into a compile error.
comptime {
    app.validateHelpLayout() catch unreachable;
}

// ── Entry point ────────────────────────────────────────────────────────

pub fn main(init: std.process.Init) !void {
    var stdout_buf: [4096]u8 = undefined;
    var stderr_buf: [4096]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(init.io, &stdout_buf);
    var stderr = std.Io.File.stderr().writer(init.io, &stderr_buf);
    defer stdout.interface.flush() catch {};
    defer stderr.interface.flush() catch {};

    var args_iter = try std.process.Args.Iterator.initAllocator(init.minimal.args, init.gpa);
    defer args_iter.deinit();
    var args: std.ArrayList([]const u8) = .empty;
    defer args.deinit(init.gpa);
    while (args_iter.next()) |arg| try args.append(init.gpa, arg);

    app.run(
        init.gpa,
        init.io,
        &stdout.interface,
        &stderr.interface,
        init.minimal.environ.block.slice.ptr,
        args.items,
    ) catch |err| switch (err) {
        error.OutOfMemory => return err,
        else => std.process.exit(1),
    };
}

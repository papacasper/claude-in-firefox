import { existsSync } from "node:fs";
import { userInfo } from "node:os";

/**
 * Where the native host listens and the MCP server connects. Derived from the user id, not
 * from XDG_RUNTIME_DIR: MCP clients (Claude Code, the SDK's stdio transport) spawn the server
 * with a filtered environment, while Firefox spawns the host with the full session one, and
 * both must agree (found by the live smoke test, 2026-10-24). CLAUDE_IN_FIREFOX_SOCKET
 * overrides it (the e2e harness isolates its run that way).
 *
 * On Windows there are no Unix sockets in a stable place, so the endpoint is a named pipe,
 * keyed by user name (the uid is always -1 there).
 *
 * Example: bridgeSocketPath({}, 1000) → "/run/user/1000/claude-in-firefox.sock"
 * Example: bridgeSocketPath({}, -1, existsSync, "win32", "Casper") → "\\\\.\\pipe\\claude-in-firefox-Casper"
 */
export function bridgeSocketPath(
  env: NodeJS.ProcessEnv = process.env,
  user: { uid: number; username: string } = userInfo(),
  runtimeDirExists: (dir: string) => boolean = existsSync,
  platform: NodeJS.Platform = process.platform,
): string {
  if (env.CLAUDE_IN_FIREFOX_SOCKET) return env.CLAUDE_IN_FIREFOX_SOCKET;
  if (platform === "win32") return `\\\\.\\pipe\\claude-in-firefox-${user.username}`;
  const runtimeDir = `/run/user/${user.uid}`;
  if (runtimeDirExists(runtimeDir)) return `${runtimeDir}/claude-in-firefox.sock`;
  return `/tmp/claude-in-firefox-${user.uid}.sock`;
}
